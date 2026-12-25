# android-ai-gateway

Turn a rooted Android phone into an intranet AI gateway: the phone joins your
tailnet through Tailscale and runs a resident New API gateway, so any other
device on the tailnet (macOS, Windows, anything) can reach your intranet
models with a single OpenAI-compatible `base_url`.

## Two forms

| Form | Notes | Directory |
| --- | --- | --- |
| **Magisk module (recommended)** | One module, installs fully offline; bundles static tailscaled/tailscale binaries, new-api, and a glibc runtime; starts on boot with a 60s watchdog | `module/`, `pack.sh` |
| Termux + proot (fallback) | Gateway runs unprivileged, safer but more steps; deployed by `install.sh` | `termux/`, `root/`, `mac/`, `templates/` |

## Features

- **Tailscale networking**: bundles static arm64 tailscaled 1.106.6; does not
  occupy Android's VpnService and shows no VPN icon
- **New API gateway**: OpenAI-compatible aggregation, routes by model name to
  upstream channels; ships glibc 2.36 and runs the glibc-linked binary
  directly through its loader
- **Firewall**: iptables only allows inbound gateway traffic from `tailscale0`
- **Self-healing**: `boot.sh` checks tailscaled and new-api every 60 seconds
  and restarts whatever dropped
- **Ops script**: `ops.sh status|ip|login|logs|restart|restart-ts|diag`

## Requirements

- arm64 Android device, rooted, Magisk installed (v20.4+ recommended)
- A Tailscale account (or self-hosted Headscale), plus a preauth key or
  browser authorization
- The phone's network must be able to reach your intranet model service

## Install (Magisk module)

Download `ai-gateway-module.zip` from Releases, or build it yourself (see
"Build from source" below).

1. Magisk → Modules → Install from storage → pick `ai-gateway-module.zip`
2. Reboot the phone
3. Authorize Tailscale (either way):
   - **Preauth key**: `su -c 'echo "tskey-auth-xxxx" > /data/adb/gw/authkey && chmod 600 /data/adb/gw/authkey && sh /data/adb/gw/scripts/ops.sh restart-ts'`
   - **Browser authorization**: `su -c 'sh /data/adb/gw/scripts/ops.sh login'`, then open the printed authorization link
4. Health check: `su -c 'sh /data/adb/gw/scripts/ops.sh status'` — expect
   `gateway: OK` and `tailscale: OK 100.x.y.z`
5. Open `http://127.0.0.1:9983` in the phone browser; first visit is a setup
   wizard — create the admin account there
6. Under "Channels", add your upstream (type OpenAI, Base URL = intranet
   address without `/v1`); under "Tokens", create an `sk-...` token
7. Point clients at `base_url = http://<phone-tailnet-IP>:9983/v1` with that
   token

> If the browser-authorization link shows controlplane JSON instead of a
> login page, you grabbed the wrong link — rerun `ops.sh login` and open the
> `https://login.tailscale.com/a/…` URL.

## Common commands

```sh
su -c 'sh /data/adb/gw/scripts/ops.sh status'      # three health checks
su -c 'sh /data/adb/gw/scripts/ops.sh ip'          # phone tailnet IP
su -c 'sh /data/adb/gw/scripts/ops.sh logs'        # both services' logs
su -c 'sh /data/adb/gw/scripts/ops.sh restart'     # restart gateway only
su -c 'sh /data/adb/gw/scripts/ops.sh restart-ts'  # rebuild tailscaled
su -c 'sh /data/adb/gw/scripts/ops.sh diag'        # glibc loader self-check
```

Change the port: `su -c 'echo 3001 > /data/adb/gw/port && sh /data/adb/gw/scripts/ops.sh restart'`

All data lives in `/data/adb/gw` (`one-api.db` holds channels and tokens,
`ts-state` holds the Tailscale login); uninstalling the module keeps the data.
Back up the SQLite WAL files too: `su -c 'cp /data/adb/gw/one-api.db* /sdcard/Download/'`.

If your intranet upstream also uses `100.64.0.0/10` (overlapping Tailscale's
CGNAT range), `ts-input` will drop its replies. Write the upstream addresses
into `/data/adb/gw/allow-src` (one IP/CIDR per line); `allow-src.sh` inserts
an allow rule at the head of `ts-input`. Then run
`su -c 'sh /data/adb/gw/scripts/ops.sh restart-ts'`.

## Known limitations

- Gateway and tailscaled run as root; the security boundary is iptables
  allowing only `tailscale0` inbound, plus your lock-screen password
- tailscaled needs Android netd routing patched at startup (`start-ts.sh`
  handles it; the watchdog retries after Wi-Fi reconnects)
- arm64 only
- Third-party binaries and build outputs are not in the repo; download the
  ready-made zip from Releases or prepare `bin/` yourself

## Third-party components

- Tailscale (BSD-3-Clause)
- New API (Apache-2.0 and other upstream licenses)
- glibc 2.36 (LGPL-2.1)
- This repo is not affiliated with the upstreams above

## License

Original code and packaging scripts in this repo are under the
MIT Non-Commercial License (MIT-NC), non-commercial use only. Tailscale,
New API, and the glibc runtime packaged in `bin/` follow their own upstream
licenses.
