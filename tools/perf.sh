#!/usr/bin/env bash
# The Nightly Performance tab contract (gs-game tools/gs_game_perf.sh): server = the headless soak, client = gs-game's
# generic bench (tools/perf_bench.sh) on res://game/bfh.tscn.
export PERF_GAME=buses-from-hell
export PERF_SERVER_SCENE=res://tools/soak.tscn
export PERF_SERVER_BOTS_ARG='--bots %d'
export PERF_SERVER_MAP_ARG='--map %s'
exec bash "$(dirname "$0")/../addons/gs_game/tools/gs_game_perf.sh" "$@"
