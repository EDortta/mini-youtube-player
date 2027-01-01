#!/bin/bash
# Roda no iMac (após make testapp): login simulado na interface. uso: tests/accounttest.sh idioma
cd "$(dirname "$0")/.." || exit 1
[ -x build/Test.app/Contents/MacOS/MiniTube ] || { echo "rode make testapp"; exit 1; }
PRESET_CLIENT=1 MINITUBE_ACCOUNTTEST=1 tests/run.sh perl -e 'alarm 25; exec @ARGV' build/Test.app/Contents/MacOS/MiniTube -AppleLanguages "($1)" 2>build/acc.err | while IFS= read -r l; do
  echo "$l"; w=$(echo "$l" | sed -n 's/.*janela=\([0-9]*\).*/\1/p')
  case "$l" in folha*|curtidos*) screencapture -x -o -l"$w" "build/acc-$1-${l%% *}.png";; esac
done
grep -v Terminated build/acc.err | tail -5
defaults delete local.minitube.test 2>/dev/null
