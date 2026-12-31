#!/bin/bash -ex

case "${1}" in
    install)
        # pinned to the last commit before the 35.0.0 release (2021-09-30)
        git clone https://github.com/certbot/josepy
        cd josepy
        git checkout 7eae748a761170dd097b4bf9552294e6bbe26287
        git rev-parse HEAD
        pip install -e ".[tests]" -c constraints.txt
        ;;
    run)
        cd josepy
        pytest src
        ;;
    *)
        exit 1
        ;;
esac
