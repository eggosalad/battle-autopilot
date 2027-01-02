#!/bin/sh
# usage: GAME=<game> GAME_DIR=<gen1recomp source> sh tests/run.sh   (needs luajit)
here=$(cd "$(dirname "$0")" && pwd)
export MOD_DIR="${MOD_DIR:-$here/..}" TEST_DIR="$here"
cd "$GAME_DIR" || exit 1
case "${GAME:-firered}" in
  red|blue|yellow) list="sim1 play1 catch1" ;;
  gold|silver|crystal) list="sim2 play2 catch2" ;;
  heartgold|soulsilver) list="sim4 play4 catch4 more4" ;;
  black|white) list="sim5 play5 catch5 more5" ;;
  *) list="throw prepare play train duo" ;;
esac
for t in $list catcher heal loop weak type living hunt; do luajit "$here/${t}_test.lua" || exit 1; done
