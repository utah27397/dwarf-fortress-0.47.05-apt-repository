#!/bin/sh
set -eu

usage() {
    echo "usage: $0 PRIVATE_KEY_BACKUP [GNUPG_HOME]" >&2
    exit 2
}

[ "$#" -ge 1 ] && [ "$#" -le 2 ] || usage

backup=$1
gnupg_home=${2:-${GNUPGHOME:-"$HOME/.local/share/df04705-apt-signing"}}

command -v gpg >/dev/null 2>&1 || {
    echo "gpg is required" >&2
    exit 1
}

[ -f "$backup" ] && [ -r "$backup" ] || {
    echo "private-key backup is not a readable file: $backup" >&2
    exit 1
}

umask 077
install -d -m 0700 "$gnupg_home"
chmod 0700 "$gnupg_home"

gpg --homedir "$gnupg_home" --batch --import "$backup"

echo "secret keys available in $gnupg_home:"
gpg --homedir "$gnupg_home" --batch --keyid-format long --list-secret-keys
