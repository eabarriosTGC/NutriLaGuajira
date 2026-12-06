# Estado del proyecto — NutriLaGuajira

Documento de traspaso para retomar el trabajo sin reconstruir contexto.
Última actualización: **2026-12-06** (Mi jornada offline, remisiones con acuse y ajustes de la sesión; sesión pausada).

> **Hito 2026-12-06 — jornada offline, remisiones y recuperación.** Sobre la
> base de Firebase quedaron implementados, cada uno en su rama de trabajo y
> **sin integrar en `main`**: la recuperación explícita del historial propio
> desde Firestore a SQLite (esquema v9), la remisión de una evaluación entre
> cuentas con acuse «Recibida» y su cola offline (esquema v10), la API REST de
> remisiones en `api-remisiones/`, los 8 módulos de UI offline
> (`feat/ui-offline-8-modulos`, esquema v12) y **Mi jornada** (preparación del
> teléfono, resumen del día y cierre). En esta rama `flutter test` da **257
> pruebas en verde** y la versión del paquete es **`1.1.0+2`**, todavía sin
> release publicado. Detalle en las secciones 6.5 a 6.10.

> **Nota honesta.** El Sprint 3 entrega el módulo de **reportes (CSV/PDF),
> alertas SMS y zonas en riesgo**. La **validación en campo** con promotores se
> ejecuta en **2027-1**, conforme al plan de trabajo, y no en este sprint.
>
> **Sincronización integrada (2026-11-24).** Firebase Auth + Cloud Firestore:
> subida por lotes, alertas ROJAS y estado en el Home. **SQLite sigue siendo la
> fuente de verdad** y la app funciona sin red. Detalle en
> [`nutrilaguajira/README_FIREBASE.md`](entrega_avance1_nutrilaguajira/nutrilaguajira/README_FIREBASE.md).
>
> **Sprint 4 técnico cerrado (post-entrega).** Talla/Edad y Peso/Edad con
> **tablas OMS oficiales (LMS)**, `historial_screen` corregido y PDF con TTF local. El plan de
> trabajo está entregado; la fase de implementación en campo se ejecuta en
> **2027-1**. **APK de distribución publicado:** `v0.4.0-sprint4` (release
> firmado, split por ABI).

---

## 1. Dónde estamos

| Dato | Valor |
|---|---|
| Repo | https://github.com/eabarriosTGC/NutriLaGuajira (público, MIT) |
| Rama base | `main` (Firebase operativo, esquema local **v5**) |
| Ramas de trabajo | `feat/ui-offline-8-modulos` (esquema **v12**), `feat/api-rest-remisiones` y `feat/jornada-offline` (esquema **v10**): publicadas en `origin`, **no integradas en `main`** |
| HEAD | el último commit de la rama actual (ver `git log -1`); esta tabla no se actualiza en cada commit |
| Versión del paquete | `1.1.0+2` en `pubspec.yaml` (rama `feat/jornada-offline`), **sin tag ni release** |
| Tag / release | `v0.4.0-sprint4` (APK de distribución, release firmado; **sin Firebase, remisiones ni Mi jornada**) · `v0.3.0-sprint3` (debug) · `v0.1.0-avance1` (histórico) |
| Estado | **Sprint 1–4 técnicos completos** + **Firebase Auth + Firestore** (reglas desplegadas) + **tablas OMS oficiales** + **recuperación de historial** + **remisiones con acuse** + **API REST de remisiones** + **8 módulos de UI offline** + **Mi jornada**: `flutter test` **257/257** en `feat/jornada-offline` |
| Evidencias | `entrega_avance1_nutrilaguajira/EVIDENCIAS_SPRINT{2,3,4}.md` + `screenshots/` (histórico) · pruebas automatizadas por módulo en `test/` |

Alcance funcional: login local, registro de infantes/tutores, evaluación
antropométrica con **Z Peso/Talla**, **Z Talla/Edad** y **Z Peso/Edad**
(informativos, tablas OMS LMS), semáforo, **captura opcional de GPS**, historial,
**ficha del niño** (progreso, línea de tiempo, evolución y nueva medición),
**mapa de riesgo**, **reportes CSV/PDF**, **alertas SMS**, **zonas en riesgo**,
**remisiones con acuse**, **Mi jornada**, recuperación explícita del historial
propio y sincronización opcional con Firestore. Pendiente:
integración de las ramas en `main`, interoperabilidad por API,
validación en campo y capacitación (2027-1).

---

## 2. Cómo retomar

```bash
git clone https://github.com/eabarriosTGC/NutriLaGuajira.git
cd NutriLaGuajira/entrega_avance1_nutrilaguajira/nutrilaguajira

flutter pub get
flutter test        # debe dar 257/257 en feat/jornada-offline antes de tocar nada
flutter analyze     # debe estar limpio
dart format --output=none --set-exit-if-changed lib test tool

flutter run         # dispositivo/emulador Android
```

Entorno que **debe** estar así (probado el 2026-11-25):

| Pieza | Valor |
|---|---|
| Flutter / Dart | 3.47.9 (stable) / 3.13.7 |
| Java / keytool | `/opt/android-studio/jbr/bin` (no está en PATH por defecto) |
| `firebase` | 15.37.0 en `~/.local/bin/firebase` |
| `flutterfire` | 1.5.0 en `~/.local/bin/flutterfire` (symlink a `~/.pub-cache/bin`) |
| Keystore | `~/nutrilaguajira-keystore/nutrilaguajira.jks` (**fuera del repo**) |
| Secretos | keyring libsecret: `servicio=nutrilaguajira clave=keystore` y `clave=gpg-backup` |
| AVD | **no hay uno de este proyecto**; existe `moteros_test` (otro proyecto) |

Para publicar una versión nueva del APK (firma real + split por ABI):

```bash
export PATH="$PATH:/opt/android-studio/jbr/bin"
# 1. subir version en pubspec.yaml (version: X.Y.Z+N)
flutter build apk --release --split-per-abi
sha256sum build/app/outputs/flutter-apk/*release.apk
/home/x/Android/Sdk/build-tools/36.0.0/apksigner verify --print-certs \
  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
gh release create vX.Y.Z <los 3 apk> --title "..." --notes-file ...
```

> El certificado de firma es `B4:C9:B4:92…92:F5` y **no cambia** al rotar la
> contraseña del keystore. Los APK publicados se actualizan con la misma firma.

El APK **no** se commitea (está en `.gitignore`): va como asset del release.

---

## 3. Mapa del código (dónde tocar cada cosa)

```
lib/
  main.dart                 arranque, tema, locale es, pantalla de carga
  app_services.dart         localizador de dependencias + Sesion en memoria
  data/
    db_nutrilaguajira.dart  esquema v7, semilla, migraciones, carga de CSVs
    repositorio.dart        consultas (login, infantes, evaluaciones, reportes,
                            alertas, zonas en riesgo)
    models/                 Nino, Usuario, Evaluacion, ReferenciaWho,
                            ReferenciaEdad, EvaluacionReporte,
                            AlertaPendiente, ResumenZona
  services/
    nutricion_service.dart  MOTOR de cálculo P/T, T/E y P/E (LMS)
    validadores.dart        reglas de formulario (rangos, fecha, edad)
    edad.dart               meses cumplidos
    fechas.dart             formato dd/MM/yyyy (intl)
    referencias_csv.dart    parser del CSV P/T (Dart puro)
    referencias_loader.dart acceso al asset P/T
    referencias_edad_csv.dart    parser del CSV LMS por edad (Dart puro)
    referencias_edad_loader.dart acceso al asset LMS por edad
    localizacion_service.dart GPS opcional (geolocator) + Coordenada
    reporte_csv_service.dart  filtros + CSV (BOM UTF-8, RFC 4180)
    reporte_pdf_service.dart  PDF con TTF local (encabezado, resumen, pie)
    sincronizacion_strategy.dart  interfaz (ApiStrategy FHIR sigue sin implementar)
    firebase_auth_service.dart    Firebase Auth + respaldo offline (hash salado)
    firestore_strategy.dart       sincronización SQLite -> Firestore + alertas ROJAS
    firestore_almacen.dart        WriteBatch (400 docs), set(merge: true), timeout 30 s
    sync_manager.dart             conectividad + ValueNotifier<EstadoSync>
    conectividad_service.dart     envoltura de connectivity_plus
    uuid_local.dart               ids estables para documentos remotos
    sms_intent_strategy.dart  envío por intent `sms:?body=` (sin SEND_SMS)
    alerta_service.dart       encolado en ROJO, envío y reintento
  screens/                  login, home, seleccion, nino_form, evaluacion_form,
                            resultado, historial, detalle, acerca_de,
                            reportes, reporte_pdf_preview, alertas,
                            zonas_riesgo, zona_detalle
  theme/                    tema Material 3 + colores del semáforo
  widgets/componentes.dart  botones, chips, PanelVacio, FilaDato
test/                       110 pruebas (motor, validadores, widget, SQLite real,
                            migración, reportes, alertas, zonas, T/E-P/E)
tool/calcular_demo.dart     recalcula los casos semilla con el motor real
```

Assets de referencia: `assets/who_referencia_pt.csv` (P/T **OMS 2006**, LMS)
y `assets/who_referencia_edad.csv` (T/E y P/E **OMS 2006**, LMS), más
`assets/fonts/` (Roboto Regular/Bold, Apache 2.0, para el PDF).

Las tablas se generan con `python3 tool/generar_referencias_who.py` a partir de
los `.xlsx` oficiales guardados en `tool/fuentes_who/` (10 archivos, con su URL
de origen en el encabezado de cada CSV). El motor usa la fórmula oficial
`Z = ((X/M)^L - 1)/(L*S)` y elige la tabla de **longitud** (< 24 meses) o
**talla** (>= 24 meses), porque la OMS publica ambas y no son iguales a una
misma talla.

Dependencias principales: `sqflite, path, intl, geolocator, path_provider,
share_plus, open_filex, pdf, printing, url_launcher`.

---

## 4. Reglas del dominio que NO se deben romper

1. **Z se clasifica con el valor redondeado a 2 decimales** (lo mismo que se
   muestra). Si se clasifica con el valor crudo, `-2.0000000000000009` cae en la
   categoría siguiente aunque en pantalla se lea `-2.00`.
2. **Edema bilateral ⇒ ROJO**, sin importar el Z.
3. **MUAC solo aplica desde los 6 meses**; en menores se ignora y se informa.
4. Si Z y MUAC discrepan, **gana el criterio más grave**.
5. La tabla de referencia es **dato, no lógica**: vive en `who_referencia_pt`
   y el motor se construye leyéndola. Reemplazarla no toca el cálculo.
6. **La semilla se calcula con el motor**, nunca con colores escritos a mano.
7. Los textos de la interfaz van **en español con tildes**.
8. **ROJO = evaluación con `clasificacion == 'ROJO'`** (clave `'rojo'`). Es el
   único criterio que encola alertas.

---

## 5. Sprint 3 — COMPLETO

| Módulo | Qué hace | Evidencia |
|---|---|---|
| Reportes CSV | Filtros por fecha/comunidad/estado, 17 columnas, BOM UTF-8, RFC 4180, guardar en sandbox, compartir/abrir. | `11`, `12` |
| Reportes PDF | Encabezado con filtros, resumen por semáforo, casos ROJO con coordenadas, pie con nota T/E y P/E, vista previa (`printing`). | `13` |
| Alertas SMS | Tabla `alertas_pendientes` (v3), encolado automático en ROJO, intent `sms:?body=` (sin destinatario ni `SEND_SMS`), estados y reintento. | `14`, `14b` |
| Zonas en riesgo | Consolidado por ranchería ordenado por criticidad, detalle de casos ROJO y copia de coordenadas. | `15` |
| Menú | 6 accesos definitivos con iconos, sin chips de "próximo". | código |

**Commits del Sprint 3:** `7bebbd3` (CSV), `012811c` (pantalla reportes),
`09553c5` (PDF), `3476dfb` (tabla v3 + servicios de alertas), `5e919b1`
(pantalla de alertas) + commits de cierre (zonas, menú, docs).

**Calidad:** `flutter test` 139/139, `flutter analyze` 0 issues, `dart format`
limpio.

---

## 6. Sprint 4 técnico — COMPLETO / interoperabilidad BLOQUEADA

> **Sprint 4 técnico cerrado.** El plan de trabajo está entregado. La fase de
> implementación en campo se ejecuta en **2027-1**.

### 6.1 Entregado en el Sprint 4 técnico

| # | Feature | Estado |
|---|---|---|
| 1 | Talla/Edad y Peso/Edad con **tablas OMS oficiales (LMS)** + migración v4 | ✅ |
| 2 | `historial_screen` (`setState` con `Future`) | ✅ corregido + 2 tests |
| 3 | TTF local para el PDF (Roboto; `—`, `«»`, `¿¡`) | ✅ |

### 6.2 Pendientes técnicos post-Sprint 4

| # | Tarea | Notas |
|---|---|---|
| 1 | ~~Tablas OMS completas (P/T y por edad)~~ | ✅ **integrado** (Gate 1 técnico): P/T, T/E y P/E oficiales, LMS, esquema v7 |
| 2 | Editar / borrar evaluaciones | hoy solo inserción y lectura |
| 3 | ~~APK de distribución~~ ✅ **publicado `v0.4.0-sprint4`** | release firmado + `--split-per-abi` (3 APK) |

### 6.3 Interoperabilidad (fase institucional) — BLOQUEADA

No se puede resolver escribiendo código todavía. Depende de tres *gates*
documentados en
[`entrega_avance1_nutrilaguajira/ROADMAP_INTEROPERABILIDAD.md`](entrega_avance1_nutrilaguajira/ROADMAP_INTEROPERABILIDAD.md):

1. **Gate 1 — Terminología validada** (CIE-10/11, LOINC/UCUM, perfiles IHCE):
   desbloquea el esqueleto de `FhirMapperService` + tests.
2. **Gate 2 — Socio con endpoint sandbox:** desbloquea `ApiStrategy` real + outbox.
3. **Gate 3 — Consentimiento extendido aprobado:** desbloquea el envío real.

**Regla:** si un gate no se cumple, **no se escribe código** de esa fase. Hoy no
existen `FhirMapperService`, `ApiStrategy` ni tests FHIR. La sincronización API y
el enrutamiento SMS a centros de salud pertenecen a esta fase institucional.

### 6.4 Validación en campo y capacitación (2027-1)

Materiales de trabajo en
[`entrega_avance1_nutrilaguajira/fase_campo/`](entrega_avance1_nutrilaguajira/fase_campo/README.md)
(**borradores v0.1**, pendientes de aprobación):

| Documento | Contenido |
|---|---|
| `PROTOCOLO_VALIDACION.md` | piloto en 3 rancherías, 8 criterios de éxito, ética y análisis |
| `GUIA_USUARIO.md` | guía del promotor en español (2 páginas) |
| `GUIA_USUARIO_WAYUUNAIKI.md` | plantilla bilingüe; **traducción pendiente de hablantes nativos** |
| `CAPACITACION.md` | taller de 4 h, ejercicios y certificación práctica |
| `CONSENTIMIENTO_INFORMADO.md` | Ley 1581/8430, datos de menores y transferencia a terceros |
| `INSTRUMENTOS/` | F1–F6 y plantillas CSV |

| # | Tarea | Notas |
|---|---|---|
| 1 | Validación en 3 rancherías piloto (Manaure/Uribia) | con promotores y Uniguajira |
| 2 | Capacitación de gestores y estudiantes | talleres + guía en español/wayuunaiki |
| 3 | Articulación con PMA, Baylor y Secretaría | canales de notificación y brigadas |

### 6.5 Sincronización con Firebase (2026-11-24)

| Pieza | Estado |
|---|---|
| Firebase Auth (correo) + respaldo offline con hash salado | ✅ |
| Firestore: `promotores/{uid}/ninos`, `.../evaluaciones`, `alertas_criticas` | ✅ |
| Esquema SQLite **v10** (`uuid`, `autor_uid`, `origen`, `sincronizado`, `updated_at`, remisiones, tablas OMS) + migración | ✅ |
| Subida por lotes (400), `set(merge: true)`, timeout 30 s | ✅ |
| Tarjeta de estado en Home + disparadores (login, guardar, conectividad, resume, manual) | ✅ |
| Reglas y configuración (`firestore.rules`, `firebase.json`, `google-services.json`) | ✅ |
| Semilla DEMO marcada `sincronizado = 1` y `autor_uid = local:promotor` (no se sube) | ✅ |

**Limitaciones:** la recuperación es explícita (no automática) y no trae
alertas, asignaciones ni datos de otras cuentas; la cuenta demo no sincroniza;
**interoperabilidad FHIR/API sigue bloqueada** (Gates 1–3). La sincronización con
Firestore **no es interoperabilidad**: es un canal propio.

### 6.6 Autoría en teléfono compartido y última subida confirmada (rama UI offline)

La rama `feat/ui-offline-8-modulos` corrige un defecto de aislamiento: la cola
de pendientes no filtraba por cuenta, así que al entrar otro promotor en el
mismo teléfono podía subir a **su** ruta los registros del anterior.

| Aspecto | Decisión |
|---|---|
| Identidad de captura | `Sesion.uid` en el momento de guardar: UID de Firebase o `local:<usuario>` para la cuenta demo. Se persiste en `ninos.autor_uid`, `evaluaciones.autor_uid` y `alertas_pendientes.autor_uid`. |
| Coherencia niño–evaluación–alerta | La evaluación hereda el autor del infante al insertarse; la alerta hereda el de la evaluación. Nunca se toma la cuenta que esté activa en ese instante. |
| Selección para envío | Estricta por autor (`sincronizado = 0 AND autor_uid = ?`). Una evaluación solo se envía si su infante tiene el mismo autor. |
| Contador de pendientes | Solo la cuenta activa. Los pendientes sin autor se informan aparte en la tarjeta y **no se envían**. |
| Cambio de sesión durante una subida | El UID se captura al inicio: las rutas remotas y el marcado usan ese UID. Una confirmación tardía solo marca registros y estado de esa cuenta; no actualiza la tarjeta de la cuenta nueva. |
| Datos anteriores a v8 | `autor_uid = NULL`. No existe evidencia inequívoca de autoría, así que **se conservan** (fichas, evaluaciones, relaciones, UUID, mediciones y flag `sincronizado`) y quedan **excluidos de la subida automática**. No se adjudican al primer usuario que entre. |
| Visibilidad de la interfaz | Estricta por cuenta activa. Los registros heredados **no** aparecen en listas, detalle por ID, historial, mapas, zonas, alertas, CSV ni PDF. La tarjeta solo muestra el conteo agregado de **fichas heredadas pendientes de revisión**. |
| Capturas sobre fichas heredadas | Bloqueadas en el repositorio, incluso por ID: una evaluación o alerta nueva exige que la ficha/evaluación tenga autor verificable y que coincida con la cuenta activa. |
| Alertas críticas | Las reglas permiten leerlas solo a su autor (`promotorUid == request.auth.uid`). El acceso futuro de IPS/brigada queda como tarea aparte. |
| Última subida confirmada | Tabla `estado_sincronizacion` (`autor_uid` PK). La escribe `FirestoreStrategy` solo cuando Firestore confirma escrituras reales. Una ejecución vacía, omitida o fallida no la modifica. |
| Confirmación parcial | Se adopta semántica explícita: se marca y se fecha cada lote confirmado; si un lote posterior falla, la fecha corresponde a lo realmente confirmado y el resto queda pendiente. Una alerta ROJA debe confirmarse antes de marcar su evaluación. |
| Persistencia anterior | La clave global `nutrilaguajira.ultima_sincronizacion` no tenía propietario verificable: se descarta al arrancar y no se muestra para ninguna cuenta. |

**Pruebas de aceptación A–G:** `test/sincronizacion_autoria_test.dart` cubre
teléfono compartido, carrera de sesión con confirmación pausada, demo, migración
v7→v8, restauración de la fecha y fallos/reintentos idempotentes. El escenario G
también se verificó de dos formas: con el adaptador real y reglas en
`integration_test/firebase_emulador_test.dart` (caso “G real”) y con escrituras
sintéticas REST en `tool/verificar_idempotencia_emulador.sh`.

La integración real se ejecuta con Auth Emulator + Firestore Emulator y las
reglas del proyecto mediante `tool/ejecutar_integracion_firebase.sh`. Ahí se
comprueba el cambio Ana→Luis→Ana, las rutas remotas, los pendientes, las fechas
confirmadas y que Luis reciba `permission-denied` al leer la ficha o la alerta
de Ana.

**Verificación de esta rama:** `flutter test` → **251/251**, `flutter analyze`
→ sin observaciones, `dart format --set-exit-if-changed lib test tool
integration_test` → limpio, y **4/4** pruebas de integración reales en el
emulador Android con Firebase Emulator.

### 6.7 Recuperación del historial propio desde Firestore (esquema v9)

Ana puede iniciar sesión en una instalación nueva y recuperar explícitamente sus
fichas y evaluaciones ya sincronizadas. La acción **“Recuperar mi historial”**
vive en **Configuración** y solo aparece con una cuenta Firebase; la cuenta demo
sigue siendo local.

| Aspecto | Decisión |
|---|---|
| Esquema | v8 → v9 agrega `origen` a `ninos` y `evaluaciones` para conservar la procedencia del documento remoto. Las filas previas quedan en `NULL`. |
| Lectura | `FirestoreLectorHistorial` lee solo `promotores/{uid}/ninos` y `.../evaluaciones`, ordenado por id de documento, con páginas de 50 y `Source.server`. No usa Admin SDK. |
| Paginación | Primero se importan las fichas y después las evaluaciones, aunque lleguen en páginas distintas. Cada página se escribe en una transacción SQLite independiente. |
| Identidad | Se usa `uid` + UUID estable del documento. Se ignora `idLocal` del origen. Las claves foráneas se resuelven con `ninoUuid` y el id autoincremental de la instalación receptora. |
| Valores históricos | Se conservan fecha, edad, peso, talla, MUAC, edema, Z, clasificación, color, observación, coordenadas y `origen` tal como están en Firestore. No se recalcula el motor nutricional. |
| Estado de sincronización | Las filas recuperadas quedan con `sincronizado = 1`; no entran en la cola de subida. La recuperación no crea alertas, no envía SMS y no toca `estado_sincronizacion`. |
| Conflicto local | Si el UUID ya existe con `sincronizado = 0`, se conserva el registro local y se informa como conflicto. Si ya existe con otra autoría o `autor_uid = NULL`, se conserva y se marca para revisión. |
| Registros ausentes en remoto | No se borran. Las fichas heredadas y los registros locales que no aparecen en la respuesta permanecen intactos. |
| Documento incompleto | Una evaluación sin `ninoUuid` o con campos obligatorios inválidos no se inserta; se informa en “requieren revisión”. |
| Interrupción | Cada página confirmada queda consistente. Un fallo posterior devuelve resultado parcial y “Reintentar” completa lo que falte sin duplicar. |
| Servidor/caché | La ruta real usa `Source.server`. Una página marcada como caché se rechaza explícitamente, no se escribe en SQLite y no se presenta como confirmada; `desdeServidor = false` queda para resultados parciales o pruebas con lector inyectado. |
| Cambio de sesión | El servicio captura el UID al inicio y se detiene si cambia. La pantalla no muestra el resultado de Ana si la sesión ya es de Luis. |
| Segunda recuperación | Actualiza filas sincronizadas con novedades remotas, inserta las nuevas y omite duplicados por UUID. |

**Límites conocidos:** la recuperación no descarga alertas críticas, no resuelve
asignación entre brigadas, no incluye FCM ni bandeja IPS. La recuperación exige
lectura confirmada por servidor: una página de caché se rechaza y no reemplaza
datos locales. No hay una pantalla de revisión/asignación de fichas heredadas.
La integración simuló dos instalaciones con **dos bases SQLite independientes en
un solo emulador Android**; no se usaron dos dispositivos físicos.

### 6.8 Remisión mínima de una evaluación (esquema v10)

Ana remite una evaluación propia a Luis; Luis acusa «Recibida» y Ana ve el
acuse en la ficha. La remisión es un documento independiente: **no cambia la
autoría** del niño/evaluación ni da acceso a la carpeta de Ana.

| Aspecto | Decisión |
|---|---|
| Esquema | v9 → v10 agrega `remisiones` (cola local y caché de acuses) y `receptores_habilitados`. No altera niños, evaluaciones ni alertas. |
| Identidad | `remision.uuid` estable; `evaluacionUuid` y `ninoUuid` vinculan la visita. Se separan `emisorUid`, `receptorUid` y `confirmadaPor`. |
| Creación | La remisión se guarda primero en SQLite con `sincronizada = 0`. Si no hay sesión/red, sobrevive al cierre y se reintenta con el mismo UUID. |
| Colección | `remisiones/{uuid}`. Solo emisor y receptor asignado pueden leerla. Ana crea; Luis confirma una sola vez. |
| Receptor | `receptores/{uid}` es una habilitación mínima y explícita. Cada cuenta se habilita a sí misma; el resto puede leer nombre para elegir destinatario. No es el directorio institucional. |
| Campos compartidos | `ninoNombre`, `comunidad`, `fechaEvaluacion`, `edadMeses`, `pesoKg`, `tallaCm`, `muacCm`, `edema`, `clasificacion`, `color`, `observacion`, `lat`, `lng`, `origen`, `emisorNombre` y `receptorNombre`. Propósito: reconocer el caso y la visita en la bandeja. No se comparte documento, tutor, fecha de nacimiento, historial completo ni acceso a `promotores/{uid}/...`. |
| Acuse | «Recibida» solo acredita recepción. Guarda `confirmadaPor`, `confirmadaPorNombre` y `confirmadaEn`. Atención clínica y cierre quedan para otra entrega. |
| Idempotencia | Repetir el acuse no cambia la primera fecha. Una subida tardía o repetida de Ana no revierte `RECIBIDA`: el cliente lee el estado remoto y las reglas impiden reescribir una remisión recibida. |
| Offline | La bandeja y la ficha se actualizan manualmente. Una confirmación sin red queda local (`sincronizada = 0`) y se reintenta después. |
| Carrera de sesión | La cola usa el `emisorUid` capturado; si cambia la sesión, se detiene el envío y las remisiones restantes conservan su autora. |

**Permisos verificados con clientes reales:**

| Cuenta | Puede leer | Puede modificar |
|---|---|---|
| Ana (emisora) | Su ficha/evaluación; sus remisiones emitidas | Crear remisión y refrescar solo una remisión pendiente; no puede revertir un acuse |
| Luis (receptor) | Únicamente la remisión asignada | Confirmar «Recibida»; no puede leer la carpeta ni el historial de Ana |
| Tercera cuenta | Nada de `promotores/{ana}` ni de `remisiones` ajenas | Nada |
| Demo | Solo datos locales | Nada remoto |

**Límites de esta entrega:** actualización manual de bandeja/ficha, sin FCM ni
notificaciones; sin asignación entre brigadas, directorio institucional,
seguimiento clínico ni cierre del caso. La integración usó Auth/Firestore
Emulator y dos bases SQLite en un solo emulador Android; no se usaron dos
dispositivos físicos. Las reglas se probaron en emulador y **no se desplegaron**.

### 6.9 Mi jornada: preparación y cierre del día (rama `feat/jornada-offline`)

Pantalla `lib/screens/jornada_screen.dart`, accesible como **Mi jornada** en el
menú del panel del promotor. Es una lectura de SQLite para el día en curso, en
dos bloques:

| Bloque | Contenido |
|---|---|
| Preparar el teléfono | Cuenta activa, `Fichas disponibles en este teléfono`, `Evaluaciones pendientes de subir` (o `Evaluaciones solo locales (demo)` con la cuenta demo), botón `Consultar fichas locales` y, solo con cuenta Firebase, `Recuperar mi historial con conexión`. |
| Resumen de hoy | Fecha del día, `Niños distintos visitados`, `Evaluaciones registradas` y los **tres grupos de remisiones**: `Pendientes de envío`, `Enviadas, sin acuse todavía` y `Con recepción confirmada`. Cierra con `Exportar evaluaciones de hoy`. |

| Aspecto | Decisión |
|---|---|
| Fuente | Solo SQLite: no hay consulta a Firestore para armar la jornada. |
| Filtro del día | Por rango (`00:00` a `23:59:59.999`), no por prefijo de fecha: un `LIKE 'YYYY-MM-DD%'` dejaba fuera filas según el tipo de columna. |
| Remisiones | Se cuentan las **creadas hoy**, separando las que aún no se enviaron, las enviadas sin acuse y las confirmadas. Una remisión creada ayer y confirmada hoy **no** aparece. |
| Estado mostrado | Es el último conocido en este teléfono; la bandeja no se refresca sola, hay que abrir `Bandeja de remisiones` y usar `Actualizar bandeja y reintentar`. |
| Fichas locales | `Consultar fichas locales` abre `SeleccionNinoScreen(consultarFichas: true)`, con buscador por nombre o documento (ver 6.10). |
| Exportar | `Exportar evaluaciones de hoy` abre `ReportesScreen` con el día ya cargado como rango; el CSV/PDF sigue siendo local. |
| Cuenta demo | Ve el resumen local, pero no los accesos remotos (recuperación) ni puede confirmar remisiones. |

**Prueba:** `test/jornada_screen_test.dart`.

### 6.10 Ajustes de la sesión del 2026-12-06

| Ajuste | Dónde |
|---|---|
| **Nueva medición desde la ficha**: el botón preselecciona al infante y, al volver del formulario, la ficha se recarga. El `setState` dejó de recibir un callback que devolvía `Future` (defecto de la lista §9). | `lib/screens/nino_detalle_screen.dart`, `test/nino_detalle_screen_test.dart` |
| **Buscador de fichas locales**: campo `Buscar por nombre o documento` y estado `Sin coincidencias en este teléfono`, solo en el modo `consultarFichas`. | `lib/screens/seleccion_nino_screen.dart` |
| **Filtro del día por rango** y remisiones sin acuse incluidas en el resumen de la jornada. | `lib/screens/jornada_screen.dart`, `lib/data/repositorio.dart` |
| **Textos de presentación**: la pantalla de acceso y `Acerca de` ya no se presentan como «Avance 1». | `lib/screens/login_screen.dart`, `lib/screens/acerca_de_screen.dart` |
| **Versión del paquete** `1.1.0+2` (sin release publicado). | `pubspec.yaml` |

**Verificación de la sesión:** `flutter test` → **257/257** en verde
(2026-12-06, rama `feat/jornada-offline`). No se repitió la prueba de
integración con emuladores de Firebase ni la de dos dispositivos físicos.


> ⚠️ **Privacidad:** con cuenta institucional se envían datos de menores
> (nombres, documento, medidas, coordenadas) a **Google Cloud, `us-east1`**. Los
> documentos de `fase_campo/` ya lo declaran y exigen consentimiento explícito y
> aprobación del comité de ética antes del piloto.

---

## 7. Deudas técnicas conocidas

- **~~`historial_screen._recargar`~~** ✅ **corregido en el Bloque 2**: el `setState`
  usa bloque (`{ ... }`) y hay un widget test que verifica el refresco.
- **SMS sin destinatario**: por diseño hasta que exista API/configuración de
  centros de salud. Sin `SEND_SMS`, sin `SharedPreferences`.
- **Sin cifrado local**: los datos de menores están en SQLite en claro. Aceptable
  para prototipo académico, no para producción.
- ~~**Tablas DEMO**~~ ✅ **resuelto**: el cálculo usa `who_referencia_pt` y
  `who_referencia_edad` (OMS 2006, LMS). El **contraste con la Resolución 2465
  de 2016** está en
  [`CONTRASTE_RESOLUCION_2465.md`](entrega_avance1_nutrilaguajira/CONTRASTE_RESOLUCION_2465.md)
  (PDFs en `nutrilaguajira/tool/normativa_co/`). Resultado: la app cubre el
  déficit por P/T y MUAC `< 11,5 cm`, pero **no** clasifica exceso de peso ni
  T/E; el aviso académico está en "Acerca de".
- **Emulador**: Google Messages abre en modo *onboarding*, por lo que el cuerpo
  del SMS no siempre se ve en el compositor; el intent y el `body` son correctos.
- **Compañero de equipo**: falta agregarlo como colaborador de GitHub si va a
  hacer commits.
- **Recuperación explícita**: ya existe restauración de fichas/evaluaciones en
  una instalación nueva desde Firestore (Configuración → Recuperar mi
  historial). No descarga alertas, asignaciones, IPS ni datos de otras cuentas;
  la recuperación automática queda para una entrega posterior.
- **Firestore con datos identificables**: nombres y documento viajan a la nube;
  antes del piloto se requiere consentimiento extendido y acuerdo de tratamiento
  con Google.
- **APK publicado sin Firebase**: `v0.4.0-sprint4` no incluye la sincronización.
- **APK desactualizado respecto del código**: el release `v0.4.0-sprint4`
  tampoco incluye remisiones, Mi jornada ni los módulos de UI posteriores. Para
  probar cualquiera de esos flujos hay que compilar desde el código.
- **Ramas de trabajo sin integrar**: `feat/ui-offline-8-modulos`,
  `feat/api-rest-remisiones` y `feat/jornada-offline` están en `origin` y
  ninguna está en `main`. Cada una trae su propio `versionEsquema` (v12, v10 y
  v10), así que la app migra la base al abrir según la rama que se compile.
- **Remisiones: solo acuse.** El único cierre posible es «Recibida». No hay
  rechazo, cierre clínico ni notificación; la bandeja se refresca a mano.
- **API REST de remisiones**: se probó con Auth/Firestore Emulator; no está
  desplegada ni publicada con HTTPS, y su directorio de receptores es un mapa
  configurado a mano (`IPS_RECEPTORES_JSON`).

---

## 8. Cómo se verificó (repetir antes de cada entrega)

1. `flutter analyze` → sin observaciones.
2. `flutter test` → **257/257** en `feat/jornada-offline` (en `main` el número
   es otro: la suite no es la misma entre ramas).
3. `dart format --set-exit-if-changed lib test tool` → sin cambios.
4. Emulador: login → registrar infante → evaluación → semáforo → cerrar app →
   reabrir → historial intacto; generar CSV/PDF; encolar y enviar una alerta;
   abrir "Zonas en riesgo".
5. Clonar el repo en `/tmp` y correr `flutter test` desde el clon.

Evidencia visual: `entrega_avance1_nutrilaguajira/screenshots/`
(`sprint2_gps/`, `sprint3_reportes/`) y los resúmenes
`EVIDENCIAS_SPRINT2.md` / `EVIDENCIAS_SPRINT3.md`.

---

## 9. Defectos ya corregidos (no reintroducir)

1. `ListTileThemeData.titleTextStyle` sin `color` → nombre del infante invisible.
2. Evaluación recién creada sin `ninoNombre`/`comunidad` → "Comunidad —" en el
   resultado.
3. Borde Z = −2 con error de coma flotante → clasificaba ROJO mostrando −2.00.
4. "La talla es obligatorio" → concordancia de género en validadores.
5. Date picker en inglés → `flutter_localizations` con `locale: es`.
6. Tildes faltantes en textos visibles y en la semilla.
7. `setState` con callback que devuelve `Future` en la pantalla de alertas →
   corregido con bloque `{ ... }` (la misma deuda existe en `historial_screen`).

---

## 11. Punto de reanudación (2026-11-25)

Sesión pausada aquí. Todo está commiteado y subido; no hay trabajo a medias.

### 11.1 Hecho y verificado

| Ítem | Evidencia |
|---|---|
| Firebase integrado (Auth + Firestore, esquema v7) | commit `615f56d`; 139/139; `flutter build apk --debug` OK |
| Firebase CLI autenticada y reglas publicadas | `coachingedwin@gmail.com`; `deploy --only firestore:rules` → *released* |
| Proyecto fijado | `.firebaserc` (commit `d8e25a9`) |
| Documentos de campo | `fase_campo/` (borradores v0.1; consentimiento v0.2 con la nube declarada) |
| Keystore | contraseña nueva, `.tar.gz` + `.gpg` verificados, secretos en keyring |

### 11.2 Pendiente, en orden sugerido

1. **Prueba real de login + sync** (no hecha: sin cuenta de prueba en un
   dispositivo). Checklist:
   - crear/iniciar sesión con un correo de Firebase en el teléfono;
   - modo avión → tamizar → ver "pendientes";
   - quitar modo avión → debe subir solo;
   - en consola: `promotores/{uid}/ninos`, `.../evaluaciones` y
     `alertas_criticas/{uid}_{uuid}` solo si hubo ROJO.
2. **Restringir la API key** en Google Cloud (package + SHA-1 de firma).
3. **Release `v0.5.0`** con Firebase (subir `version:` en `pubspec.yaml`).
4. **Distribuir el kit del keystore** a gestor + USB cifrado + nube, y verificar
   cada copia con `verificar-backup.sh`.
5. **Aprobación institucional** de protocolo/consentimiento + validación del
   wayuunaiki con hablantes nativos.
6. **Decidir R-03/R-04** (SMS con nombre del niño y sin destinatario fijo).

### 11.3 Comandos de reanudación

```bash
cd ~/dev/NutriLaGuajira && git pull
cd entrega_avance1_nutrilaguajira/nutrilaguajira
flutter pub get
flutter analyze && flutter test          # 0 issues / 139/139
dart format --output=none --set-exit-if-changed lib test tool

firebase login:list                       # debe seguir coachingedwin@gmail.com
firebase deploy --only firestore:rules    # idempotente
```

### 11.4 Reglas que no se rompen

Resumen de `nutrilaguajira/CONTEXTO_OPENCODE.md` §8:

- SQLite es la **fuente de verdad**; Firestore es transporte. La app abre sin
  red y sin Firebase.
- El cálculo y el semáforo **nunca** se mueven a la nube.
- `SmsIntentStrategy` no se elimina.
- Errores de red **silenciosos**: quedan pendientes y se reintentan.
- Cambios de esquema → subir `versionEsquema` + migración + tests.
- Base `(default)` con paréntesis; no crear otra.
- No commitear `local.properties`, `key.properties`, `*.jks`, `build/`.

---

### 11.5 Punto de reanudación (2026-12-06)

Estado: en `feat/jornada-offline` están Mi jornada y los ajustes de la sesión,
con la recuperación de historial y las remisiones con acuse ya presentes en la
rama; `flutter test` da **257/257**. La API REST vive en
`feat/api-rest-remisiones` y los 8 módulos de UI en `feat/ui-offline-8-modulos`.
**Nada de esto está en `main`** y el release publicado es anterior.

Pendiente, en orden sugerido:

1. Revisar e integrar las tres ramas en `main`. Al integrarlas, el esquema debe
   quedar en el **mayor** (`versionEsquema = 12`) con las migraciones de todas
   las ramas encadenadas; no basta con tomar una.
2. Publicar el release con la versión actual (`1.1.0+2` o la que corresponda)
   usando `--release --split-per-abi`, y verificar la firma.
3. **Prueba real en dos dispositivos** con cuentas Firebase distintas: remitir,
   acusar sin red y ver el acuse al recuperar conexión. Hasta hoy esto se
   verificó con emuladores y dos bases SQLite en un solo emulador Android.
4. Desplegar y validar las reglas de Firestore, incluidas las de remisiones
   (`receptores`, `remisiones`), que solo se probaron en emulador.
5. Mantener la validación de campo y la capacitación en **2027-1**; nada de lo
   anterior las adelanta.

---

## 10. Contacto y equipo

- Autor del repo: `eabarriosTGC` (LinuxeroGuajiro).
- Compañero de equipo: **pendiente** de agregar como colaborador / de registrar
  los hallazgos que reporte desde `COMO_PROBAR.md`.
