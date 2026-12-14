# Quartz study site on Asura

The study repo builds Quartz 5.4.2 into `/var/lib/caddy/study`. Caddy serves that directory directly with `file_server` at `http://study.test`; `try_files` maps Quartz extensionless page URLs to their generated `.html` files. No background preview server is required. Tailscale Serve and split-DNS forward the existing loopback Caddy listener. The wider Obsidian vault and private course work are not served.

Create the document root once, owned by your account and readable by the `caddy` group:

```sh
sudo install -d -o "$USER" -g caddy -m 2750 /var/lib/caddy/study
```

The route is in `~/.dotfiles/caddy/Caddyfile`. Install or refresh the managed Caddy configuration with:

```sh
~/.dotfiles/scripts/caddy.sh
```

Build or rebuild from the study repo:

```sh
cd ~/study
pnpm install --frozen-lockfile
pnpm run site:build
```

JupyterLab remains separate at `http://jupyter.test`.
