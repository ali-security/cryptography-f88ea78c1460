#!/bin/bash -ex

case "${1}" in
    install)
        # pinned to the last commit before the 35.0.0 release (2021-09-30)
        git clone https://github.com/awslabs/aws-encryption-sdk-python
        cd aws-encryption-sdk-python
        git checkout 74af899221c8f40b268994607b421e6bf6c09240
        git rev-parse HEAD
        pip install -e .
        pip install -r test/upstream-requirements-py37.txt
        ;;
    run)
        cd aws-encryption-sdk-python
        pytest -m local test/
        ;;
    *)
        exit 1
        ;;
esac
