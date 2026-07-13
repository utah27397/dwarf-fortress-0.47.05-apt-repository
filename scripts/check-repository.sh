#!/bin/sh
set -eu

repository_dir=${1:-public}
config_file=${PACKAGES_CONFIG:-config/packages.tsv}
packages_file=$repository_dir/dists/stable/main/binary-amd64/Packages

for required in \
    "$repository_dir/dists/stable/Release" \
    "$repository_dir/dists/stable/main/binary-amd64/Packages.gz" \
    "$repository_dir/dists/stable/main/binary-all/Packages.gz"; do
    [ -s "$required" ] || {
        echo "missing or empty repository file: $required" >&2
        exit 1
    }
done

while IFS="$(printf '\t')" read -r package repository architecture; do
    case "$package" in
        ''|'#'*) continue ;;
    esac
    count=$(awk -v package="$package" '$1 == "Package:" && $2 == package { count++ } END { print count + 0 }' "$packages_file")
    if [ "$count" -ne 1 ]; then
        echo "expected one $package entry in amd64 Packages, found $count" >&2
        exit 1
    fi
done < "$config_file"

while IFS= read -r filename; do
    [ -f "$repository_dir/$filename" ] || {
        echo "index references missing package: $filename" >&2
        exit 1
    }
done <<EOF
$(awk '$1 == "Filename:" { print $2 }' "$packages_file")
EOF
