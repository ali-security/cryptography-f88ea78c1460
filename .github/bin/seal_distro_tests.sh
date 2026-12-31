#!/bin/bash
# Runs the upstream linux-distros / Arm64 CI test step (`tox -- --wycheproof-root=wycheproof`)
# inside the official image of each distro as it was at the 35.0.0 release
# (2021-09-30). The ghcr.io/pyca/cryptography-runner-* images upstream used
# were deleted or rebuilt with newer Pythons, so this installs what their
# pyca/infra Dockerfiles installed: the distro Python + headers, the distro
# OpenSSL/libffi dev packages, a C compiler, and Rust (rustup, the stable of
# the release date: 1.55.0). Package repos are pointed at the archive /
# snapshot of the release date, since the live mirrors dropped these releases.
#
# Inputs (env): TOXENV, PIP_INDEX_URL, optional TEST_FILTER, OPENSSL_FORCE_FIPS_MODE, CFLAGS.
set -exo pipefail
cd /io
. /etc/os-release
SNAP=20210930T000000Z

case "${ID}" in
    debian)
        CODENAME="${VERSION_CODENAME:-sid}"
        [ -n "${CODENAME}" ] || CODENAME=sid
        echo "deb http://snapshot.debian.org/archive/debian/${SNAP} ${CODENAME} main" > /etc/apt/sources.list
        if [ "${CODENAME}" = "buster" ]; then
            echo "deb http://snapshot.debian.org/archive/debian-security/${SNAP} buster/updates main" >> /etc/apt/sources.list
        elif [ "${CODENAME}" = "bullseye" ]; then
            echo "deb http://snapshot.debian.org/archive/debian-security/${SNAP} bullseye-security main" >> /etc/apt/sources.list
        fi
        rm -f /etc/apt/sources.list.d/*
        apt-get -o Acquire::Check-Valid-Until=false -o Acquire::Retries=5 update
        DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
            python3 python3-dev python3-pip python3-venv python3-setuptools \
            libssl-dev libffi-dev gcc libc6-dev pkg-config curl ca-certificates git
        ;;
    ubuntu)
        if grep -q hirsute /etc/apt/sources.list; then
            # 21.04 is end-of-life: its archive moved to old-releases
            sed -i -E 's#http://(archive|security).ubuntu.com#http://old-releases.ubuntu.com#g' /etc/apt/sources.list
        fi
        apt-get -o Acquire::Retries=5 update
        DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
            python3 python3-dev python3-pip python3-venv python3-setuptools \
            libssl-dev libffi-dev gcc libc6-dev pkg-config curl ca-certificates git
        if [ "${VERSION_CODENAME}" = "focal" ]; then
            # focal-updates has since moved to a libssl1.1 with a backported
            # RSA PKCS#1 v1.5 implicit-rejection change; restore the
            # 1.1.1f-1ubuntu2.8 that focal shipped at the 35.0.0 release.
            ARCH=$(dpkg --print-architecture)
            for pkg in libssl1.1 libssl-dev; do
                curl -fsSL --retry 5 -o "/tmp/${pkg}.deb" "https://launchpad.net/ubuntu/+archive/primary/+files/${pkg}_1.1.1f-1ubuntu2.8_${ARCH}.deb"
            done
            dpkg -i /tmp/libssl1.1.deb /tmp/libssl-dev.deb
            dpkg-query -W libssl1.1 libssl-dev
        fi
        ;;
    centos)
        sed -i 's/^mirrorlist/#mirrorlist/; s|^#baseurl=http://mirror.centos.org/\$contentdir/\$releasever|baseurl=http://vault.centos.org/8.4.2105|' /etc/yum.repos.d/CentOS-*.repo
        dnf install -y python36 python36-devel gcc openssl-devel libffi-devel redhat-rpm-config git curl
        ;;
    fedora)
        # the openh264 repo has no archive mirror; nothing here needs it
        rm -f /etc/yum.repos.d/fedora-cisco-openh264.repo
        sed -i 's/^metalink/#metalink/; s|^#baseurl=http://download.example/pub/fedora/linux|baseurl=https://archives.fedoraproject.org/pub/archive/fedora/linux|' /etc/yum.repos.d/fedora*.repo
        dnf install -y python3 python3-devel python3-pip gcc openssl-devel libffi-devel redhat-rpm-config git curl
        ;;
    alpine)
        apk add --no-cache python3 python3-dev py3-pip gcc musl-dev openssl-dev libffi-dev git curl bash
        ;;
    *)
        echo "unsupported distro ${ID}"
        exit 1
        ;;
esac

curl -fsSL --retry 5 https://sh.rustup.rs -o /tmp/rustup-init.sh
sh /tmp/rustup-init.sh -y --profile minimal --default-toolchain 1.55.0
export PATH="${HOME}/.cargo/bin:${PATH}"
# fetch the crates.io git index with the git CLI (libgit2 transfer is flaky)
mkdir -p "${HOME}/.cargo"
printf '[net]\ngit-fetch-with-cli = true\nretry = 10\n' >> "${HOME}/.cargo/config"
rustc --version

python3 --version
openssl version || true
python3 -m pip install -U pip
python3 -m pip install tox
python3 -m tox -- --wycheproof-root="wycheproof" ${TEST_FILTER}
