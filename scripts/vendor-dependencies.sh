#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only

set -euo pipefail
IFS=$'\n\t'

readonly GETBIBLESWORD_VERSION='0.4.0'
readonly GETBIBLESWORD_COMMIT='f5115c5a3a3162471af3f7341b0a4265bdfecae0'
# SHA-256 of the uncompressed git archive of this commit.
readonly GETBIBLESWORD_TAR_SHA256='730f31511c46b28bd464b1b87652e8457419d1179dfeb791269b0d20a3fc7651'
readonly SWORD_VERSION='1.9.0'
readonly SWORD_SHA256='42409cf3de2faf1108523e2c5ac0745d21f9ed2a5c78ed878ee9dcc303426b8a'
readonly package_url="https://get.vastdevelopmentmethod.com/api/packages/getBible/generic/getbiblesword/${GETBIBLESWORD_VERSION}"
repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly repository_root
readonly vendor_root="$repository_root/vendor"
readonly getbiblesword_target="$vendor_root/getbiblesword"
readonly sword_target="$vendor_root/sword-${SWORD_VERSION}.tar.gz"
temporary_root="$(mktemp -d)"
readonly temporary_root

cleanup() {
    rm -rf -- "$temporary_root"
}
trap cleanup EXIT INT TERM

download_source() {
    curl --fail --location --proto '=https' --proto-redir '=https' --retry 3 \
        --show-error --silent --tlsv1.2 --output "$2" "$package_url/$1"
}

mkdir -p -- "$vendor_root"

if [[ -d "$getbiblesword_target" ]]; then
    if [[ ! -f "$getbiblesword_target/.getbiblesword-vendor-version" ]] \
        || [[ "$(<"$getbiblesword_target/.getbiblesword-vendor-version")" != "$GETBIBLESWORD_COMMIT" ]]; then
        echo "Refusing to replace an unrecognized vendor/getbiblesword directory." >&2
        exit 1
    fi
else
    readonly source_archive="$temporary_root/getbiblesword.tar.gz"
    download_source "getbiblesword-${GETBIBLESWORD_VERSION}-source.tar.gz" "$source_archive"
    # Verify the complete tagged tree before extracting any path. Hashing the
    # tar stream keeps the source pin independent of gzip implementation details.
    source_digest="$(gzip -dc -- "$source_archive" | sha256sum)"
    if [[ "${source_digest%% *}" != "$GETBIBLESWORD_TAR_SHA256" ]]; then
        echo "getBibleSword source archive does not match the pinned commit $GETBIBLESWORD_COMMIT." >&2
        exit 1
    fi
    mkdir -- "$temporary_root/getbiblesword"
    tar --extract --gzip --file="$source_archive" --directory="$temporary_root/getbiblesword" \
        --strip-components=1 --no-same-owner
    mkdir -p -- "$temporary_root/getbiblesword/generated/getbiblesword"
    printf '%s\n' \
        '// SPDX-License-Identifier: GPL-2.0-only' \
        '#pragma once' \
        '' \
        "#define GETBIBLESWORD_VERSION \"${GETBIBLESWORD_VERSION}\"" \
        '#define GETBIBLESWORD_CONTRACT "getbiblesword.ndjson/v1"' \
        > "$temporary_root/getbiblesword/generated/getbiblesword/version.hpp"
    printf '%s\n' "$GETBIBLESWORD_COMMIT" \
        > "$temporary_root/getbiblesword/.getbiblesword-vendor-version"
    mv -- "$temporary_root/getbiblesword" "$getbiblesword_target"
fi

readonly required_engine_files=(
    'VERSION'
    'LICENSE'
    'ICU-LICENSE.txt'
    'src/c_api.cpp'
    'src/source_encoding.cpp'
    'include/getbiblesword/c_api.h'
    'include/getbiblesword/source_encoding.hpp'
    'generated/getbiblesword/version.hpp'
)
for required_file in "${required_engine_files[@]}"; do
    if [[ ! -f "$getbiblesword_target/$required_file" ]]; then
        echo "Vendored getBibleSword input is missing: $required_file" >&2
        exit 1
    fi
done
if [[ "$(tr -d '\r\n' < "$getbiblesword_target/VERSION")" != "$GETBIBLESWORD_VERSION" ]]; then
    echo "Vendored getBibleSword VERSION does not match the pinned release." >&2
    exit 1
fi

if [[ -f "$sword_target" ]]; then
    printf '%s  %s\n' "$SWORD_SHA256" "$sword_target" \
        | sha256sum --check --strict
else
    readonly temporary_sword="$temporary_root/sword-${SWORD_VERSION}.tar.gz"
    download_source "sword-${SWORD_VERSION}.tar.gz" "$temporary_sword"
    printf '%s  %s\n' "$SWORD_SHA256" "$temporary_sword" \
        | sha256sum --check --strict
    mv -- "$temporary_sword" "$sword_target"
fi

printf 'Vendored getBibleSword %s (%s) and SWORD %s.\n' \
    "$GETBIBLESWORD_VERSION" \
    "$GETBIBLESWORD_COMMIT" \
    "$SWORD_VERSION"
