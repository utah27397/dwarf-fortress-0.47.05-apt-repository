#!/bin/sh
set -eu

package_dir=${1:-packages}
output_dir=${2:-public}
config_file=${PACKAGES_CONFIG:-config/packages.tsv}
release_config=${RELEASE_CONFIG:-config/apt-ftparchive.conf}
signature_dir=${SIGNATURE_DIR:-signatures}
signature_allowlist=${PACKAGE_SIGNATURE_ALLOWLIST:-config/package-signing-allowlist.tsv}
public_key=${PUBLIC_KEY:-keys/df04705-signing-public.asc}
source_list=${SOURCE_LIST:-config/df04705-packaging.sources}

if [ "${REQUIRE_RELEASE_SIGNATURES:-0}" = 1 ] ||
    [ "${GENERATE_MISSING_PACKAGE_SIGNATURES:-0}" = 1 ]; then
    if [ -z "${APT_SIGNING_KEY_ID:-}" ]; then
        echo "APT_SIGNING_KEY_ID is required for signing" >&2
        exit 1
    fi
fi

for command in apt-ftparchive dpkg dpkg-deb dpkg-scanpackages gpg gpgv gzip sha256sum xz; do
    command -v "$command" >/dev/null 2>&1 || {
        echo "$command is required" >&2
        exit 1
    }
done

[ -d "$package_dir" ] || {
    echo "package directory does not exist: $package_dir" >&2
    exit 1
}
[ -r "$public_key" ] || {
    echo "public signing key does not exist or is unreadable: $public_key" >&2
    exit 1
}
[ -r "$source_list" ] || {
    echo "APT source definition does not exist or is unreadable: $source_list" >&2
    exit 1
}

tmp=$(mktemp -d "${TMPDIR:-/tmp}/apt-repository.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/pool/main" "$tmp/dists/stable/main/binary-amd64" "$tmp/dists/stable/main/binary-all"
: > "$tmp/package-versions.tsv"
gpg --batch --yes --dearmor --output "$tmp/signing-key.gpg" "$public_key"
cp "$public_key" "$tmp/df04705-signing-public.asc"
cp "$source_list" "$tmp/df04705-packaging.sources"

expected_count=0
while IFS="$(printf '\t')" read -r package repository architecture; do
    case "$package" in
        ''|'#'*) continue ;;
    esac
    expected_count=$((expected_count + 1))
    found=0
    selected_deb=
    selected_version=
    for deb in "$package_dir"/*.deb; do
        [ -f "$deb" ] || continue
        actual_package=$(dpkg-deb -f "$deb" Package)
        actual_architecture=$(dpkg-deb -f "$deb" Architecture)
        if [ "$actual_package" = "$package" ] && [ "$actual_architecture" = "$architecture" ]; then
            found=$((found + 1))
            actual_version=$(dpkg-deb -f "$deb" Version)
            if [ -z "$selected_deb" ] || dpkg --compare-versions "$actual_version" gt "$selected_version"; then
                selected_deb=$deb
                selected_version=$actual_version
            fi
        fi
    done
    if [ "$found" -eq 0 ]; then
        echo "found no $package ($architecture) package" >&2
        exit 1
    fi
    echo "selected $package $selected_version ($architecture)"
    signature=$signature_dir/$(basename "$selected_deb").asc
    if [ ! -r "$signature" ]; then
        if [ "${GENERATE_MISSING_PACKAGE_SIGNATURES:-0}" != 1 ]; then
            echo "missing detached signature: $signature" >&2
            exit 1
        fi
        [ -r "$signature_allowlist" ] || {
            echo "package signature allowlist does not exist or is unreadable: $signature_allowlist" >&2
            exit 1
        }

        filename=$(basename "$selected_deb")
        approved_sha256=$(awk -F '\t' -v filename="$filename" \
            '$1 == filename { print $2; exit }' "$signature_allowlist")
        [ -n "$approved_sha256" ] || {
            echo "package is not approved for automatic signing: $filename" >&2
            exit 1
        }
        approved_sha256=$(printf '%s' "$approved_sha256" | tr '[:upper:]' '[:lower:]')
        actual_sha256=$(sha256sum "$selected_deb" | awk '{ print $1 }')
        if [ "$actual_sha256" != "$approved_sha256" ]; then
            echo "package SHA-256 does not match signing approval: $filename" >&2
            echo "expected: $approved_sha256" >&2
            echo "actual:   $actual_sha256" >&2
            exit 1
        fi

        mkdir -p "$tmp/generated-signatures"
        signature=$tmp/generated-signatures/$filename.asc
        if [ -n "${APT_SIGNING_PASSPHRASE:-}" ]; then
            printf '%s' "$APT_SIGNING_PASSPHRASE" | gpg --batch --yes \
                --pinentry-mode loopback --passphrase-fd 0 \
                --local-user "$APT_SIGNING_KEY_ID" --armor \
                --output "$signature" --detach-sign "$selected_deb"
        else
            gpg --batch --yes --local-user "$APT_SIGNING_KEY_ID" --armor \
                --output "$signature" --detach-sign "$selected_deb"
        fi
    fi
    gpgv --keyring "$tmp/signing-key.gpg" "$signature" "$selected_deb"
    cp "$selected_deb" "$tmp/pool/main/"
    cp "$signature" "$tmp/pool/main/"
    printf '%s\t%s\n' "$package" "$selected_version" >> "$tmp/package-versions.tsv"
done < "$config_file"

actual_count=$(find "$tmp/pool/main" -maxdepth 1 -type f -name '*.deb' | wc -l)
if [ "$actual_count" -ne "$expected_count" ]; then
    echo "package filenames collide: expected $expected_count files, copied $actual_count" >&2
    exit 1
fi

for deb in "$tmp"/pool/main/*.deb; do
    depends=$(dpkg-deb -f "$deb" Depends 2>/dev/null || true)
    [ -n "$depends" ] || continue
    printf '%s\n' "$depends" | tr ',|' '\n\n' | while IFS= read -r dependency; do
        dependency=$(printf '%s' "$dependency" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        dependency_name=$(printf '%s' "$dependency" | sed 's/[[:space:](].*//; s/:any$//')
        selected_dependency_version=$(awk -F '\t' -v name="$dependency_name" \
            '$1 == name { print $2; exit }' "$tmp/package-versions.tsv")
        [ -n "$selected_dependency_version" ] || continue

        constraint=$(printf '%s' "$dependency" | sed -n 's/^[^(]*(\([^)]*\)).*$/\1/p')
        [ -n "$constraint" ] || continue
        operator=$(printf '%s' "$constraint" | awk '{ print $1 }')
        required_version=$(printf '%s' "$constraint" | awk '{ print $2 }')
        if ! dpkg --compare-versions "$selected_dependency_version" "$operator" "$required_version"; then
            owner=$(dpkg-deb -f "$deb" Package)
            echo "$owner dependency is not satisfied by the selected package: $dependency" >&2
            echo "selected $dependency_name version: $selected_dependency_version" >&2
            exit 1
        fi
    done
done

(cd "$tmp" && dpkg-scanpackages --multiversion pool/main /dev/null) > "$tmp/Packages.all"

awk -v RS='' -v ORS='\n\n' '$0 ~ /(^|\n)Architecture: (amd64|all)(\n|$)/' \
    "$tmp/Packages.all" > "$tmp/dists/stable/main/binary-amd64/Packages"
awk -v RS='' -v ORS='\n\n' '$0 ~ /(^|\n)Architecture: all(\n|$)/' \
    "$tmp/Packages.all" > "$tmp/dists/stable/main/binary-all/Packages"

for packages in "$tmp"/dists/stable/main/binary-*/Packages; do
    gzip -n -9 -c "$packages" > "$packages.gz"
    xz -9 -c "$packages" > "$packages.xz"
done

(cd "$tmp" && apt-ftparchive -c "$OLDPWD/$release_config" release dists/stable) \
    > "$tmp/dists/stable/Release"

if [ -n "${APT_SIGNING_KEY_ID:-}" ]; then
    if [ -n "${APT_SIGNING_PASSPHRASE:-}" ]; then
        printf '%s' "$APT_SIGNING_PASSPHRASE" | gpg --batch --yes \
            --pinentry-mode loopback --passphrase-fd 0 --local-user "$APT_SIGNING_KEY_ID" \
            --output "$tmp/dists/stable/Release.gpg" --detach-sign "$tmp/dists/stable/Release"
        printf '%s' "$APT_SIGNING_PASSPHRASE" | gpg --batch --yes \
            --pinentry-mode loopback --passphrase-fd 0 --local-user "$APT_SIGNING_KEY_ID" \
            --output "$tmp/dists/stable/InRelease" --clearsign "$tmp/dists/stable/Release"
    else
        gpg --batch --yes --local-user "$APT_SIGNING_KEY_ID" \
            --output "$tmp/dists/stable/Release.gpg" --detach-sign "$tmp/dists/stable/Release"
        gpg --batch --yes --local-user "$APT_SIGNING_KEY_ID" \
            --output "$tmp/dists/stable/InRelease" --clearsign "$tmp/dists/stable/Release"
    fi
fi

rm "$tmp/Packages.all" "$tmp/package-versions.tsv" "$tmp/signing-key.gpg"
rm -rf "$tmp/generated-signatures"
rm -rf "$output_dir"
mv "$tmp" "$output_dir"
trap - EXIT HUP INT TERM
