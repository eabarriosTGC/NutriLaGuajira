#!/usr/bin/env bash
# Verifica en el emulador local de Firestore que reintentar la MISMA ruta de
# documento no crea duplicados.
#
# Alcance: este script hace **escrituras sintéticas por REST**, no usa el
# adaptador Dart de la app. Sirve como evidencia del comportamiento del destino
# (IDs estables + set/merge). La prueba con el adaptador real, reglas y Auth
# Emulator está en:
#   integration_test/firebase_emulador_test.dart
#   (caso "G real: confirmación perdida tras escribir; el reintento no duplica")
#
# Requisitos:
#   - firebase CLI y Java en PATH (el emulador se descarga la primera vez).
#   - curl.
#
# Uso:
#   tool/verificar_idempotencia_emulador.sh [puerto]
#
# Solo usa el proyecto demo `demo-nutrilaguajira` y reglas permisivas temporales
# dentro de un directorio temporal. No toca Firebase de producción.
set -euo pipefail

PUERTO="${1:-8091}"
PROYECTO="demo-nutrilaguajira"
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPORAL="$(mktemp -d)"
trap 'rm -rf "$TEMPORAL"' EXIT

cat > "$TEMPORAL/firestore.rules" <<'RULES'
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /{document=**} { allow read, write: if true; }
  }
}
RULES

cat > "$TEMPORAL/firebase.json" <<JSON
{
  "firestore": { "rules": "firestore.rules" },
  "emulators": {
    "firestore": { "host": "127.0.0.1", "port": $PUERTO },
    "ui": { "enabled": false },
    "singleProjectMode": true
  }
}
JSON

cat > "$TEMPORAL/verificar.sh" <<'SCRIPT'
set -euo pipefail
PROYECTO="demo-nutrilaguajira"
BASE="http://127.0.0.1:${EMULATOR_PORT}/v1/projects/${PROYECTO}/databases/(default)/documents"
EVAL="$BASE/promotores/uid-ana/evaluaciones/eval-emul"
ALERTA="$BASE/alertas_criticas/uid-ana_eval-emul"
BODY='{"fields":{"uuid":{"stringValue":"eval-emul"},"clasificacion":{"stringValue":"ROJO"},"promotorUid":{"stringValue":"uid-ana"}}}'

# El servidor recibe dos veces la misma escritura (reintento tras perder la
# confirmación). La ruta y el id son estables, por eso debe quedar un documento.
for _ in 1 2; do
  curl -sS -X PATCH -H 'Content-Type: application/json' -d "$BODY" "$EVAL" >/dev/null
  curl -sS -X PATCH -H 'Content-Type: application/json' -d "$BODY" "$ALERTA" >/dev/null
done

EVALS=$(curl -sS "$BASE/promotores/uid-ana/evaluaciones")
ALERTAS=$(curl -sS "$BASE/alertas_criticas")
TOTAL_EVAL=$(printf '%s' "$EVALS" | grep -o '"name"' | wc -l)
TOTAL_ALERTA=$(printf '%s' "$ALERTAS" | grep -o '"name"' | wc -l)

echo "evaluaciones_en_destino=$TOTAL_EVAL"
echo "alertas_en_destino=$TOTAL_ALERTA"
test "$TOTAL_EVAL" -eq 1
test "$TOTAL_ALERTA" -eq 1
printf '%s' "$EVALS" | grep -q 'eval-emul'
printf '%s' "$ALERTAS" | grep -q 'uid-ana_eval-emul'
echo "idempotencia_emulador=OK"
SCRIPT
chmod +x "$TEMPORAL/verificar.sh"

cd "$RAIZ"
EMULATOR_PORT="$PUERTO" firebase emulators:exec \
  --config "$TEMPORAL/firebase.json" \
  --only firestore \
  --project "$PROYECTO" \
  "$TEMPORAL/verificar.sh"
