# Prospera online hosting — options for Van (nothing purchased)

Researched 29 Dec 2026. Prices change; confirm before buying. The server is a
Godot headless WebSocket process; clients connect with `wss://` (TLS).

| Option | Spec | Cost | Notes |
|---|---|---|---|
| Fly.io | shared-cpu-1x, 512 MB | **$3.69/month** always-on (cheapest regions; Singapore region costs more) + volume ~$0.15/GB | TLS hostname included (`*.fly.dev`), deploy container; easiest wss. Source: docs.fly.io/about/pricing |
| Hetzner Cloud CX22/CX23 | 2 vCPU, 4 GB, 40 GB | **~€4.49/month** ex-VAT (prices rose in 2026; some pages still show €3.79) | Cheapest VPS power; Singapore datacenter exists; needs own domain + Caddy for Let's Encrypt wss. Source: hetzner.com/cloud |
| DigitalOcean Basic | 1 vCPU, 1 GB, 25 GB | **$6/month** | Singapore region, simple panel; needs domain + Caddy for wss. Source: digitalocean.com/pricing/droplets |

Recommendation: Fly.io for the friend test (TLS included, no domain needed),
Hetzner Singapore if it becomes a real always-on world (more RAM per coin,
lower latency to Indonesia). A domain (for VPS+Caddy) is an extra yearly cost
paid to a registrar — not included above.

## Prepared config (not deployed)
- `server/Caddyfile` — reverse proxy `wss://your-domain/ws` -> Godot `ws://127.0.0.1:7777`, automatic Let's Encrypt.
- `server/fly.toml` — Fly.io app, internal port 7777, persistent volume for the JSON DB.
- `server/prospera-server.service` — systemd unit for a VPS.
- Client: `godot --path . res://scenes/multiplayer.tscn -- --url=wss://your-domain/ws`
- Server direct TLS alternative: `-- --tls-cert=cert.pem --tls-key=key.pem`
  (config keys `tls_cert_path`/`tls_key_path`, `public_server_url`).
