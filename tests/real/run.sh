# usage: run.sh <mod dir> <driver.lua> ; needs the private import in /tmp/gamehome
H=${GH:-/tmp/gamehome}; export HOME=$H XDG_DATA_HOME=$H/share SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null
m=$XDG_DATA_HOME/love/pokemon-love2d/mods/battle_autopilot; mkdir -p $m; cp $1/*.lua $1/manifest.json $m/
cd /tmp/src/g1r; POKEPORT_VERSION=${GAME:-firered} POKEPORT_DRIVER=$2 xvfb-run -a love . 2>&1
