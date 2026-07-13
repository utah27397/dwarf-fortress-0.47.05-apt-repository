#!/bin/sh
set -eu

repository_dir=${1:-public}
config_file=${PACKAGES_CONFIG:-config/packages.tsv}
packages_file=$repository_dir/dists/stable/main/binary-amd64/Packages
public_key=$repository_dir/df04705-signing-public.asc

for command in gpg gpgv; do
    command -v "$command" >/dev/null 2>&1 || {
        echo "$command is required" >&2
        exit 1
    }
done

for required in \
    "$repository_dir/dists/stable/Release" \
    "$repository_dir/dists/stable/main/binary-amd64/Packages.gz" \
    "$repository_dir/dists/stable/main/binary-all/Packages.gz" \
    "$public_key"; do
    [ -s "$required" ] || {
        echo "missing or empty repository file: $required" >&2
        exit 1
    }
done

keyring=$(mktemp "${TMPDIR:-/tmp}/df04705-signing-key.XXXXXX.gpg")
trap 'rm -f "$keyring"' EXIT HUP INT TERM
gpg --batch --yes --dearmor --output "$keyring" "$public_key"

for deb in "$repository_dir"/pool/main/*.deb; do
    signature=$deb.asc
    [ -s "$signature" ] || {
        echo "missing detached package signature: $signature" >&2
        exit 1
    }
    gpgv --keyring "$keyring" "$signature" "$deb"
done

if [ "${REQUIRE_RELEASE_SIGNATURES:-0}" = 1 ]; then
    for signed_metadata in \
        "$repository_dir/dists/stable/InRelease" \
        "$repository_dir/dists/stable/Release.gpg"; do
        [ -s "$signed_metadata" ] || {
            echo "missing signed repository metadata: $signed_metadata" >&2
            exit 1
        }
    done
    gpgv --keyring "$keyring" "$repository_dir/dists/stable/InRelease"
    gpgv --keyring "$keyring" "$repository_dir/dists/stable/Release.gpg" \
        "$repository_dir/dists/stable/Release"
fi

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

rm -f "$keyring"
trap - EXIT HUP INT TERM
