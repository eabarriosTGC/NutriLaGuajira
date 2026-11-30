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
# Usa el proyecto del APK (`android/app/google-services.json`) y las reglas
# reales del repo, con `adb reverse` para que el dispositivo vea los emuladores
# en 127.0.0.1. No despliega ni escribe en Firebase de producción: solo habla
# con los emuladores locales.
#
# El proyecto **debe** ser el del APK. En Android la app por defecto la crea
# `google-services.json` y `Firebase.initializeApp(options: …)` la reutiliza
# ignorando sus opciones; si el emulador usara otro proyecto (por ejemplo
# `demo-…`), serviría dos namespaces distintos: el directorio sembrado por
# bypass de owner quedaría en uno y las reglas del otro verían
# `receptores/{uid}` inexistente, rechazando toda remisión.
set -euo pipefail

DISPOSITIVO="${1:-emulator-5554}"
PUERTO_AUTH=9099
PUERTO_FIRESTORE=8081
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPORAL="$(mktemp -d)"
trap 'rm -rf "$TEMPORAL"' EXIT

PROYECTO="${FIREBASE_PROJECT:-}"
if [[ -z "$PROYECTO" ]]; then
  PROYECTO="$(sed -n 's/.*"project_id": *"\([^"]*\)".*/\1/p' \
    "$RAIZ/android/app/google-services.json" | head -n 1)"
fi
if [[ -z "$PROYECTO" ]]; then
  echo "No se pudo leer project_id de android/app/google-services.json." >&2
  exit 1
fi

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
echo "Proyecto del emulador: $PROYECTO (el de android/app/google-services.json)"
firebase emulators:exec \
  --config "$TEMPORAL/firebase.json" \
  --only auth,firestore \
  --project "$PROYECTO" \
  "flutter test integration_test/firebase_emulador_test.dart -d $DISPOSITIVO --dart-define=EMULATOR_HOST=127.0.0.1"
