#!/usr/bin/env bash
# One real-match capture on this machine, on gs-game's visual QA shot tool; normally started by tools/real_match.sh.
exec bash "$(dirname "$0")/../addons/gs_game/tools/gs_game_visual_qa_shot.sh" --script tools/real_match.gd --out screenshots/real_match --fps 5 \
  --keep '^REALMATCH |real_match:' -- "$@"
