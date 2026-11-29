#!/bin/bash
# Kampf-Simulation ohne Fenster (siehe battle_sim.gd). Speichert nichts, fasst den gespeicherten Run nicht an.
#
# Beispiele:
#   tools/battle_sim/battle_sim.sh --battles=50 --depth=1
#   tools/battle_sim/battle_sim.sh --battles=20 --depth=3 --level=20 --team=Name1,Name2,Name3
#   tools/battle_sim/battle_sim.sh --battles=10 --boss --verbose
#
# Optionen: --battles=N  --depth=1..5  --level=L  --team-size=N  --team=a,b,c  --enemies=N  --boss
#           --random-bot (zufällige Züge statt bester Zug)  --seed=N  --verbose
# Volle Ausgabe: SIM_FULL=1 tools/battle_sim/battle_sim.sh ...
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/../.." || exit 1
if [ -n "$SIM_FULL" ]; then
	exec "$GODOT" --headless --fixed-fps 60 --path . res://tools/battle_sim/battle_sim.tscn -- --battle-sim "$@"
else
	"$GODOT" --headless --fixed-fps 60 --path . res://tools/battle_sim/battle_sim.tscn -- --battle-sim "$@" 2>&1 | grep -E "^SIM|SCRIPT ERROR|ERROR:" 
fi
