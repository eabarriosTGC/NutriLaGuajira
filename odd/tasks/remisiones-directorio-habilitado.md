# Remisiones con destinatarios institucionales habilitados

App: `entrega_avance1_nutrilaguajira/nutrilaguajira`. Base: `main` → rama `feat/ui-offline-8-modulos`, HEAD **`16dd8c1`**, árbol limpio, esquema SQLite **v10** ya con remisiones.
Es un **incremento**: la remisión, la bandeja y el acuse ya existen (commits `7738361`, `eaf74bf`, `16dd8c1`). Lo que cambia es quién habilita a quién, qué valida el servidor y qué pasa al cortar la red.

## Specs

S1 — Directorio del piloto.
S1.1 "Sustituye la auto-habilitación por un directorio administrado desde un entorno de confianza."
S1.2 "Para esta entrega bastan receptores ficticios provisionados mediante fixtures del emulador."
S1.3 "Reutiliza receptores/{uid} si resulta adecuado."
S1.4 "Muestra en el selector el nombre, la institución y los datos mínimos para distinguir destinatarios."
S1.5 "Las cuentas ordinarias no pueden concederse habilitación ni cambiar su institución."

S2 — Validación en Firestore.
S2.1 "Al aceptar una remisión nueva, comprueba en servidor que el destinatario está habilitado."
S2.2 "Revisa también el contrato de creación: campos permitidos, vínculo con la evaluación del emisor y el niño correspondiente, estado inicial y ausencia de un acuse anticipado."
S2.3 "Para el acuse, conserva la identidad del receptor y una fecha confirmada por servidor."
S2.4 "Si la evaluación todavía está solo en SQLite, coordina su subida antes de publicar la remisión."
S2.5 "Un corte entre ambas operaciones debe ser recuperable."

S3 — Comportamiento offline y reintentos.
S3.1 "Ana puede preparar una remisión offline para un receptor conocido."
S3.2 "Si el servidor nunca la aceptó y el receptor fue deshabilitado, conserva el borrador y muestra una acción para elegir otro receptor."
S3.3 "Evita el reintento automático indefinido de un rechazo definitivo."
S3.4 "Distingue ese caso de una confirmación perdida: si el servidor ya aceptó la remisión, reconcilia primero por UUID."
S3.5 "Una respuesta perdida no debe originar un segundo envío a otra persona ni modificar al destinatario de una remisión ya entregada."

S4 — Alcance de una baja.
S4.1 "Distingue dejar de recibir remisiones nuevas de perder acceso a remisiones anteriores."
S4.2 "Documenta la política elegida para los datos ficticios del piloto, qué ocurre con un caso pendiente y qué información ya descargada sigue en SQLite."
S4.3 "Deja identificada la decisión que deberá tomar la IPS antes de usar casos reales."

S5 — Verificación.
S5.1 "Usa Auth + Firestore Emulator y el cliente normal de la app para comprobar: receptor autorizado, cuenta sin habilitar, baja entre captura y subida, evaluación pendiente de subir, confirmación perdida, reintento con el mismo UUID y acceso de una tercera cuenta."
S5.2 "Conserva el recorrido Ana → Luis → Ana."
S5.3 "Incluye una prueba de actualización desde la versión anterior para las remisiones que ya existen."

SC — Restricciones y entregables.
SC.1 "Entrega commits locales revisables, pruebas, análisis, formato y una tabla breve con el resultado que ve Ana en cada caso."
SC.2 "Usa datos ficticios y emuladores."
SC.3 "Deja el despliegue, FCM y el panel administrativo fuera de esta entrega."

## Tasks

| ID | Specs | Route | Superficie |
|----|-------|-------|-----------|
| W1 | S1.1–S1.5 | writer | esquema v11, modelo, servicio, rules de `receptores`, fixtures, selector |
| W2 | S2.1–S2.5 | writer | `firestore.rules` de `remisiones` + coordinación de subida + acuse con fecha de servidor |
| W3 | S3.1–S3.5 | writer | estado de rechazo definitivo, reconciliación por UUID, acción «elegir otro receptor» |
| W4 | S4.1–S4.3 | writer | política de baja, retención en SQLite, decisión de la IPS |
| W5 | S5.1–S5.3 | parent | emulador, integración, migración v10→v11, tabla de Ana |
| W6 | SC.1–SC.3 | parent | commits, análisis, formato, cierre |

## Estado de partida verificado (path:line)

- Auto-habilitación: `RemisionService.registrarReceptorActual` (`remision_service.dart:516`) escribe `receptores/{uid}` con `{nombre, activo:true, actualizadoEn}`; la UI lo llama **incondicionalmente** en cada «Actualizar bandeja» (`remisiones_screen.dart:70-73`). `firestore.rules:45-51` lo permite: `create, update: if autenticado() && request.auth.uid == uid && request.resource.data.activo == true`; `delete: if false`.
- `ReceptorHabilitado` solo tiene `uid, nombre, activo, actualizadoEn` (`remision.dart:295-342`): no hay institución.
- Rules de `remisiones` (`firestore.rules:56-102`): create exige `emisorUid == auth.uid`, `receptorUid` string y `!= auth.uid`, `estado == 'PENDIENTE'`; **no** verifica que el receptor exista ni esté activo. Acuse (`:88-98`) acepta `confirmadaEn` provisto por el cliente.
- No hay coordinación evaluación→remisión: `crearRemision` inserta local y envía (`remision_service.dart:207-289`) sin asegurar que la evaluación esté en el servidor.
- Cola: `sincronizada=0` en SQLite es la cola; reintentos solo manuales (`enviarPendientesEmisor`, `enviarConfirmacionesPendientes`). No distingue rechazo definitivo de fallo transitorio.
- Arnes de emulador existente: `integration_test/firebase_emulador_test.dart` (~889 líneas) con el caso «Remisión real Ana -> Luis -> Ana, tercera cuenta y reinicio» (`:642+`); se ejecuta con `tool/ejecutar_integracion_firebase.sh [dispositivo]` (`firebase emulators:exec --only auth,firestore --project demo-nutrilaguajira`).
- Tooling local: Java 21 en `/home/x/.jdks/jbr-21.0.11/bin/java` (no está en PATH), firebase CLI 15.37.0, AVD `moteros_test`, `/dev/kvm` presente, adb en `~/Android/Sdk/platform-tools/adb`.

## Resultado para Ana (SC.1)

Textos tomados del código, no inventados.

| Caso | Qué hace Ana | Qué ve Ana |
|---|---|---|
| Receptor habilitado | «Remitir a un receptor» → elige a Luis (IPS, con institución y municipio en el selector) | «Receptor: Luis…» y la remisión pendiente de acuse. En el servidor queda un documento `PENDIENTE` |
| Cuenta sin habilitar en el directorio | Remite a alguien que no tiene documento en `receptores/` | «Rechazadas por el servidor: 1. Elige otro receptor…», estado **Rechazada** con motivo y dos acciones: «Elegir otro receptor» y «Reintentar al mismo». No se crea nada en el servidor |
| Baja entre la captura y la subida | Prepara la remisión offline y deshabilitan a Luis antes de que haya red | «El borrador sigue guardado en este teléfono. Elige otra…». El borrador **se conserva**; no hay reintento automático |
| Evaluación todavía solo en SQLite | Remite una evaluación que aún no está en el servidor | Primero se sube la evaluación y después se publica la remisión. Sin red: «Remisión guardada en este teléfono. Se enviará al recuperar…» y nada se publica a medias |
| Confirmación perdida | Envía y la respuesta se pierde | Al reintentar se reconcilia por UUID: ve la remisión como entregada. **No** hay segundo envío |
| Reintento con el mismo UUID | «Reintentar envío» o «Actualizar estado» | Sigue habiendo **una sola** remisión en el servidor, con el mismo destinatario |
| Tercera cuenta | Otra cuenta intenta leer o confirmar | «No tienes remisiones asignadas.» No puede leer, no puede confirmar, no puede habilitarse |
| Baja del receptor | Luis es dado de baja después de haber recibido casos | Luis no recibe nuevas, pero su bandeja anterior sigue visible y puede acusarla. Ana ve «Enviada por…» y luego la confirmación de Luis con la fecha que selló el servidor |

## Log

L3: W1-W5 cerrados y verificados. `flutter analyze` = 0 issues; `flutter test` = **292/292**; integración real con Auth+Firestore Emulator = **5/5** casos, exit 0, incluido el recorrido Ana → Luis → Ana (S5.2) y el caso nuevo de contrato/baja (S5.1).

Hallazgo de mayor valor en W5, y no era una regla: el runner usaba el proyecto `demo-nutrilaguajira` mientras el APK apunta a `nutrilaguajira` por `android/app/google-services.json`; en Android ese archivo fija la app por defecto y `Firebase.initializeApp(options:)` la reutiliza, así que las reglas veían **otro namespace** y todo `create` de remisión caía en `permission-denied`. El caso Ana → Luis → Ana ya estaba roto por esto. `firestore.rules` **no necesitó ningún cambio**: el contrato diseñado en W2 pasó tal cual contra reglas reales.

Segundo defecto real: el sembrado por REST usaba `HttpClientRequest.write()` (latin1) y reventaba con el guion largo de los perfiles ficticios. Corregido a UTF-8.

Decisión de alcance registrada: el rechazo definitivo es **estado local** (`RECHAZADA` en SQLite), no un estado de Firestore. Si el servidor nunca aceptó, no se escribe documento, y por eso las reglas conservan solo `PENDIENTE`/`RECIBIDA`.

Fuera de alcance por instrucción explícita (SC.3): despliegue, FCM y panel administrativo. La baja se ejerce hoy sembrando/actualizando `receptores/{uid}.activo` desde el entorno de confianza.

L1: "Trabaja sobre feat/ui-offline-8-modulos en NutriLaGuajira. Comprueba el HEAD real y conserva los cambios posteriores a 16dd8c1. Implementa una entrega acotada: remisiones con destinatarios institucionales habilitados y tratamiento correcto de los cambios de habilitación durante el trabajo offline. [1. Directorio del piloto; 2. Validación en Firestore; 3. Comportamiento offline y reintentos; 4. Alcance de una baja; 5. Verificación — detallados en S1-S5 y SC]"

L2: HEAD real comprobado: `git rev-parse --short HEAD` = `16dd8c1`, `git log 16dd8c1..HEAD` vacío, `git status --short` vacío. No hay cambios posteriores que conservar: la entrega se construye **encima** de `16dd8c1` sin reescribir historia. `feat/ui-offline-8-modulos` y `origin/feat/ui-offline-8-modulos` coinciden en `16dd8c1`.
