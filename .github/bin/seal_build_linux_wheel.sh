#!/bin/bash
# Builds one Linux wheel inside a dated quay.io/pypa manylinux/musllinux image.
# The wheel-builder.yml manylinux job runs this via `docker run` on the host
# runner, because the Node 20/24 the runner injects into `container:` jobs
# cannot start on these glibc 2.12-2.24 / musl images.
#
# It replaces what the (now deleted) ghcr.io/pyca/cryptography-manylinux*
# images provided: OpenSSL built per pyca/infra cryptography-linux/
# openssl-version.sh + install_openssl.sh at /opt/pyca/cryptography/openssl,
# a Rust toolchain, and PyPy under /opt/pypy3.x. The build steps after that
# are the upstream wheel-builder.yml manylinux steps, verbatim.
#
# Inputs (env): PYTHON_PATH, ABI_VERSION (empty for PyPy), PLAT, RUST_TRIPLE,
# OPENSSL_VERSION, PYPY_DIR (PyPy legs only). The host step downloads and
# unpacks the Rust installer, PyPy and the OpenSSL tarball into /io/.seal-dl,
# since the old images' TLS stacks cannot reach today's download hosts.
set -euxo pipefail
cd /io

# --- toolchain the pyca image used to ship -----------------------------------
"/io/.seal-dl/rust-1.55.0-${RUST_TRIPLE}/install.sh" --prefix=/opt/rust \
    --components="rustc,cargo,rust-std-${RUST_TRIPLE}"
export PATH="/opt/rust/bin:${PATH}"
# fetch the crates.io git index with the git CLI (libgit2 transfer is flaky)
mkdir -p "${HOME}/.cargo"
printf '[net]\ngit-fetch-with-cli = true\nretry = 10\n' >> "${HOME}/.cargo/config"
rustc --version
cargo --version

if [ -n "${PYPY_DIR:-}" ]; then
    cp -a "/io/.seal-dl/${PYPY_DIR}" "/opt/${PYPY_DIR}"
fi

OPENSSL_BUILD_FLAGS_WINDOWS="no-ssl3 no-ssl3-method no-zlib no-shared no-comp no-dynamic-engine"
OPENSSL_BUILD_FLAGS="${OPENSSL_BUILD_FLAGS_WINDOWS} enable-ec_nistp_64_gcc_128"
tar xzf "/io/.seal-dl/openssl-${OPENSSL_VERSION}.tar.gz" -C /tmp
pushd "/tmp/openssl-${OPENSSL_VERSION}"
# Hook for OpenSSL CVE backports: apply every openssl-patches/*.patch, if any.
shopt -s nullglob
for p in /io/openssl-patches/*.patch; do
    echo "Applying OpenSSL patch ${p}"
    git apply --verbose --whitespace=fix "${p}"
done
shopt -u nullglob
./config ${OPENSSL_BUILD_FLAGS} --prefix=/opt/pyca/cryptography/openssl --openssldir=/opt/pyca/cryptography/openssl
make depend
make -j"$(nproc)"
# avoid installing the docs
# https://github.com/openssl/openssl/issues/6685#issuecomment-403838728
make install_sw install_ssldirs
popd

# cffi 1.14.6 has no wheel for these platforms and builds from source: it
# needs the libffi headers the pyca images carried.
if [ ! -e /usr/include/ffi.h ] && [ ! -e /usr/include/ffi/ffi.h ]; then
    if command -v apk >/dev/null; then
        apk add --no-cache libffi-dev
    elif command -v apt-get >/dev/null; then
        # manylinux_2_24 is Debian 9 (stretch), now only on snapshot.debian.org
        echo "deb http://snapshot.debian.org/archive/debian/20210902T000000Z stretch main" > /etc/apt/sources.list
        echo "deb http://snapshot.debian.org/archive/debian-security/20210902T000000Z stretch/updates main" >> /etc/apt/sources.list
        apt-get -o Acquire::Check-Valid-Until=false -o Acquire::Retries=5 update
        apt-get install -y libffi-dev
    else
        # manylinux2014 is CentOS 7, now only on vault.centos.org
        sed -i 's/^mirrorlist/#mirrorlist/; s|^#\?baseurl=http://mirror.centos.org/|baseurl=http://vault.centos.org/|' /etc/yum.repos.d/CentOS-*.repo
        if [ "$(uname -m)" = "aarch64" ]; then
            sed -i 's|vault.centos.org/centos/\$releasever|vault.centos.org/altarch/7.9.2009|; s|vault.centos.org/altarch/\$releasever|vault.centos.org/altarch/7.9.2009|' /etc/yum.repos.d/CentOS-*.repo
        fi
        # the SCLo repos have no altarch vault mirror; libffi-devel is in base
        yum install -y --disablerepo='centos-sclo*' libffi-devel
    fi
fi

# --- upstream wheel-builder.yml manylinux steps ------------------------------
"${PYTHON_PATH}" -m venv .venv
.venv/bin/pip install -U pip wheel cffi setuptools-rust
.venv/bin/python setup.py sdist
tar zxvf dist/cryptography*.tar.gz && mkdir tmpwheelhouse
if [ -n "${ABI_VERSION}" ]; then
    PY_LIMITED_API="--py-limited-api=${ABI_VERSION}"
fi
pushd cryptography-*/
LDFLAGS="-L/opt/pyca/cryptography/openssl/lib" \
    CFLAGS="-I/opt/pyca/cryptography/openssl/include -Wl,--exclude-libs,ALL" \
    ../.venv/bin/python setup.py bdist_wheel ${PY_LIMITED_API:-} && mv dist/cryptography*.whl ../tmpwheelhouse
popd
auditwheel repair --plat "${PLAT}" tmpwheelhouse/cryptograph*.whl -w wheelhouse/
unzip wheelhouse/*.whl -d execstack.check
results=$(readelf -lW execstack.check/cryptography/hazmat/bindings/*.so)
if echo "$results" | grep -q 'GNU_STACK.*[R ][W ]E'; then
    echo "executable stack found"
    exit 1
fi
.venv/bin/pip install cryptography --no-index -f wheelhouse/
.venv/bin/python -c "from cryptography.hazmat.backends.openssl.backend import backend;print('Loaded: ' + backend.openssl_version_text());print('Linked Against: ' + backend._ffi.string(backend._lib.OPENSSL_VERSION_TEXT).decode('ascii'))"
mkdir cryptography-wheelhouse
mv wheelhouse/cryptography*.whl cryptography-wheelhouse/
ls -l cryptography-wheelhouse/
