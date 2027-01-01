#!/bin/bash
# Roda neste Mac: app de teste no iMac (make testapp) + página num Chrome local, por túnel SSH.
# uso: tests/remotetest.sh usuario@imac pasta-para-capturas
H=$1; O=$2; D=$(dirname "$0"); mkdir -p "$O"; : > "$O/remote.log"
ssh -o BatchMode=yes -L 18765:127.0.0.1:8765 "$H" 'cd ~/minitube || exit 1
[ -x build/Test.app/Contents/MacOS/MiniTube ] || { echo "rode make testapp"; exit 1; }
MINITUBE_REMOTETEST=75 perl -e "alarm 85; exec @ARGV" build/Test.app/Contents/MacOS/MiniTube -AppleLanguages "(pt-BR)" > build/rt.log 2>build/rt.err &
for i in $(seq 20); do sleep 0.5; grep -q folha build/rt.log && break; done; cat build/rt.log
screencapture -x -o -l$(sed -n "s/^folha janela=\([0-9]*\).*/\1/p" build/rt.log) build/qr.png
wait; defaults delete local.minitube.test 2>/dev/null' > "$O/remote.log" 2>&1 &
for i in $(seq 40); do sleep 0.5; grep -q '^link' "$O/remote.log" && break; done; sleep 2
node "$D/remote_page.mjs" "http://127.0.0.1:18765/#$(sed -n 's/^link .*#//p' "$O/remote.log")" "$O"; R=$?
scp -q "$H:minitube/build/qr.png" "$O/" 2>/dev/null; wait; rm -f "$O/remote.log"; exit $R
