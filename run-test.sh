#!/usr/bin/env bash
# Test mode: 1 game day = 4 seconds, so a 30-day rent expires in ~2 minutes.
exec "$(dirname "$0")/run-local.sh" --test
