#!/usr/bin/env bash
# Prospera local multiplayer, one click: authoritative server + 2 clients.
#   ./run-local.sh          normal time (1 game day = 1 real hour)
#   ./run-local.sh --test   test time   (1 game day = 4s, 30-day rent = 2 min)
# Server address for clients: config/prospera_config.json ("server_url").
set -u
cd "$(dirname "$0")"
GODOT="${GODOT:-}"
[ -z "$GODOT" ] && [ -x ./godot ] && GODOT=./godot
[ -z "$GODOT" ] && command -v godot >/dev/null && GODOT=godot
[ -z "$GODOT" ] && [ -x "$HOME/workspace/tools/godot/godot" ] && GODOT="$HOME/workspace/tools/godot/godot"
if [ -z "$GODOT" ]; then echo "Godot not found. Set GODOT=/path/to/godot"; exit 1; fi
TEST=""
[ "${1:-}" = "--test" ] && TEST="--test"
DATA="${PROSPERA_DATA:-$PWD/server_db.json}"
echo "Starting Prospera server (data: $DATA) ${TEST:+[TEST TIME]}"
"$GODOT" --headless --path . res://scenes/server.tscn -- --data="$DATA" $TEST &
SERVER_PID=$!
trap 'kill $SERVER_PID 2>/dev/null' EXIT INT TERM
sleep 2
echo "LAN address(es) for a friend on the same WiFi:"
hostname -I 2>/dev/null || ipconfig getifaddr en0 2>/dev/null || true
echo "Friend sets server_url to ws://<that-IP>:7777 in config/prospera_config.json"
"$GODOT" --path . res://scenes/multiplayer.tscn --position 40,40 &
C1=$!
"$GODOT" --path . res://scenes/multiplayer.tscn --position 700,200 &
C2=$!
wait $C1 $C2
echo "Clients closed, stopping server."
