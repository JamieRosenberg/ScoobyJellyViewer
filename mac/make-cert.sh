#!/bin/sh
# One-time: puts a self-signed "ScoobyJellyViewer Local" code-signing identity in the login keychain. build.sh signs with it,
# so macOS keeps the app's Accessibility permission across rebuilds (it trusts bundle ID + certificate, not a per-build hash).
set -e
t=$(mktemp -d); cd "$t"
printf '[req]\ndistinguished_name=dn\nprompt=no\nx509_extensions=ext\n[dn]\nCN=ScoobyJellyViewer Local\n[ext]\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n' > c.cnf
openssl req -x509 -newkey rsa:2048 -nodes -keyout k.pem -out c.pem -days 3650 -config c.cnf 2>/dev/null
openssl pkcs12 -export -legacy -inkey k.pem -in c.pem -out id.p12 -passout pass:sjv -name "ScoobyJellyViewer Local"
security import id.p12 -k ~/Library/Keychains/login.keychain-db -P sjv -T /usr/bin/codesign
rm -rf "$t"
