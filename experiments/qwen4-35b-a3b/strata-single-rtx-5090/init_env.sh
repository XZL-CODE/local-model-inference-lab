#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
mkdir -p packages logs
exec > >(tee -a logs/init.log) 2>&1

if ! command -v aria2c >/dev/null; then
    apt-get update
    apt-get install -y aria2
fi
release="https://github.com/Niko1221/Strata/releases/download/v0.2.28"

install_bundle() {
    local name="$1" digest="$2" target="$3"
    if [[ ! -f "packages/$name" ]]; then
        (
            if [[ -r /etc/network_turbo ]]; then
                set +u
                source /etc/network_turbo
                set -u
            fi
            curl --fail --location --continue-at - --output "packages/$name.part" "$release/$name"
        )
        printf '%s  %s\n' "$digest" "packages/$name.part" | sha256sum --check
        mv -- "packages/$name.part" "packages/$name"
    else
        printf '%s  %s\n' "$digest" "packages/$name" | sha256sum --check
    fi
    mkdir -p "$target"
    tar -xzf "packages/$name" -C "$target"
}
install_bundle strata-control-0.1.76-linux-x86_64.tar.gz \
    789524bf1d9b140260c519648bc4afe3df63810b258838b98e1872dae9bb5274 control
install_bundle strata-q4-lite-0.1.76-linux-x86_64-cuda-cuda13.tar.gz \
    f65d423d202d4ead1e09ed7b69e6042dce4de8c92457bc2752f106c1ff018f8e engine
control/python/bin/python3 control/serve/server.py --help >/dev/null
ldd -r engine/strata > logs/engine-libraries.log
if grep -E "not found|undefined symbol" logs/engine-libraries.log; then
    exit 1
fi
