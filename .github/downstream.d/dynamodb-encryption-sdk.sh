#!/bin/bash -ex

case "${1}" in
    install)
        # pinned to the last commit before the 35.0.0 release (2021-09-30)
        git clone https://github.com/awslabs/aws-dynamodb-encryption-python
        cd aws-dynamodb-encryption-python
        git checkout 94244332a77a1929ee4c1cebc366787ca57e206d
        git rev-parse HEAD
        pip install -e .
        pip install -r test/upstream-requirements-py37.txt
        ;;
    run)
        cd aws-dynamodb-encryption-python
        pytest test/ -m "local and not slow and not veryslow and not nope"
        ;;
    *)
        exit 1
        ;;
esac
