#!/bin/bash
# Assina o app com um certificado próprio (gratuito), para o firewall do OS X reconhecer as versões novas.
# A chave fica só nesta máquina, em ~/.minitube-sign, num chaveiro separado; nada é marcado como confiável no sistema.
# uso: tools/sign.sh create | tools/sign.sh App.app
D="$HOME/.minitube-sign"; K="$D/sign.keychain"
if [ "$1" = create ]; then
  [ -e "$D" ] && { echo "ja existe: $D"; exit 1; }
  set -e; umask 077; mkdir "$D"; T=$(mktemp -d "$D/tmp.XXXXXX"); trap 'rm -rf "$T"' EXIT
  openssl rand -hex 24 > "$D/password"
  printf '[req]\ndistinguished_name=dn\nx509_extensions=ext\nprompt=no\n[dn]\nCN=MiniTube Local Signing\n[ext]\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n' > "$T/c.cnf"
  openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 7300 -config "$T/c.cnf" -keyout "$T/k.pem" -out "$T/c.pem" 2>/dev/null
  openssl pkcs12 -export -inkey "$T/k.pem" -in "$T/c.pem" -out "$T/i.p12" -passout "file:$D/password"
  openssl x509 -in "$T/c.pem" -noout -fingerprint -sha1 | sed 's/.*=//;s/://g' > "$D/identity"
  P=$(cat "$D/password")
  security create-keychain -p "$P" "$K"
  security import "$T/i.p12" -k "$K" -P "$P" -T /usr/bin/codesign
  exit
fi
[ -e "$K" ] || { echo "sem certificado local: app nao assinado"; exit 0; }
security unlock-keychain -p "$(cat "$D/password")" "$K" && codesign --force --keychain "$K" -s "$(cat "$D/identity")" "$1"
R=$?; security lock-keychain "$K"; exit $R
