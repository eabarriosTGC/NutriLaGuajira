# NutriLaGuajira

Aplicación móvil **offline-first** para el tamizaje nutricional infantil, el
seguimiento de casos y la remisión de evaluaciones en comunidades rurales
dispersas de La Guajira, Colombia.

Proyecto académico — Escuela de Ingeniería de Sistemas (Uniguajira). Es un
prototipo en desarrollo: **SQLite en el teléfono es la fuente de verdad** y la
nube es opcional.

## Qué hace hoy

| Módulo | Pantalla (`lib/screens/`) | Alcance |
|---|---|---|
| Tamizaje y semáforo | `evaluacion_form_screen.dart`, `resultado_screen.dart` | Peso, talla, MUAC y edema bilateral; Z Peso/Talla, Talla/Edad y Peso/Edad con tablas OMS 2006 (LMS); clasificación verde/amarillo/rojo; captura opcional de GPS de la ranchería. |
| Detalle del tamizaje | `detalle_evaluacion_screen.dart` | Evaluación guardada, semáforo con pictogramas y acceso a la ficha del niño. |
| Historial | `historial_screen.dart` | Tamizajes locales con filtros y detalle. |
| Ficha del niño | `nino_detalle_screen.dart` | Progreso, línea de tiempo, lista de evaluaciones, **nueva medición** sobre la misma ficha, remisiones del caso y acceso a la evolución. |
| Evolución con curvas OMS | `evolucion_nino_screen.dart` | Serie del niño frente a los percentiles P3/P50/P97 de la tabla local (Talla/Edad y Peso/Edad). |
| Zonas y mapa de riesgo | `zonas_riesgo_screen.dart`, `zona_detalle_screen.dart`, `mapa_riesgo_screen.dart` | Consolidado por ranchería ordenado por criticidad y mapa (OpenStreetMap con lienzo de respaldo sin red). |
| Remisiones | `remisiones_screen.dart` | Enviar una evaluación a otra cuenta, bandeja de recibidas y emitidas, acuse **Recibida**; la cola funciona sin red. |
| Mi jornada | `jornada_screen.dart` | Preparación del teléfono y cierre del día: fichas locales, pendientes de subir, remisiones del día en tres grupos y exportación de las evaluaciones de hoy. |
| Recuperar historial | `recuperar_historial_screen.dart` | Importar a SQLite las fichas y evaluaciones propias ya sincronizadas en Firestore. |
| Reportes | `reportes_screen.dart`, `reporte_pdf_preview_screen.dart` | CSV y PDF con filtros por fecha/comunidad/estado, incluidos los tres Z-scores y las coordenadas de los casos rojos. |
| Alertas SMS | `alertas_screen.dart` | Cola local de alertas, envío por intent `sms:?body=` y reintento de fallidas. |
| Configuración | `configuracion_screen.dart` | Modo de alto contraste y acceso a la recuperación de historial. |
| Acerca de | `acerca_de_screen.dart` | Versión, fuentes de las tablas y aviso normativo. |
| Acceso y captura | `login_screen.dart`, `home_screen.dart`, `seleccion_nino_screen.dart`, `nino_form_screen.dart` | Login local o con correo, panel del promotor, búsqueda de fichas en el teléfono y registro de infantes. |

## Estado del repositorio (2026-12-06)

| Dato | Valor |
|---|---|
| Versión del paquete | `1.1.0+2` en `pubspec.yaml`. **No hay tag ni release con esta versión.** |
| Rama base | `main` (sin los módulos de UI de 8 módulos, sin remisiones ni Mi jornada). |
| Ramas de trabajo | `feat/ui-offline-8-modulos`, `feat/api-rest-remisiones`, `feat/jornada-offline`: publicadas en `origin` y **no integradas en `main`**. |
| Etiquetas publicadas | `v0.1.0-avance1`, `v0.3.0-sprint3`, `v0.4.0-sprint4`. |
| Esquema SQLite | `DbNutriLaGuajira.versionEsquema = 10` en `feat/jornada-offline` (la rama de UI de 8 módulos llega a 12; `main` quedó en 5). |
| Pruebas | `flutter test` → **257 pruebas en verde** (árbol de `feat/jornada-offline`, 2026-12-06). |

Las versiones del esquema no son intercambiables entre ramas: cada una trae sus
propias migraciones y la app migra la base existente al abrir. El detalle por
rama está en [`ESTADO.md`](ESTADO.md).

## Local y nube

**Siempre local (SQLite):** login demo, fichas, evaluaciones, semáforo, curvas,
historial, ficha del niño, Mi jornada, reportes CSV/PDF, alertas SMS, zonas de
riesgo y la cola de remisiones. La app abre y trabaja sin red.

**Opcional, con cuenta Firebase y red:**

- **Subida por lotes** de fichas, evaluaciones y alertas rojas a Cloud Firestore,
  con autoría por cuenta (`autor_uid`) y **última subida confirmada** por cuenta
  (`estado_sincronizacion`).
- **Recuperación del historial propio** desde Firestore a SQLite, explícita
  (Configuración o Mi jornada), con rechazo de páginas servidas desde caché.
- **Remisiones** entre cuentas con acuse «Recibida», incluidas las que se crean
  o confirman sin conexión.
- **API REST de remisiones** en [`api-remisiones/`](api-remisiones/README.md)
  para un receptor institucional (bandeja y acuse), probada con emuladores.

**Nunca en la nube:** el cálculo del Z, el semáforo y la semilla de
demostración. Firestore es transporte, no motor de decisión.

## Referencias OMS

- `assets/who_referencia_pt.csv` — parámetros LMS de Peso/Talla (OMS 2006).
- `assets/who_referencia_edad.csv` — parámetros LMS de Talla/Edad y Peso/Edad.
- `tool/fuentes_who/` — los 10 `.xlsx` oficiales de origen, con su `README.md`,
  URL de descarga y SHA-256 de cada archivo.
- `tool/generar_referencias_who.py` — regenera los dos CSV desde esos `.xlsx`.

```bash
cd entrega_avance1_nutrilaguajira/nutrilaguajira
python3 tool/generar_referencias_who.py   # reescribe los dos CSV
```

Con los `.xlsx` actuales, `who_referencia_pt.csv` queda con 484 filas de datos
y `who_referencia_edad.csv` con 240. El script no toca la base ni el código.

Los CSV van empaquetados como assets (`assets:` en `pubspec.yaml`), así que la
app los carga al crear la base, sin internet.

## Cómo correr

Requisitos: Flutter (probado con 3.47.9 stable) y un dispositivo o emulador
Android 7.0 (API 24) o superior.

```bash
cd entrega_avance1_nutrilaguajira/nutrilaguajira
flutter pub get
flutter run
```

Credenciales demo: usuario `promotor`, contraseña `demo123` (cuenta local, no
sincroniza). Para la parte de nube hace falta una cuenta de Firebase Auth; la
configuración está en
[`README_FIREBASE.md`](entrega_avance1_nutrilaguajira/nutrilaguajira/README_FIREBASE.md).

Sin un dispositivo a mano, el APK de depuración también se instala por USB:

```bash
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

## Cómo se prueba

```bash
cd entrega_avance1_nutrilaguajira/nutrilaguajira
flutter test                       # suite completa (257 casos al 2026-12-06)
flutter test test/jornada_screen_test.dart test/remision_service_test.dart
```

La guía de prueba manual, caso por caso, está en
[`COMO_PROBAR.md`](COMO_PROBAR.md). Las pruebas de integración con Firebase
(Auth Emulator + Firestore Emulator y las reglas del proyecto) se ejecutan con
`tool/ejecutar_integracion_firebase.sh`; la API de remisiones tiene sus propias
pruebas en `api-remisiones/emulator.test.mjs`.

## APKs publicados

El release más reciente es **`v0.4.0-sprint4`** (release firmado, split por
ABI). Corresponde al estado del Sprint 4 técnico: **no incluye** Firebase, ni
remisiones, ni Mi jornada, ni los módulos de UI posteriores. Para probar lo
descrito en este README hay que compilar desde el código (ver *Cómo correr*).

| APK | Dispositivos |
|---|---|
| [`app-arm64-v8a-release.apk`](https://github.com/eabarriosTGC/NutriLaGuajira/releases/download/v0.4.0-sprint4/app-arm64-v8a-release.apk) | La mayoría de Android modernos (64 bits) |
| [`app-armeabi-v7a-release.apk`](https://github.com/eabarriosTGC/NutriLaGuajira/releases/download/v0.4.0-sprint4/app-armeabi-v7a-release.apk) | Android de 32 bits (equipos antiguos) |
| [`app-x86_64-release.apk`](https://github.com/eabarriosTGC/NutriLaGuajira/releases/download/v0.4.0-sprint4/app-x86_64-release.apk) | Emuladores x86_64 |

Las APK no se commitean: van como assets del release. El keystore de firma se
guarda fuera del repositorio.

## Documentación

- [`ESTADO.md`](ESTADO.md) — traspaso: estado por rama, decisiones, deudas y
  punto de reanudación.
- [`COMO_PROBAR.md`](COMO_PROBAR.md) — guía paso a paso de prueba manual.
- [`api-remisiones/README.md`](api-remisiones/README.md) — contrato HTTP,
  configuración y prueba con emuladores de la API de remisiones.
- [`entrega_avance1_nutrilaguajira/nutrilaguajira/README_FIREBASE.md`](entrega_avance1_nutrilaguajira/nutrilaguajira/README_FIREBASE.md) — configurar y operar Firebase (Auth + Firestore).
- [`entrega_avance1_nutrilaguajira/nutrilaguajira/DISENO_FIRESTORE.md`](entrega_avance1_nutrilaguajira/nutrilaguajira/DISENO_FIRESTORE.md) — colecciones, campos y flujo de sincronización.
- [`entrega_avance1_nutrilaguajira/nutrilaguajira/README_UI.md`](entrega_avance1_nutrilaguajira/nutrilaguajira/README_UI.md) — módulos de interfaz offline, alto contraste y curvas.
- [`entrega_avance1_nutrilaguajira/ROADMAP_INTEROPERABILIDAD.md`](entrega_avance1_nutrilaguajira/ROADMAP_INTEROPERABILIDAD.md) — fases y gates de interoperabilidad institucional.
- [`entrega_avance1_nutrilaguajira/CONTRASTE_RESOLUCION_2465.md`](entrega_avance1_nutrilaguajira/CONTRASTE_RESOLUCION_2465.md) — contraste técnico con la Resolución 2465 de 2016.
- [`entrega_avance1_nutrilaguajira/fase_campo/`](entrega_avance1_nutrilaguajira/fase_campo/README.md) — materiales para la validación de campo de 2027-1: protocolo, guía del promotor, guía wayuunaiki (plantilla), capacitación, consentimiento e instrumentos.
- **Documentos históricos de la primera entrega** (`entrega_avance1_nutrilaguajira/informe_avance1.md`, `demo_script.md`, `EVIDENCIAS_SPRINT{2,3,4}.md`, `screenshots/`): se conservan como registro de esa entrega y no describen el estado actual del producto.

## Estructura del repositorio

```
README.md                       este documento
ESTADO.md                       traspaso: estado por rama, decisiones y deudas
COMO_PROBAR.md                  guía de prueba manual
ESTRATEGIA_ARTICULACION.md      estrategia con actores institucionales
api-remisiones/                 API REST de remisiones (Node, pruebas con emuladores)
odd/                            tareas y documentos de trabajo del desarrollo
entrega_avance1_nutrilaguajira/
  fase_campo/                   materiales de validación de campo (2027-1)
  informe_avance1.md            informe histórico de la primera entrega
  demo_script.md                guion histórico de exposición
  EVIDENCIAS_SPRINT{2,3,4}.md   evidencias históricas por sprint
  screenshots/                  capturas históricas (sprint2_gps, sprint3_reportes, sprint4_te_pe)
  nutrilaguajira/               proyecto Flutter (lib/, test/, assets/, tool/)
```

## Limitaciones conocidas

- **Las ramas de trabajo no están integradas.** `main` es la base y no contiene
  remisiones, Mi jornada ni los módulos de UI posteriores; esas tres ramas
  siguen solo en `origin` y el APK publicado es anterior a todo eso.
- **La sincronización con Firestore es de subida** más una recuperación manual
  del historial propio. Las alertas rojas se escriben en `alertas_criticas`
  pero no se leen desde otras cuentas; no hay descarga automática ni asignación
  entre brigadas. La interoperabilidad FHIR/API institucional sigue bloqueada
  por los Gates 1–3 del roadmap.
- **La API de remisiones se probó con emuladores**; no está desplegada ni
  publicada con HTTPS.
- **Remisiones: solo acuse.** Una remisión pasa de `PENDIENTE` a `RECIBIDA`; no
  hay rechazo, cierre clínico, notificaciones push ni seguimiento posterior. La
  bandeja y la ficha se actualizan manualmente.
- **Alertas SMS sin destinatario** por diseño: el brigadista lo elige en su app
  de mensajes. No se usa `SEND_SMS`.
- **Contraste normativo parcial**: las tablas son las OMS 2006 y el semáforo usa
  P/T, MUAC y edema. El exceso de peso no se clasifica, la desnutrición aguda
  moderada y severa no se distinguen y Talla/Edad es informativo. Ver
  `CONTRASTE_RESOLUCION_2465.md`.
- **El mapa real requiere red**: las teselas son de OpenStreetMap y sin conexión
  se dibuja un lienzo de respaldo (posición relativa, no cartográfica).
- **Sin cifrado local**: los datos de menores están en SQLite en claro.
  Aceptable para un prototipo académico, no para producción.
- **Solo Android**; no hay versión iOS ni internacionalización (textos en
  español dentro del código, sin wayuunaiki).
- **La cuenta demo no sincroniza**: es local por diseño.
- **La validación en campo y la capacitación** con promotores están pautadas
  para **2027-1** según el plan de trabajo; nada de este repositorio sustituye
  esa validación.

## Aviso

Prototipo académico. **No sustituye diagnóstico médico.** El cálculo usa los
estándares OMS 2006 en formato LMS. La aplicación normativa de la Resolución
2465 de 2016 / Resolución 115 de 2026 debe validarse antes de uso clínico.

Licencia: MIT.
