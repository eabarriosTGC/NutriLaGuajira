#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
config_dir=$(mktemp -d)
trap 'rm -rf "$config_dir"' EXIT
cp ../entrega_avance1_nutrilaguajira/nutrilaguajira/firestore.rules "$config_dir/"
cat > "$config_dir/firebase.json" <<'JSON'
{
  "firestore": {"rules": "firestore.rules"},
  "emulators": {
    "auth": {"host":"127.0.0.1","port":9099},
    "firestore": {"host":"127.0.0.1","port":8081},
    "ui": {"enabled":false}
  }
}
JSON
test_file="$PWD/emulator.test.mjs"
export test_file
cd "$config_dir"
firebase emulators:exec --project demo-nutrilaguajira --only auth,firestore \
  'node --test "$test_file"'
