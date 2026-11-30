#!/usr/bin/env bash
# Client benchmark on a GPU box: gs-game's generic GSGamePerfBench (no bench subclass here) playing res://game/bfh.tscn.
#   tools/perf_bench.sh [--box staging02] [--headless] [--ab DIR_A DIR_B] [-- bench args]   (see gs_game_perf_bench.sh)
export GPU_XORG=${GPU_XORG:-1}
export PERF_BENCH_SCENE=res://addons/gs_game/qa/gs_game_perf_bench_any.tscn
sep=--
for a in "$@"; do [ "$a" = -- ] && sep=; done
exec bash "$(dirname "$0")/../addons/gs_game/tools/gs_game_perf_bench.sh" "$@" $sep --scene res://game/bfh.tscn
