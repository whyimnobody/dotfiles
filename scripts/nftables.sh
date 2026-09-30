#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_config="$repo_root/nftables/nftables.conf"
target="/etc/nftables.conf"

if ! command -v nft >/dev/null 2>&1; then
	echo "nftables is not installed" >&2
	exit 1
fi

sudo nft -c -f "$source_config"

if [[ ! -f "$target" ]] || ! cmp -s "$source_config" "$target"; then
	sudo install -m 644 "$source_config" "$target"
fi

# A disabled service stays off, so installing the file does not filter.
# An already-enabled service is reloaded so a stale table is removed.
if systemctl is-enabled --quiet nftables.service; then
	sudo systemctl start nftables.service
else
	sudo systemctl disable nftables.service
fi
