#!/bin/bash
# Roda um comando com o Google simulado, chaveiro temporário e cliente OAuth fictício.
T=$(mktemp -d /tmp/minitube.XXXXXX) || exit 1
P=$(( 20000 + RANDOM % 20000 ))
PY=$(command -v python3 || command -v python)
"$PY" "$(dirname "$0")/mock_google.py" $P & M=$!
BEFORE=$(security list-keychains)
security create-keychain -p teste "$T/t.keychain"
trap 'kill $M 2>/dev/null; security delete-keychain "$T/t.keychain" 2>/dev/null; rm -rf "$T"; [ "$BEFORE" = "$(security list-keychains)" ] || echo "ATENCAO: lista de chaveiros mudou"' EXIT
K="$T/t.keychain"; [ -e "$K" ] || K="$K-db"
[ -n "$PRESET_CLIENT" ] && echo '{"installed":{"client_id":"cid","client_secret":"s&c=1"}}' > "$T/client.json"
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "http://localhost:$P/state" && break; sleep 0.3; done
MINITUBE_GOOGLE_BASE="http://localhost:$P/" MINITUBE_KEYCHAIN="$K" MINITUBE_CLIENT="$T/client.json" "$@"
