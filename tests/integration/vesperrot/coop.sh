#!/bin/bash
# Two games play one fight through a room server.
# usage: coop.sh ws://127.0.0.1:8790 <empty folder> [leave-host|leave-guest|cut-host|cut-guest|find]   (server: npx wrangler dev -c server/wrangler.jsonc --port 8790)
export VESPERROT_SERVER=$1; out=$2; mkdir -p "$out"; rm -f "$out/code"
play() { XDG_DATA_HOME="$out/$1" timeout 260 godot --headless --path . -s tests/integration/vesperrot/coop_player.gd -- "$1" "$out/code" $2 > "$out/$1.txt" 2>&1; }
how() { [ "$3" = find ] && echo find; [ "${3#*-}" = "$1" ] && echo "${3%-*}"; }
play host "$(how host "" "$3")" & play guest "$(how guest "" "$3")" & wait
grep -hE "^\[|SCRIPT ERROR|at: .*(coop|main)\.gd" "$out/host.txt" "$out/guest.txt"
