#!/bin/bash -ex

case "${1}" in
    install)
        # pinned to the last commit before the 35.0.0 release (2021-09-30)
        git clone https://github.com/paramiko/paramiko
        cd paramiko
        git checkout 13f28d65894e7737b01999a7475dccc71078c734
        git rev-parse HEAD
        pip install -e .
        # codecov (coverage upload client) was deleted from PyPI; it is not a test dependency
        # pytest 6 needs atomicwrites, whose releases were deleted from PyPI in
        # 2022 and re-uploaded only as 1.4.1 (absent from the 2021-09-30 index)
        pip install "atomicwrites==1.4.1" --index-url "https://:2022-07-15T00:00:00Z@time-machines-pypi.sealsecurity.io/"
        grep -v "^codecov" dev-requirements.txt > /tmp/paramiko-dev-requirements.txt
        pip install -r /tmp/paramiko-dev-requirements.txt
        ;;
    run)
        cd paramiko
        inv test
        ;;
    *)
        exit 1
        ;;
esac
