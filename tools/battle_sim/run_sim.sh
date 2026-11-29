#!/bin/bash
# Run-Simulation ohne Fenster (siehe run_sim.gd): ein einfacher Bot spielt ganze Runs.
# Speichert nichts, fasst den gespeicherten Run nicht an.
#
# Beispiele:
#   tools/battle_sim/run_sim.sh --runs=10
#   tools/battle_sim/run_sim.sh --runs=1 --verbose --seed=3
# Volle Ausgabe: SIM_FULL=1 tools/battle_sim/run_sim.sh ...
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/../.." || exit 1
if [ -n "$SIM_FULL" ]; then
	exec "$GODOT" --headless --fixed-fps 60 --path . res://tools/battle_sim/run_sim.tscn -- --battle-sim "$@"
else
	"$GODOT" --headless --fixed-fps 60 --path . res://tools/battle_sim/run_sim.tscn -- --battle-sim "$@" 2>&1 | grep -E "^RUN_SUMMARY|^REPORT|^SIM_LOG| Run|SCRIPT ERROR"
fi
