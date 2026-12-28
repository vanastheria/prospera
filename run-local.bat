@echo off
rem Prospera local multiplayer, one click: authoritative server + 2 clients.
rem   run-local.bat          normal time (1 game day = 1 real hour)
rem   run-local.bat --test   test time   (1 game day = 4s, 30-day rent = 2 min)
rem Set GODOT to your Godot exe if it is not godot.exe next to this file / on PATH.
cd /d %~dp0
if "%GODOT%"=="" set GODOT=godot.exe
set TEST=
if "%~1"=="--test" set TEST=--test
echo Starting Prospera server %TEST%
start "Prospera Server" /min "%GODOT%" --headless --path . res://scenes/server.tscn -- --data="%CD%\server_db.json" %TEST%
timeout /t 2 /nobreak >nul
echo Your LAN address for a friend on the same WiFi (IPv4 below):
ipconfig | findstr /i "IPv4"
echo Friend sets server_url to ws://^<that-IP^>:7777 in config\prospera_config.json
echo If Windows Firewall asks, allow Godot on Private networks.
start "Prospera Client 1" "%GODOT%" --path . res://scenes/multiplayer.tscn --position 40,40
start "Prospera Client 2" "%GODOT%" --path . res://scenes/multiplayer.tscn --position 700,200
echo Close the two client windows, then close the minimized server window.
pause
