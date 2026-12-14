#!/usr/bin/env bash

set -euo pipefail

namespace=proton
interface=protonwg
config=/etc/wireguard/proton.conf
netns_config="/etc/netns/$namespace"

die() {
	printf 'proton-netns: %s\n' "$*" >&2
	exit 1
}

require_root() {
	(( EUID == 0 )) || die 'run this helper as root'
}

config_value() {
	local key="$1"
	awk -F= -v key="$key" '
		/^[[:space:]]*\[/ {
			in_interface = ($0 ~ /^\[Interface\][[:space:]]*$/)
		}
		in_interface && $1 ~ "^[[:space:]]*" key "[[:space:]]*$" {
			value = substr($0, index($0, "=") + 1)
			gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
			print value
		}
	' "$config" | tail -n 1
}

set_wireguard_conf() {
	local scope="$1" config_file="$2" attempt
	for ((attempt = 1; attempt <= 5; attempt++)); do
		if [[ "$scope" == host ]]; then
			wg setconf "$interface" "$config_file" && return 0
		else
			ip netns exec "$namespace" wg setconf "$interface" "$config_file" && return 0
		fi
		if ((attempt < 5)); then
			sleep 2
		fi
	done
	die 'could not configure WireGuard after five attempts; check the endpoint and host network'
}

start() {
	require_root
	[[ -r "$config" ]] || die "missing $config; install your Proton WireGuard config first"
	[[ "$(stat -c '%U:%a' "$config")" == 'root:600' ]] || die "$config must be owned by root with mode 600"
	command -v ip >/dev/null || die 'iproute2 is required'
	command -v wg >/dev/null || die 'wireguard-tools is required'
	command -v wg-quick >/dev/null || die 'wireguard-tools is required'

	local addresses dns mtu tmp created_namespace=0 host_interface_created=0
	addresses="$(config_value Address)"
	dns="$(config_value DNS)"
	mtu="$(config_value MTU)"
	[[ -n "$addresses" ]] || die "no Address found in $config"
	[[ -n "$dns" ]] || die "no DNS found in $config"

	install -d -m 755 "$netns_config"
	{
		local -a dns_servers=()
		local server
		IFS=',' read -r -a dns_servers <<< "$dns"
		for server in "${dns_servers[@]}"; do
			server="${server//[[:space:]]/}"
			[[ -n "$server" ]] && printf 'nameserver %s\n' "$server"
		done
	} > "$netns_config/resolv.conf"
	chmod 644 "$netns_config/resolv.conf"
	printf 'hosts: files dns\n' > "$netns_config/nsswitch.conf"
	chmod 644 "$netns_config/nsswitch.conf"

	tmp="$(mktemp)"
	cleanup() {
		local status=$?
		rm -f "$tmp"
		if ((status != 0)); then
			if ((host_interface_created)) && ip link show dev "$interface" >/dev/null 2>&1; then
				ip link del "$interface" 2>/dev/null || true
			fi
			if ((created_namespace)); then
				ip netns del "$namespace" 2>/dev/null || true
			fi
		fi
	}
	trap cleanup EXIT
	wg-quick strip "$config" > "$tmp"

	if ip netns list | awk '{print $1}' | grep -Fxq "$namespace"; then
		ip -n "$namespace" link show "$interface" >/dev/null 2>&1 \
			|| die "namespace $namespace exists without $interface; inspect it before starting"
		set_wireguard_conf namespace "$tmp"
	else
		ip netns add "$namespace"
		created_namespace=1
		ip -n "$namespace" link set lo up
		ip link add "$interface" type wireguard
		host_interface_created=1
		if [[ -n "$mtu" ]]; then
			ip link set "$interface" mtu "$mtu"
		fi
		set_wireguard_conf host "$tmp"
		ip link set "$interface" netns "$namespace"
		host_interface_created=0
	fi

	if [[ -n "$mtu" ]] && ((created_namespace == 0)); then
		ip -n "$namespace" link set "$interface" mtu "$mtu"
	fi
	ip -n "$namespace" address flush dev "$interface"
	local -a ip_addresses=()
	local address
	IFS=',' read -r -a ip_addresses <<< "$addresses"
	for address in "${ip_addresses[@]}"; do
		address="${address//[[:space:]]/}"
		if [[ "$address" == *:* ]]; then
			ip -n "$namespace" address replace "$address" dev "$interface" nodad
		else
			ip -n "$namespace" address replace "$address" dev "$interface"
		fi
	done
	ip -n "$namespace" link set "$interface" up
	ip -n "$namespace" route replace default dev "$interface"
	ip -n "$namespace" -6 route del default dev "$interface" 2>/dev/null || true
	if [[ "$addresses" == *:* ]] && grep -Eq '^[[:space:]]*AllowedIPs[[:space:]]*=.*(::/0|::/1)' "$tmp"; then
		ip -n "$namespace" -6 route replace default dev "$interface"
	fi
	trap - EXIT
	rm -f "$tmp"
	printf 'Proton namespace is up. Launch apps with proton-run.\n'
}

stop() {
	require_root
	if ! ip netns list | awk '{print $1}' | grep -Fxq "$namespace"; then
		exit 0
	fi
	if ip netns pids "$namespace" 2>/dev/null | grep -q .; then
		printf 'Proton namespace still has processes; leaving the tunnel up. Close them, then retry.\n' >&2
		return 1
	fi
	if ip -n "$namespace" link show "$interface" >/dev/null 2>&1; then
		ip -n "$namespace" link set "$interface" down || true
	fi
	ip netns del "$namespace"
}

case "${1:-}" in
	start) start ;;
	stop) stop ;;
	*) die 'usage: proton-netns.sh {start|stop}' ;;
esac
