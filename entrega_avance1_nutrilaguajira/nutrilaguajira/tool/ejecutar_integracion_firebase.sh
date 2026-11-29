#!/usr/bin/env bash
# Ejecuta la prueba de integración con Firebase Auth y Firestore Emulator.
#
# Requisitos:
#   - Un emulador/dispositivo Android conectado (`adb devices`).
#   - firebase CLI, Java y Flutter en PATH.
#   - SDK de Android (adb). El script también busca adb en ~/Android/Sdk.
#
# Uso:
#   tool/ejecutar_integracion_firebase.sh [dispositivo]
#
# Ejemplo:
#   tool/ejecutar_integracion_firebase.sh emulator-5554
#
# Usa el proyecto demo `demo-nutrilaguajira`, las reglas reales del repo y
# `adb reverse` para que el dispositivo vea los emuladores en 127.0.0.1.
# No despliega ni escribe en Firebase de producción.
set -euo pipefail

DISPOSITIVO="${1:-emulator-5554}"
PROYECTO="demo-nutrilaguajira"
PUERTO_AUTH=9099
PUERTO_FIRESTORE=8081
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPORAL="$(mktemp -d)"
trap 'rm -rf "$TEMPORAL"' EXIT

if ! command -v adb >/dev/null 2>&1; then
  export PATH="$HOME/Android/Sdk/platform-tools:$PATH"
fi
if ! command -v adb >/dev/null 2>&1; then
  echo "No se encontró adb. Agrega platform-tools al PATH." >&2
  exit 1
fi

adb -s "$DISPOSITIVO" get-state >/dev/null
adb -s "$DISPOSITIVO" reverse "tcp:$PUERTO_AUTH" "tcp:$PUERTO_AUTH" >/dev/null
adb -s "$DISPOSITIVO" reverse "tcp:$PUERTO_FIRESTORE" "tcp:$PUERTO_FIRESTORE" >/dev/null

cp "$RAIZ/firestore.rules" "$TEMPORAL/firestore.rules"
cat > "$TEMPORAL/firebase.json" <<JSON
{
  "firestore": { "rules": "firestore.rules" },
  "emulators": {
    "auth": { "host": "127.0.0.1", "port": $PUERTO_AUTH },
    "firestore": { "host": "127.0.0.1", "port": $PUERTO_FIRESTORE },
    "ui": { "enabled": false },
    "singleProjectMode": true
  }
}
JSON

cd "$RAIZ"
firebase emulators:exec \
  --config "$TEMPORAL/firebase.json" \
  --only auth,firestore \
  --project "$PROYECTO" \
  "flutter test integration_test/firebase_emulador_test.dart -d $DISPOSITIVO --dart-define=EMULATOR_HOST=127.0.0.1"
