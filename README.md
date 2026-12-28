# Prospera

2D isometric gold-mining RPG (Godot 4.8). An island full of gold: buy tools,
survey land, rent a plot (30/60/180-day contracts), build a mine, dig, and
sell gold at a fluctuating price. All in-game text is English.

## Play in the browser (GitHub Pages)

The web client is built by GitHub Actions (`.github/workflows/pages.yml`) and
deployed to GitHub Pages: https://vanastheria.github.io/prospera/

**Important:** GitHub Pages only hosts the static web *client*. The
multiplayer *server* cannot run on Pages — it must run elsewhere (locally for
now, see `README-MULTIPLAYER.md`). The client connects to `server_url` in
`config/prospera_config.json` (default `ws://127.0.0.1:7777` for local/LAN
testing; use `wss://` once the server is hosted online).

## Assets note

Binary PNG assets are stored as `assets.zip.b64` (base64 text) because the
upload path used for this repository only accepts UTF-8 text files. The
Pages workflow decodes it before exporting. To work locally, decode it first:

```sh
base64 -d assets.zip.b64 > assets.zip && unzip assets.zip
```

## Run locally

See `README-MULTIPLAYER.md`. Quick start: `./run-local.sh` (server + 2
clients) or `./run-test.sh` (accelerated time).
