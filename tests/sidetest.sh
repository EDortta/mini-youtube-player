#!/bin/bash
# Roda no iMac, sem som: coluna de miniaturas, tela cheia e mostrar/ocultar, pesquisa e auto-play; salva capturas em build/.
# uso: tests/sidetest.sh "URL com list= ou pesquisa" prefixo
cd "$(dirname "$0")/.." || exit 1
MINITUBE_SELFTEST=1 MINITUBE_SIDETEST=1 build/MiniTube.app/Contents/MacOS/MiniTube "$1" 2>build/side.err | while IFS= read -r l; do
  echo "$l"; w=$(echo "$l" | sed -n 's/^[a-z]* *janela=\([0-9]*\).*/\1/p')
  case "$l" in janela*|cheiab*|item*) screencapture -x -o -l"$w" "build/$2-${l%% *}.png";;
    barras*meio:*|barras*embaixo:*|barras*janelab:*) n=${l%%:*}; w=${l#*janela=}; screencapture -x -o -l"${w%% *}" "build/$2-${n##* }.png";; esac
done
tail -5 build/side.err
