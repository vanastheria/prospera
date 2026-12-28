# Prospera Multiplayer — Stage 1

Technology: Godot 4.8 (existing project/assets reused), authoritative Godot
headless server over WebSocket (TCP; works for desktop/Android/web clients),
JSON config, JSON server persistence. Money, contracts, inventory and hidden
gold deposits live and are validated on the server only; unsurveyed gold
positions are never sent to clients (survey returns poor/medium/rich only).

## Run
Server:
```
godot --headless --path . res://scenes/server.tscn -- --data=/path/server_db.json
```
Client (Port Prospera only in stage 1): register an account, then login.
Passwords are stored salted+iterated SHA-256 hashed on the server only;
one account cannot be logged in twice at once. Buttons appear only near the
related building; tap a plot to see empty/rented, owner and days left.
```
godot --path . res://scenes/multiplayer.tscn -- --host=127.0.0.1
# online (after Van approves hosting, see server/HOSTING.md):
godot --path . res://scenes/multiplayer.tscn -- --url=wss://prospera.example.com/ws
```
Test speed override (1 game day = 1 real second instead of 1 real hour):
add `-- --day-seconds=1` to the server command.

All balance numbers: `config/prospera_config.json`
(1 day = 3600s real, contracts 30/60/180 days = 100/180/450 coins,
build 3–5 days cutting into rent, max 3 contracts, 5-day expiry warning +
owner renewal priority, building stays for the next tenant, random deposits
with rare very-rich spots that deplete and respawn, offline production until
warehouse full, gold price drops when sold and recovers, free river panning).

## Automated test (2 players at once + relogin persistence)
```
godot --headless --path . res://scenes/server.tscn -- --data=/tmp/db.json --day-seconds=1 &
godot --headless --path . res://scenes/test_bot.tscn -- --name=Alice --x=24 --y=40 &
godot --headless --path . res://scenes/test_bot.tscn -- --name=Bram  --x=40 --y=38
godot --headless --path . res://scenes/test_bot.tscn -- --name=Alice --mode=wrongpass
# restart the server with the same --data file, then:
godot --headless --path . res://scenes/test_bot.tscn -- --name=Bram --mode=relogin
```

Not in stage 1 (per instructions): auctions, mine partnerships, hired
workers, player trading, other cities (Gullhaven/Coralport remain in the
single-player map only).

## Cara mengetes lokal (sekali klik)
Hosting ditunda — tidak ada deploy/beli apa pun. Server tetap otoritatif
lokal; alamat server ada di `config/prospera_config.json` → `"server_url"`
(default `ws://127.0.0.1:7777`), jadi nanti pindah online tinggal ganti itu.

- Linux/macOS: `./run-local.sh` — server + 2 klien terbuka.
- Windows: klik dua kali `run-local.bat` (set `GODOT` ke path Godot.exe
  bila perlu).
- Mode tes waktu dipercepat: `./run-test.sh` atau `run-test.bat`
  (server `--test`: 1 hari game = 4 detik dari `test_day_seconds`,
  sewa 30 hari habis dalam ±2 menit, bangun tambang 3–5 hari = 12–20 detik).
- Di tiap klien: Register akun berbeda, lalu Login — form login hilang
  setelah masuk. Jalan WASD/klik kanan; tombol hanya muncul dekat bangunan
  terkait; ketuk petak untuk status lahan.
- Data server: `server_db.json` di folder proyek (hapus untuk mulai bersih).

## Teman di WiFi yang sama ikut main
1. Host menjalankan `run-local.sh` / `run-local.bat`; skrip menampilkan
   alamat IP LAN host (mis. `192.168.1.10`). Bila firewall bertanya,
   izinkan Godot di jaringan Private / port TCP 7777.
2. Teman membuka proyek yang sama, mengubah di
   `config/prospera_config.json`: `"server_url": "ws://192.168.1.10:7777"`
   (IP host), lalu menjalankan klien saja:
   `godot --path . res://scenes/multiplayer.tscn`
   (atau sekali jalan tanpa ubah config: tambah `-- --host=192.168.1.10`).
3. Teman Register + Login dengan akunnya sendiri. Syarat: WiFi yang sama,
   router tidak mengaktifkan AP/client isolation. Ini LAN saja, bukan
   internet — hosting online menunggu persetujuan Van.
