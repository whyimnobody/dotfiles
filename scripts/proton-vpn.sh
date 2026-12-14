#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
config=/etc/wireguard/proton.conf

if [[ "${1:-}" != install || $# -ne 1 ]]; then
	printf 'usage: %s install\n' "$0" >&2
	exit 2
fi

if ! sudo test -r "$config"; then
	cat >&2 <<EOF
Proton config is missing. Download a WireGuard configuration from your
Proton account, then install it with:
  sudo install -D -o root -g root -m 600 /path/to/proton.conf $config
EOF
	exit 1
fi

if [[ "$(sudo stat -c '%U:%a' "$config")" != 'root:600' ]]; then
	printf '%s must be owned by root with mode 600\n' "$config" >&2
	exit 1
fi

sudo install -Dm755 "$repo_root/scripts/proton-netns.sh" \
	/usr/local/libexec/proton-netns
sudo install -Dm644 "$repo_root/systemd/proton-netns.service" \
	/etc/systemd/system/proton-netns.service
sudo systemctl daemon-reload
sudo systemctl enable --now proton-netns.service
