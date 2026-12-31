#!/bin/bash -ex

case "${1}" in
    install)
        # pinned to the last commit before the 35.0.0 release (2021-09-30)
        git clone https://github.com/certbot/certbot
        cd certbot
        git checkout cde3e1fa9774d508159812b96dc56b2f302d16e0
        git rev-parse HEAD
        tools/pip_install_editable.py ./acme[test]
        tools/pip_install_editable.py ./certbot[test]
        ;;
    run)
        cd certbot
        # Ignore some warnings for now since they're now automatically promoted
        # to errors. We can probably remove this when acme gets split into
        # its own repo
        pytest -Wignore certbot/tests
        pytest acme
        ;;
    *)
        exit 1
        ;;
esac
