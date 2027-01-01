#!/bin/bash
# Roda no iMac: abre o app, toca com som, exercita os controles e mostra as métricas.
# uso: tests/selftest.sh URL [segundos]
cd "$(dirname "$0")/.." || exit 1
vt() { ps -Ao time,comm | awk '/VTDecoder/{split($1,t,":");x+=t[1]*60+t[2]}END{print x+0}'; }
echo "carga $(sysctl -n vm.loadavg) | decodificador $(vt)s"
MINITUBE_SELFTEST=${2:-15} build/MiniTube.app/Contents/MacOS/MiniTube "$1" 2>build/selftest.err | while IFS= read -r l; do
  echo "$l"; case "$l" in inicio*|tocou*) echo "          decodificador $(vt)s";; esac
done
tail -5 build/selftest.err
