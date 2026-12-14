# ProtonVPN network namespace

The optional `proton-netns.service` runs Proton WireGuard in a dedicated
`proton` network namespace. Tailscale and ordinary host traffic stay on the
host. Commands launched with `proton-run` use the namespace; its only network
interfaces are loopback and the Proton WireGuard interface, so it has no
alternate route if the tunnel goes down. Use the helper and service as the
only supported way to bring this tunnel up. Do not run `wg-quick up proton`:
that would apply the full-tunnel route in the host namespace.

This isolates networking for a process. It does not isolate its files or
desktop IPC. A browser launched through `proton-run` can still access your
user files and session services. Use a separate browser profile and instance
for a Proton browser.

## One-time setup

1. Install the WireGuard configuration from your [Proton account](https://account.protonvpn.com/)
   → Downloads → WireGuard configuration. Select the server you want and
   download its Linux configuration.
2. Install the private config with root-only permissions. Replace the source
   path with the downloaded file:

   ```sh
   sudo install -D -o root -g root -m 600 \
     ~/Downloads/your-proton-config.conf /etc/wireguard/proton.conf
   ```

   Keep the config out of this repository. The setup checks that it is owned
   by root and has mode `600`; it also requires `Address` and `DNS` in the
   `[Interface]` section. The helper also writes namespace-specific resolver
   files so glibc uses Proton DNS directly instead of the host's
   `systemd-resolved` socket.
3. Install and start the optional boot service:

   ```sh
   ./scripts/proton-vpn.sh install
   ```

   The Arch setup installs `wireguard-tools`, `iproute2`, and `curl`. If the
   shell command has not been reloaded after stowing `local-bin`, open a new
   shell or run `local-bin/.local/bin/proton-run` directly.

## Use

```sh
proton-run curl -4 https://ip.me
proton-run qbittorrent
proton-run firefox --no-remote -P
```

On Firefox's first Proton launch, create a dedicated profile in the profile
manager. `--no-remote` keeps Firefox from handing the request to an existing
host instance. Quit any host Firefox or qBittorrent instance before launching
that application through Proton; single-instance IPC can hand requests to the
host process. GUI access uses the current Wayland/X11 display and session bus,
which means this is not a desktop sandbox.

The first `proton-run` call may prompt for your sudo password. The host's
normal internet and Tailscale remain available to other applications. A
desktop entry cannot answer a terminal sudo prompt; use a graphical askpass
program or configure a reviewed, narrowly scoped sudoers rule if you need
passwordless desktop launching. The setup script does not add that privilege
rule.

## Check the connection and kill switch

Compare the host and namespace IPv4 addresses:

```sh
curl -4 https://ip.me
proton-run curl -4 --max-time 10 https://ip.me
sudo ip netns exec proton wg show
```

The public addresses should differ, and `wg show` should report a recent
handshake after traffic is sent. DNS comes from the config's `DNS` value and
is written to `/etc/netns/proton/resolv.conf`; the namespace's
`nsswitch.conf` uses `files dns` to avoid the host `systemd-resolved` socket.
WireGuard configuration is retried five times at startup to allow host DNS
or networking to become available after `network-online.target`.

To check fail-closed behaviour, lower the namespace interface:

```sh
sudo ip -n proton link set protonwg down
proton-run curl --max-time 5 https://ip.me
sudo ip -n proton link set protonwg up
```

The request should fail while the interface is down. The host and Tailscale
should continue working. IPv6 is routed through WireGuard only when the
Proton config provides an IPv6 interface address and the peer allows `::/0`
or `::/1`; otherwise this namespace has no IPv6 default route.

## Service and cleanup

```sh
systemctl status proton-netns.service
sudo systemctl restart proton-netns.service
```

Stop and restart only after closing apps launched with `proton-run`. If
namespace processes remain, the stop action refuses and leaves the tunnel up,
so those apps continue through Proton. They remain in the isolated namespace
and cannot fall back to the host network. Check remaining processes with:

```sh
sudo ip netns pids proton
```

Once the processes exit, the helper can remove the namespace. If a restart was
refused, clean up the old namespace and restart the service:

```sh
sudo /usr/local/libexec/proton-netns stop
sudo systemctl restart proton-netns.service
```

To disconnect instead, clean up the namespace and stop the service:

```sh
sudo /usr/local/libexec/proton-netns stop
sudo systemctl stop proton-netns.service
```

To disable it at boot, use `sudo systemctl disable proton-netns.service`.
To reconnect after the interface has been manually lowered, bring it up with
`sudo ip -n proton link set protonwg up`.
