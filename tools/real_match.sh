#!/usr/bin/env bash
# The real-match review: gs-game's shared driver (docs/real-match.md there) with tools/real_match.conf.
exec bash "$(dirname "$0")/../addons/gs_game/tools/gs_game_real_match.sh" "$@"
