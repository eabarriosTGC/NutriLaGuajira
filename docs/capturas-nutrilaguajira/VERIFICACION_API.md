# Verificación API REST — emuladores Firebase

Fecha: 30/11/2026.  
Proyecto: **`demo-nutrilaguajira`**.  
Auth Emulator: `127.0.0.1:9099`. Firestore Emulator: `127.0.0.1:8081`. API: `127.0.0.1:8787`.  
Reglas: `firestore.rules` de la rama `feat/api-rest-remisiones`.  
Solo **Luis** quedó habilitado en `IPS_RECEPTORES_JSON`. No se usaron servicios de producción.

Los ID tokens se manejaron solo en variables de PowerShell. **No se imprimieron ni se guardaron en este documento.**

## 1. Emuladores y cuentas

Se levantaron Auth y Firestore con `--project demo-nutrilaguajira` y las reglas de la rama. El log de Firebase mostró “All emulators ready!”.

Se ejecutó desde la raíz:

```text
node api-remisiones/crear-cuentas-demo.mjs
```

Resultado sin tokens:

```text
Ana: 0Fs9qHeAPN3HVnSNTa8k0oJymeSo
Luis: rGuGoqoohNcooP1pnkPDyWl7PYZq
IPS_RECEPTORES_JSON={"rGuGoqoohNcooP1pnkPDyWl7PYZq":"IPS Demo"}
```

La API se inició con `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099`, `FIRESTORE_EMULATOR_HOST=127.0.0.1:8081`, `FIREBASE_PROJECT_ID=demo-nutrilaguajira`, `FIREBASE_WEB_API_KEY=demo` y el mapa anterior.

## 2. Comprobaciones iniciales

| Prueba | Resultado |
|---|---|
| `GET /v1/remisiones` sin `Authorization` | **HTTP 401** |
| `GET /v1/remisiones?estado=pendiente` con token de **Ana** | **HTTP 403** (`Cuenta sin habilitación institucional`) |
| `GET /v1/remisiones?estado=pendiente` con token de **Luis** | **HTTP 200** `{"remisiones":[],"siguiente":null}` |

## 3. Diagnóstico de la app interactiva

Antes de crear datos se verificó por logcat que la app apuntaba a los emuladores:

```text
[capturas] Firebase project=demo-nutrilaguajira auth=127.0.0.1:9099 firestore=127.0.0.1:8081
```

El primer intento del SDK nativo tomó el proyecto `nutrilaguajira` de `google-services.json`; el emulador lo rechazó con el aviso `Requested project ID nutrilaguajira, but the emulator is configured for demo-nutrilaguajira`. Se corrigió **solo localmente** el `project_id` de `android/app/google-services.json` a `demo-nutrilaguajira`, se reconstruyó y se confirmó que Firestore ya contenía documentos bajo `promotores/0Fs9…/ninos` y `promotores/0Fs9…/evaluaciones`. El archivo original se restauró después y no se commiteó.

## 4. Remisión de Ana

Con la app de Ana se creó “Caso Remision Ana Demo” (24 meses, 10.20 kg, 84.0 cm, MUAC 11.6 cm, AMARILLO, 30/11/2026 15:20) y se envió a **Luis Demo** desde el detalle de la evaluación.

Comprobaciones:

- Firestore Emulator tenía la ficha y la evaluación de Ana.
- La tarjeta de la app pasó a “Pendiente”, “Receptor: Luis Demo”, sin “Pendiente de enviar al servidor”.
- Captura: `08_ana_remision_pendiente.png`.

## 5. Bandeja REST de Luis

Con el ID token de Luis:

```text
GET /v1/remisiones?estado=pendiente
HTTP 200
{
  "remisiones": [
    {
      "id": "remision-661800862d2d3-4629ded1bf636f10",
      "estado": "PENDIENTE",
      "comunidad": "Comunidad de prueba",
      "clasificacion": "AMARILLO",
      "fechaEvaluacion": "2026-11-30T15:20:46.380452"
    }
  ],
  "siguiente": null
}
```

La app de Luis mostró el mismo caso en “Recibidas”, con chip “Pendiente” y botón “Recibida”. Captura: `09_luis_bandeja.png`.

## 6. Acuse por API y reintento idempotente

```text
PUT /v1/remisiones/remision-661800862d2d3-4629ded1bf636f10/acuse
HTTP 200
{
  "id": "remision-661800862d2d3-4629ded1bf636f10",
  "estado": "RECIBIDA",
  "confirmadaPor": "rGuGoqoohNcooP1pnkPDyWl7PYZq",
  "confirmadaEn": "2026-11-30T15:27:40.012Z"
}

PUT /v1/remisiones/remision-661800862d2d3-4629ded1bf636f10/acuse   (segunda vez)
HTTP 200
{
  "id": "remision-661800862d2d3-4629ded1bf636f10",
  "estado": "RECIBIDA",
  "confirmadaPor": "rGuGoqoohNcooP1pnkPDyWl7PYZq",
  "confirmadaEn": "2026-11-30T15:27:40.012Z"
}

Misma confirmadaEn: True
```

El segundo `PUT` no cambió la fecha: se conservó `2026-11-30T15:27:40.012Z`.

## 7. Estado posterior

| Prueba | Resultado |
|---|---|
| `GET /v1/remisiones?estado=pendiente` con Luis después del acuse | **HTTP 200** `{"remisiones":[],"siguiente":null}` |
| `GET /v1/remisiones?estado=pendiente` con Ana después del acuse | **HTTP 403** |
| App de Ana, “Actualizar estado” | **“Recibida por Luis Demo · 30/11/2026 15:27”** |

Captura: `10_ana_acuse_recibida.png`.

## 8. Conclusión

- La app Flutter interactiva quedó conectada a Auth/Firestore Emulator, no a producción.
- Ana creó y remitió una evaluación ficticia.
- Luis la vio por REST y la confirmó por API.
- El acuse es idempotente: repetir el `PUT` conserva la primera fecha.
- Ana vio “Recibida” en la ficha.
- Ana recibió **403** al intentar consultar la bandeja REST, porque solo Luis está habilitado en `IPS_RECEPTORES_JSON`.
- Todo el tramo usó emuladores y datos ficticios. No se desplegó nada.
