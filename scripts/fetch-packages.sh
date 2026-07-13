#!/bin/sh
set -eu

output_dir=${1:-packages}
config_file=${PACKAGES_CONFIG:-config/packages.tsv}

command -v gh >/dev/null 2>&1 || {
    echo "gh is required to fetch GitHub release assets" >&2
    exit 1
}

mkdir -p "$output_dir"

while IFS="$(printf '\t')" read -r package repository architecture; do
    case "$package" in
        ''|'#'*) continue ;;
    esac

    tmp=$(mktemp -d "${TMPDIR:-/tmp}/apt-package-fetch.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT HUP INT TERM
    gh release download --repo "$repository" --pattern '*.deb' --dir "$tmp"

    match=
    match_version=
    for deb in "$tmp"/*.deb; do
        [ -f "$deb" ] || continue
        actual_package=$(dpkg-deb -f "$deb" Package)
        actual_architecture=$(dpkg-deb -f "$deb" Architecture)
        if [ "$actual_package" = "$package" ] && [ "$actual_architecture" = "$architecture" ]; then
            actual_version=$(dpkg-deb -f "$deb" Version)
            if [ -z "$match" ] || dpkg --compare-versions "$actual_version" gt "$match_version"; then
                match=$deb
                match_version=$actual_version
            fi
        fi
    done

    if [ -z "$match" ]; then
        echo "$repository release has no asset for $package ($architecture)" >&2
        exit 1
    fi
    cp "$match" "$output_dir/"
    rm -rf "$tmp"
    trap - EXIT HUP INT TERM
done < "$config_file"
