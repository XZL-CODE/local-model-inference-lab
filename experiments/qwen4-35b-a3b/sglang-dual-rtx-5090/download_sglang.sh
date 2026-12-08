#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

revision=1aa4540dc6805eb907f904d16592c15707f98b76
archive=vendor/sglang-1aa4540.tar.gz
digest=206192a09a7bdf5fb6ded5bacccc46cf0b5080696412a19a1225c9913d447fca

if [[ -f "$archive" ]]; then
    printf '%s  %s\n' "$digest" "$archive" | sha256sum -c -
    exit
fi

mkdir -p vendor
temporary_archive="$(mktemp "${archive}.XXXXXX")"
trap 'rm -f -- "$temporary_archive"' EXIT
curl --fail --location --show-error --output "$temporary_archive" \
    "https://codeload.github.com/sgl-project/sglang/tar.gz/$revision"
printf '%s  %s\n' "$digest" "$temporary_archive" | sha256sum -c -
mv -- "$temporary_archive" "$archive"
