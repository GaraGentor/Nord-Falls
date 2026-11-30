#!/bin/bash
# Run-Simulation auf mehreren Prozessen gleichzeitig, danach ein gemeinsamer Bericht.
#
#   tools/battle_sim/run_parallel.sh <Prozesse> <Runs pro Prozess> [Optionen von run_sim.sh ...]
#   tools/battle_sim/run_parallel.sh 6 50 --maxed
#
# Jeder Prozess bekommt einen eigenen Seed. --meta ergibt hier keinen Sinn (jeder Prozess hätte seinen eigenen
# Fortschritt), dafür run_sim.sh mit einem Prozess nehmen. Die RUN-Zeilen landen in $SIM_OUT (Standard: /tmp).
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/../.." || exit 1
JOBS="${1:-4}"
RUNS="${2:-25}"
shift 2
OUT="${SIM_OUT:-${TMPDIR:-/tmp}}/run_parallel_$$"
mkdir -p "$OUT"
BASE_SEED=$RANDOM
pids=()
for i in $(seq 1 "$JOBS"); do
	"$GODOT" --headless --fixed-fps 60 --path . res://tools/battle_sim/run_sim.tscn -- --battle-sim \
		--runs="$RUNS" --seed=$((BASE_SEED + i)) "$@" > "$OUT/part_$i.log" 2>&1 &
	pids+=($!)
done
# Abbruch (Strg+C) beendet auch alle Godot-Prozesse
trap 'kill "${pids[@]}" 2>/dev/null; exit 1' INT TERM
wait "${pids[@]}"
grep -h "^RUN|" "$OUT"/part_*.log > "$OUT/all_runs.txt"
grep -h "SCRIPT ERROR" "$OUT"/part_*.log | sort | uniq -c
exec "$GODOT" --headless --path . res://tools/battle_sim/run_sim.tscn -- --battle-sim --report-from="$OUT/all_runs.txt" --chronicle-dir="$OUT/chronik" "$@" 2>&1 | grep "^REPORT"
