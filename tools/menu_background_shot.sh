#!/usr/bin/env bash
# Start-menu background stills of this game's live bot match, on a GPU box (gs-game's docs/real-match.md, "Menu background stills"):
#   gs-bootstrap/tools/gpu.sh shot <game> tools/menu_background_shot.sh
exec bash "$(dirname "$0")/../addons/gs_game/tools/gs_game_menu_background_shot.sh" --background-distance=2.5 --background-warmup=30 "$@"
