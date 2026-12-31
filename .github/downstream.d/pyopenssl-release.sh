#!/bin/bash -ex

case "${1}" in
    install)
        # the latest pyOpenSSL release when 35.0.0 shipped (2021-09-30)
        VERSION=21.0.0
        git clone https://github.com/pyca/pyopenssl
        cd pyopenssl
        git checkout "$VERSION"
        pip install -e ".[test]"
        ;;
    run)
        cd pyopenssl
        pytest tests
        ;;
    *)
        exit 1
        ;;
esac
