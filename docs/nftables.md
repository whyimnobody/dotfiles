# nftables on Asura

The ruleset lives in `nftables/nftables.conf` and is installed to
`/etc/nftables.conf` by `scripts/nftables.sh`. `nftables.service` stays
disabled, so installing the file does not filter traffic.

When the service is enabled, new inbound connections are dropped unless they
come from loopback, `tailscale0`, or the trusted VLAN `192.168.50.0/24` on
`wlan0` or `eno3`. Replies to connections this machine started are allowed,
and outbound traffic is left open. Ping still works. Tailscale and Docker
keep their own tables; this file never runs `flush ruleset`.

The VLAN is the trust boundary. A device on `192.168.50.0/24` can open
Syncthing (`22000`, discovery `21027`), Steam's LAN ports (`27036`), and SSH.
A device on another VLAN still cannot, because its source address is not that
subnet, and neither can the internet when the router port-forwards onto
`wlan0`. There is no global IPv6 address on this machine, so on-link IPv6 is
limited to link-local (`fe80::/10`).

Forwarding is intentionally untouched. A drop policy on the forward hook would
cut off Docker bridge traffic.

## Turn it on

```sh
sudo systemctl enable --now nftables.service
sudo nft list table inet asura
```

## Turn it off

`nftables.service` is a one-shot with no stop action, so disabling the unit
leaves the table loaded until the next boot. Delete the table to unload it
now:

```sh
sudo systemctl disable --now nftables.service
sudo nft delete table inet asura
```

## Test

Syncthing listens on `*:22000`, so that port is the probe. Run the checks
after the service is enabled. `sudo nft list table inet asura` must show
table `inet asura`. Table `inet filter` means `/etc/nftables.conf` is still
the Arch example; run `scripts/nftables.sh` and enable the service again.

This machine. Loopback stays open, and outbound traffic still gets out.

```sh
nmap -sT -Pn -p 22000 --reason 127.0.0.1
curl -fsS -o /dev/null -w '%{http_code}\n' https://archlinux.org
```

Port `22000` should be `open`. The curl should print a status code.

From a device on `192.168.50.0/24`:

```sh
nmap -sT -Pn -p 22000 --reason 192.168.50.30
```

`open`. That is the trusted-VLAN rule. From Marceline, the same scan of
`100.80.206.60` should be `open`, because that packet arrives on
`tailscale0`.

From a source that is not the VLAN. This namespace uses a fake interface and
source `10.255.255.2`, so it matches neither the VLAN rule nor `tailscale0`.

```sh
sudo ip netns add fwtest
sudo ip link add fwtest0 type veth peer name fwtest1
sudo ip link set fwtest1 netns fwtest
sudo ip addr add 10.255.255.1/30 dev fwtest0
sudo ip link set fwtest0 up
sudo ip netns exec fwtest ip addr add 10.255.255.2/30 dev fwtest1
sudo ip netns exec fwtest ip link set fwtest1 up
sudo ip netns exec fwtest ip link set lo up
sudo ip netns exec fwtest nmap -sT -Pn -p 22000 --reason 10.255.255.1
```

Expected result: `filtered`, reason `admin-prohibited`. Remove the namespace
afterwards:

```sh
sudo ip link del fwtest0
sudo ip netns del fwtest
```

Ping is a useless deny test. ICMP is allowed from anywhere, including a guest
VLAN.

## Debug

`sudo nft list chain inet asura input` prints a counter on each rule. The
`192.168.50.0/24` counter moves when a laptop on that VLAN connects. The
reject counter moves for the namespace test above.

If LAN sync or Steam local transfers fail while those counters stay at zero,
the packet is not reaching this table. Check the interface and the source
address with `ip -4 addr show wlan0`. The allow rule is that subnet on
`wlan0` or `eno3` only.

If the table is missing after a reboot, the service is disabled. If the
table is still present after disable, delete it with the command in
[Turn it off](#turn-it-off). Disabling the one-shot unit does not unload
rules.

Mosh to `100.80.206.60` (the `asura` command) uses a new UDP port in
`60000:61000` after SSH succeeds. `tailscale0` is allowed in `inet asura`.
If `sudo nft list tables` also shows `inet filter`, that is the Arch example
left behind from a load before this file was installed. Its drop policy
rejects that UDP on every interface, including the tailnet. Reload the
ruleset to remove it:

```sh
sudo systemctl start nftables.service
sudo nft list tables
```

`inet filter` should be gone. An existing Mosh session can keep working
through the established-state rule while a new `asura` connection fails.
That split is this stale table.

## Watching traffic

`bandwhich` is the terminal view, per process. `sniffnet` is the same idea in
a window. Neither one blocks anything.

```sh
bandwhich
sniffnet
```
