# README de la UI offline — 8 módulos

Alcance: iteración **UI/UX offline** de NutriLaGuajira, en la rama
`feat/ui-offline-8-modulos` (no integrada en `main` al 2026-12-06). Documenta
los 8 módulos visuales implementados, cómo probarlos, el estado real de las
curvas OMS, el modo de alto contraste y una descripción detallada de las 4
pantallas principales. El resto del producto (tamizaje, remisiones, Mi jornada,
reportes y sincronización) está en `../../README.md` y en `../../ESTADO.md`.

Regla de la app que gobierna todo lo de abajo: **la fuente de verdad de la UI es
SQLite**. Ningún gráfico, mapa o agregado consulta Firestore; la nube solo
recibe copia de los registros cuando hay red y sesión iniciada.

Rutas relativas a la raíz del proyecto Flutter
(`entrega_avance1_nutrilaguajira/nutrilaguajira/`).

---

## 1. Qué se agregó

| Módulo | Spec | Pantalla / widget | Archivo | Para qué sirve en campo |
|---|---|---|---|---|
| 1. Gráfico de evolución | S1 | `EvolucionNinoScreen` | `lib/screens/evolucion_nino_screen.dart` | Ver si el niño se acerca o se aleja de las curvas P3/P50/P97 en Talla/Edad o Peso/Edad. |
| 2. Barra de progreso | S2 | `TarjetaProgresoNutricional` | `lib/widgets/progreso_nutricional.dart` | Ubicar de un vistazo el Z P/T actual en la zona roja/amarilla/verde y ver si mejora o empeora. |
| 3. Línea de tiempo | S3 | `LineaTiempoNino` | `lib/widgets/linea_tiempo_nino.dart` | Reconstruir la historia del infante: tamizajes, alertas SMS y cambios de estado, del más reciente al más antiguo. |
| 4. Mapa de riesgo | S4 | `MapaRiesgoScreen` + `MapaLienzoRespaldo` | `lib/screens/mapa_riesgo_screen.dart`, `lib/widgets/mapa_lienzo_respaldo.dart` | Ubicar las rancherías con casos y priorizar la visita de la brigada. |
| 5. Dashboard de inicio | S5 | `DashboardPromotor` (visual) + `HomeScreen` (ciclo de vida) | `lib/widgets/dashboard_promotor.dart`, `lib/screens/home_screen.dart` | Arrancar el día sabiendo cuántos tamizajes lleva, cuántos casos rojos hay y qué rancherías priorizar. |
| 6. Alto contraste | S6 | `ConfiguracionScreen` + tema | `lib/screens/configuracion_screen.dart`, `lib/theme/tema.dart`, `lib/services/preferencias_app.dart`, `lib/main.dart` | Leer la pantalla a plena luz del sol y con baja visión. |
| 7. Semáforo con pictogramas | S7 | `SemaforoNutricional` | `lib/widgets/semaforo_pictograma.dart` | Comunicar el estado sin depender de leer: ✅ / ⚠️ / 🚨 con frase clara en negrita. |
| 8. Estado de sincronización | S8 | `TarjetaEstadoSync` | `lib/widgets/tarjeta_estado_sync.dart` | Saber si los datos están solo en el teléfono, cuántos faltan por subir y cuál fue la última subida confirmada de la cuenta activa. |

Archivo de apoyo creado en la misma iteración: `lib/screens/nino_detalle_screen.dart`
(ficha del niño), que es el contenedor de los módulos 1, 2 y 3.

### Dependencias nuevas

Leídas de `pubspec.yaml` (restricción) y de `pubspec.lock` (versión resuelta):

| Paquete | `pubspec.yaml` | Versión resuelta | Uso |
|---|---|---|---|
| `fl_chart` | `^1.3.2` | 1.3.2 | `LineChart` del módulo 1. |
| `flutter_map` | `^8.3.2` | 8.3.2 | Mapa con teselas de OpenStreetMap del módulo 4. |
| `latlong2` | `^0.10.1` | 0.10.1 | `LatLng` para los marcadores del mapa. |

**Las tres resolvieron sin conflicto**: no hubo que comentar ninguna en
`pubspec.yaml` (la salida alternativa que preveía SC.5 no fue necesaria).
Verificado con `flutter pub get`, `flutter analyze` (0 issues) y `flutter test`
(221 pruebas en verde en `feat/ui-offline-8-modulos` al escribir este
documento).

---

## 2. Cómo probar cada módulo

### 2.0 Comandos globales

```bash
cd entrega_avance1_nutrilaguajira/nutrilaguajira
flutter pub get
flutter analyze            # resultado esperado: No issues found!
flutter test               # resultado esperado: 221 pruebas, All tests passed!
```

El conteo **221** es el observado al escribir este documento en la rama
`feat/ui-offline-8-modulos` (`flutter test` → `+221: All tests passed!`). Si
agregas pruebas, sube; no es un número fijo del proyecto: al 2026-12-06 la rama
`feat/jornada-offline` da 257.

Para levantar la app en un dispositivo o emulador: `flutter run`. La app arranca
en `LoginScreen` (`Usuario o correo`, `Contraseña`, botón `Ingresar`) y al
ingresar abre el `HomeScreen`.

### 2.1 Módulo 5 — Dashboard (pantalla de inicio)

- **Ruta:** iniciar la app → ingresar en `LoginScreen` → se abre el dashboard
  (AppBar `NutriLaGuajira`).
- **Qué deberías ver**, de arriba hacia abajo:
  1. `Hola, <nombre del promotor>` (sin sesión cae en `Hola, Promotor(a)`).
     Debajo: `Panel del promotor · todo guardado en este teléfono`.
  2. Tres tarjetas con número grande: `Tamizajes esta semana` (detalle
     `Últimos 7 días`), `Casos Rojos detectados` (detalle
     `Desnutrición aguda en este dispositivo`, número en rojo del semáforo) y
     `Alertas pendientes por sincronizar` (detalle
     `Registros locales sin subir a la nube`).
  3. Tarjeta destacada en color primario: `Nuevo Tamizaje` /
     `Registrar infante y evaluación antropométrica`.
  4. `Rancherías con más riesgo` — top 5 por rojos y luego amarillos, con barra
     proporcional roja/amarilla/verde y pie `N tamizajes · último dd/MM/yyyy`.
     Botón `Ver mapa completo`.
  5. `Sincronización` → tarjeta del módulo 8.
  6. Menú: `Historial`, `Reportes`, `Alertas SMS`, `Bandeja de remisiones`,
     `Zonas en riesgo`, `Mapa de riesgo`, `Configuración`, `Acerca de`.
- **Test:** `flutter test test/home_screen_test.dart`
  (cubre S5.2.1–S5.2.5 y la navegación del menú).

### 2.2 Módulo 1 — Gráfico de evolución

- **Ruta:** dashboard → tarjeta `Nuevo Tamizaje` → pantalla `Nuevo tamizaje`
  (`SeleccionNinoScreen`) → botón con tooltip `Ficha del niño` (ícono
  `assignment_ind`, a la derecha de la fila del infante) → `Ficha del niño`
  (`NinoDetalleScreen`) → botón `Ver evolución`.
  Ruta alterna: dashboard → `Historial` → tocar una evaluación →
  `Detalle del tamizaje` → botón `Ficha del niño` → `Ver evolución`.
- **Qué deberías ver:** AppBar `Evolución del niño`; nombre del niño;
  `<edad> meses · <sexo>`; selector segmentado `Talla/Edad`, `Peso/Edad`,
  `Peso/Talla`; tarjeta con el `LineChart` (300 px de alto) y la leyenda
  `P3`, `P50`, `P97`, `Tamizajes`. Ejes rotulados según el indicador
  (`Edad (meses)` / `Talla (cm)` / `Peso (kg)`).
  En `Peso/Talla` aparece el aviso literal `Sin curvas de referencia para
  Peso/Talla: la tabla local solo contiene Talla/Edad y Peso/Edad.`
  En los otros dos indicadores, al pie:
  `Curvas P3/P50/P97 oficiales OMS 2006 desde la tabla local
  who_curvas_referencia; se regeneran con tool/generar_referencias_who.py.`
- **Test:** `flutter test test/evolucion_nino_screen_test.dart`
  (el acceso real a `who_curvas_referencia` se cubre en
  `flutter test test/db_migracion_test.dart`).

### 2.3 Módulo 2 — Barra de progreso y tendencia

- **Ruta:** dashboard → `Nuevo Tamizaje` → botón con tooltip
  `Ficha del niño` (ícono `assignment_ind`) → bloque
  `Progreso nutricional` (primera tarjeta de la ficha).
- **Qué deberías ver:** título `Progreso nutricional`; barra horizontal
  segmentada (rojo 2/5, amarillo 1/5, verde 2/5) con un marcador circular; debajo
  `Z P/T: -1.23` y a la derecha la flecha con su texto: `↗ Mejorando`,
  `→ Estable` o `↘ En riesgo`.
  Con una sola medición, en lugar de la tendencia:
  `Registre otra medición para ver la tendencia.`
- **Test:** `flutter test test/progreso_nutricional_test.dart`

### 2.4 Módulo 3 — Línea de tiempo

- **Ruta:** la misma ficha del niño, bloque inferior `Línea de tiempo`.
- **Qué deberías ver:** riel vertical con un ícono por evento y tarjetas con
  tipo (`Tamizaje`, `Alerta SMS`, `Cambio de estado`), fecha
  `dd/MM/yyyy HH:mm` y nota breve. Ejemplo de nota de tamizaje:
  `Peso 8.80 kg, Z: -2.27`. Si el evento tiene semáforo se agrega el chip con la
  clasificación persistida. El orden es del evento más reciente al más antiguo.
- **Test:** `flutter test test/linea_tiempo_nino_test.dart` y
  `flutter test test/nino_detalle_screen_test.dart` (ficha completa).

### 2.5 Módulo 4 — Mapa de riesgo

- **Ruta:** dashboard → `Mapa de riesgo` (menú), o botón `Ver mapa completo`
  del termómetro.
- **Qué deberías ver:** AppBar `Mapa de riesgo`; tarjeta `Resumen del mapa` con
  `Rancherías`, `Con GPS`, `Casos rojos`, `Tamizajes`; luego el mapa de
  OpenStreetMap con un círculo de color por ranchería (con el total de
  evaluados dentro) o, sin red, el aviso
  `Mapa no disponible sin conexión` más el lienzo de respaldo.
  Al tocar un marcador o un círculo se abre la hoja con el nombre de la
  comunidad, el chip de criticidad (`Casos rojos detectados`, `Casos en riesgo`,
  `Todo normal`), `Niños evaluados`, `Casos rojos`, `En riesgo (amarillo)`,
  `Sin riesgo (verde)` y `Última evaluación`.
- **Test:** `flutter test test/mapa_riesgo_screen_test.dart`

### 2.6 Módulo 6 — Alto contraste

- **Ruta:** dashboard → `Configuración` → interruptor `Modo alto contraste`.
- **Qué deberías ver:** el cambio de tema inmediato (sin reiniciar la app) y,
  más abajo, la vista previa `Vista previa del semáforo` con los tres estados.
- **Test:** `flutter test test/tema_alto_contraste_test.dart test/configuracion_screen_test.dart`
  (persistencia incluida: `flutter test test/preferencias_app_test.dart`).
- Detalle completo en la [sección 4](#4-modo-de-alto-contraste).

### 2.7 Módulo 7 — Semáforo con pictogramas

- **Ruta:** se ve en `Configuración` (vista previa de los tres estados) y en
  `Historial` → `Detalle del tamizaje`.
- **Qué deberías ver:** pictograma grande y frase debajo, en negrita:
  `✅ Crecimiento adecuado`, `⚠️ En riesgo, vigilar de cerca`,
  `🚨 Requiere atención urgente`. Una clave desconocida cae en
  `❓ Estado no reconocido`.
- **Test:** `flutter test test/semaforo_pictograma_test.dart`

### 2.8 Módulo 8 — Tarjeta de estado de sincronización

- **Ruta:** dashboard, último bloque (`Sincronización`).
- **Qué deberías ver:** uno de los cuatro títulos —`Sincronizando…`,
  `Datos solo en este teléfono`, `Sin conexión`, `Todo sincronizado`—, las filas
  `Pendientes por subir` (`1 registro` / `N registros`), `Último tamizaje`
  (`Sin tamizajes registrados` o fecha `dd/MM/yyyy HH:mm`) y
  `Última sincronización` (fecha `dd/MM/yyyy HH:mm` si hubo una sincronización
  exitosa en esta sesión, o `Nunca se sincronizó`), y el botón
  `Sincronizar ahora` (deshabilitado mientras sincroniza).
- **Test:** `flutter test test/tarjeta_estado_sync_test.dart`

---

## 3. Curvas OMS: estado real y cómo regenerarlas

**Las curvas ya no son DEMO.** La tabla local `who_curvas_referencia` contiene
los percentiles P3/P50/P97 oficiales.

### 3.1 Cadena de procedencia

1. **Fuente primaria:** los 10 `.xlsx` de los *WHO Child Growth Standards
   (2006)* en `tool/fuentes_who/` (`wfl_*`, `wfh_*`, `lhfa_*`, `wfa_*`). Ese
   directorio tiene su propio `README.md` con la URL de descarga y el **SHA-256**
   de cada archivo, y el comando para verificarlos (`sha256sum
   tool/fuentes_who/*.xlsx`). No se modifican.
2. **Script de conversión:** `tool/generar_referencias_who.py` lee esos `.xlsx`
   (los abre como ZIP + XML, sin dependencias externas) y escribe dos CSV con
   los parámetros **LMS** oficiales:
   - `assets/who_referencia_pt.csv` — columnas `sexo, talla_cm, tipo, l, m, s`
     (peso para la longitud `L` / talla `H`). 484 filas de datos.
   - `assets/who_referencia_edad.csv` — columnas `indice, sexo, edad_meses, l,
     m, s` para `T/E` y `P/E`. 240 filas de datos.
3. **Base local:** al crear la base (o migrar), `lib/data/db_nutrilaguajira.dart`
   carga esos CSV en las tablas `who_referencia_pt` y `who_referencia_edad` (uso
   del motor de Z) y, además, **siembra `who_curvas_referencia`** desde la
   constante `curvasReferenciaOms` mediante `seedCurvasOms(lote)`:
   - `onCreate` (base nueva) llama a `seedCurvasOms`;
   - la migración `if (oldVersion < 6)` crea la tabla, el índice
     `idx_curva_lookup` y la siembra;
   - la migración `if (oldVersion < 7)` borra y vuelve a sembrar las curvas para
     que la base existente quede con los percentiles oficiales.
   Esquema en esta rama: `DbNutriLaGuajira.versionEsquema = 12` (la rama
   `feat/jornada-offline` va en 10 y `main` en 5; cada una trae sus propias
   migraciones encima de este bloque de curvas).
4. **Percentiles:** `curvasReferenciaOms` se deriva de los LMS con
   `X = M * (1 + L*S*z)^(1/L)` y `z = ±1.88079` para P3 y P97; P50 es la `M`.
   Contiene `talla_edad` y `peso_edad` para ambos sexos (`M`/`F`) en los meses de
   control **0, 3, 6, 9, 12, 18, 24, 36, 48 y 60**.
5. **Consumo:** `Repositorio.curvasReferencia(indice:, sexo:)` hace una sola
   consulta con `WHERE indice = ? AND sexo = ?` (resuelta por el índice
   `idx_curva_lookup`) y `EvolucionNinoScreen` la dibuja con `fl_chart`.

### 3.2 Cómo regenerar

Desde la raíz de `nutrilaguajira/`:

```bash
python3 tool/generar_referencias_who.py
```

Salida esperada:

```text
P/T: 484 filas
T/E + P/E: 240 filas
```

Qué queda reescrito: **solo** `assets/who_referencia_pt.csv` y
`assets/who_referencia_edad.csv` (el script escribe esos dos archivos; no toca
la base ni el código).

> **Importante (limitación real del script):** la constante Dart
> `curvasReferenciaOms` en `lib/data/db_nutrilaguajira.dart` **no** se
> regenera sola. El script tiene la función `escribir_curvas()`, que imprime el
> bloque Dart listo para pegar, pero `main()` no la invoca. Si cambian los
> `.xlsx`, después de regenerar los CSV hay que actualizar a mano
> `curvasReferenciaOms` y subir `versionEsquema` (con su bloque de migración)
> para que las bases ya instaladas vuelvan a sembrar la tabla. En el caso
> normal (mismas tablas OMS 2006) no hay nada que hacer: los CSV y la constante
> ya son consistentes.

Los CSV van empaquetados como assets (`flutter: assets:` en `pubspec.yaml`), así
que la app los carga al crear la base sin necesidad de internet.

### 3.3 Limitación de indicadores: Peso/Talla sin curvas

La tabla `who_curvas_referencia` contiene **solo** `talla_edad` y `peso_edad`.
Por eso, en el selector del gráfico, la opción **`Peso/Talla` muestra
únicamente los puntos del niño, sin curvas de referencia**, y la pantalla lo
declara con el aviso `Sin curvas de referencia para Peso/Talla: la tabla local
solo contiene Talla/Edad y Peso/Edad.` Los parámetros LMS de P/T sí existen en
la base (tabla `who_referencia_pt`, usada por el motor de Z), pero no se
proyectaron a percentiles para el gráfico.

### 3.4 Resolución 2465 de 2016: estado del contraste

Resumen de `../CONTRASTE_RESOLUCION_2465.md` (en
`entrega_avance1_nutrilaguajira/`):

- **Base técnica:** las tablas OMS 2006 son las que la resolución adopta
  (Artículo 1). El contraste de datos **no encontró diferencias** entre los
  valores de la app y los archivos originales de la OMS: la brecha está en la
  lógica de clasificación, no en las referencias.
- **Sí coincide:** P/T del lado del déficit (riesgo `≥ -2 a < -1`,
  desnutrición aguda `< -2`), MUAC `< 11,5 cm` desde los 6 meses.
- **Pendiente (no implementado):** el **exceso de peso** (`> +1`, `> +2`,
  `> +3`: riesgo de sobrepeso, sobrepeso, obesidad) hoy cae en `VERDE`; la
  **subcategoría moderada/severa** no se distingue (ambas son `ROJO`); **T/E**
  solo se calcula como dato informativo, no clasifica.
- **`test/resolucion_2465_test.dart`** fija los bordes `-1,00`, `-1,01`,
  `-2,00`, `-2,01`, `-3,00`, `-3,01`, el MUAC `11,4/11,5/12,5/12,6 cm`, el edema
  y la brecha de exceso de peso: si alguien cambia un umbral, la prueba falla y
  obliga a actualizar ese documento.
- **Conclusión honesta:** la app es **normativamente parcial**. Las tablas son
  las oficiales, pero el **contraste normativo formal sigue pendiente** y este
  documento no afirma cumplimiento de la Resolución 2465.

---

## 4. Modo de alto contraste

### 4.1 Cómo se activa

Dashboard → `Configuración` (`lib/screens/configuracion_screen.dart`) →
interruptor **`Modo alto contraste`**, con el subtítulo
`Fondo blanco, texto negro más grande y botones altos. Sirve para leer la
pantalla en exteriores, bajo mucha luz del sol, y para quienes ven poco de
cerca.`

### 4.2 Qué cambia exactamente

Definido en `construirTemaAltoContraste()` (`lib/theme/tema.dart`), que parte
del tema claro normal (misma semilla de marca `0xFF00695C`) y lo endurece:

| Elemento | Tema normal | Alto contraste |
|---|---|---|
| Fondo del scaffold | `0xFFF6F8F7` | `Colors.white` (blanco puro) |
| `contrastLevel` del `ColorScheme` | 0.6 | 1 |
| Texto (`onSurface`, `onSurfaceVariant`) | derivado de la semilla | `Colors.black`, igual que `outline` |
| Escala tipográfica | tamaños Material por defecto | ×**1.2** (`escalaTipograficaAltoContraste = 1.2`), y `headline*`, `title*`, `body*`, `label*` en `FontWeight.w700`, color negro |
| AppBar | fondo color primario, título 22 / w700 | fondo `Colors.black`, texto blanco 24 / **w900** |
| Botones llenos | alto mínimo 58, texto 18 / w700, radio 14 | alto mínimo **68**, texto 21 / **w800**, radio 20 |
| Botones contorneados | alto 56, texto 17 / w600 | alto **66**, borde negro de 2 px, texto 20 / **w800** |
| Campos de texto | relleno blanco, borde normal | borde negro de 2 px, relleno 18/22, radio 18 |
| Tarjetas | borde `outlineVariant`, radio 16 | fondo blanco, borde negro de 2 px, radio 20 |
| `ListTile` | título 17 / w600 | título 21.6 (18 × 1.2) / w700 negro; subtítulo 18 (15 × 1.2) / w600 negro |

La escala se aplica en `textTheme` (no en `MediaQuery`), justamente para que sea
verificable desde las pruebas: `construirTemaAltoContraste().textTheme`.

### 4.3 Cómo persiste

- Clase: `PreferenciasApp` (`lib/services/preferencias_app.dart`), sobre
  `SharedPreferences`.
- Clave real: **`nutrilaguajira.alto_contraste`** (booleana), construida como
  `'${prefijo}alto_contraste'` con `prefijo = 'nutrilaguajira.'` para no chocar
  con las claves del login offline.
- `activarAltoContraste(bool)` escribe el valor y actualiza el
  `ValueNotifier<bool> altoContraste`; al arrancar, `AppServices.init()` llama a
  `preferencias.cargarAlmacen()`, que hidrata el notifier desde el disco **sin**
  perder los listeners del tema.
- La última subida confirmada **no** vive en `SharedPreferences`: es un dato por
  cuenta que persiste `FirestoreStrategy` en SQLite
  (`estado_sincronizacion`) y que `SyncManager` restaura al iniciar sesión o
  cambiar de cuenta. La clave global antigua se descarta al arrancar.

### 4.4 Cómo lo aplica `main.dart`

`NutriLaGuajiraApp` envuelve el `MaterialApp` en un
`ValueListenableBuilder<bool>` sobre `AppServices.preferencias.altoContraste`:

- activo → `theme: construirTemaAltoContraste()`;
- inactivo → `theme: construirTema(Brightness.light)`;
- `darkTheme: construirTema(Brightness.dark)` y `themeMode: ThemeMode.light`
  (la app se usa de día).

Por eso el cambio se ve al instante al mover el `Switch`, sin reiniciar, y se
mantiene al cerrar y reabrir la app.

### 4.5 Cómo se prueba

```bash
flutter test test/tema_alto_contraste_test.dart test/configuracion_screen_test.dart
```

- `test/tema_alto_contraste_test.dart`: fondo blanco y texto negro, escala 1.2x
  en negrita, botones por encima de 58 px, y que el tema normal conserve su
  comportamiento.
- `test/configuracion_screen_test.dart`: el interruptor arranca reflejando la
  preferencia guardada y persiste al encenderlo y apagarlo.
- `test/preferencias_app_test.dart`: persistencia y hydration de
  `PreferenciasApp`.

---

## 5. Descripción de las 4 pantallas clave

**No hay capturas de pantalla en este entregable.** No hay emulador ni
dispositivo Android disponible en este entorno, así que en lugar de imágenes se
documenta lo que el código pinta. Al final de la sección está el procedimiento
para tomarlas cuando haya un dispositivo.

Colores del semáforo (congelados en `lib/theme/semaforo.dart`, se usan en toda
la app): rojo `#B3261E`, amarillo `#F2A104`, verde `#1B6B32`; texto blanco sobre
rojo y verde, negro `#1A1A1A` sobre amarillo.

### 5.1 Dashboard (`HomeScreen` + `DashboardPromotor`)

Un `Scaffold` con AppBar `NutriLaGuajira` y una acción de `Cerrar sesión`. El
cuerpo es un `ListView` con `RefreshIndicator` (deslizar hacia abajo recarga los
agregados).

1. **Saludo** — `Hola, <nombre>` en `headlineSmall` w800; debajo
   `Panel del promotor · todo guardado en este teléfono` en gris de superficie.
2. **Aviso de error** (solo si falló alguna consulta) — tarjeta
   `errorContainer`: `No se pudieron leer los totales locales. Desliza hacia
   abajo para reintentar.`
3. **Tres tarjetas de resumen** — cada una con `CircleAvatar`, rótulo w700,
   detalle pequeño y número de 30 px w900 a la derecha. La de casos rojos pinta
   el número con `Semaforo.rojo`.
4. **`Nuevo Tamizaje`** — tarjeta llena en color primario, ícono
   `monitor_heart_outlined` de 42 px y chevron; es el elemento más prominente.
5. **`Rancherías con más riesgo`** — subtítulo
   `Ordenadas por casos rojos y amarillos registrados en este teléfono.`; una
   tarjeta con hasta 5 filas: nombre de la ranchería, `N rojos · M amarillos`,
   barra proporcional (`Expanded` con flex = rojos / amarillos / verdes usando
   `Semaforo.rojo/amarillo/verde`) y pie
   `N tamizajes · último dd/MM/yyyy`. Botón `Ver mapa completo`.
6. **`Sincronización`** — la tarjeta del módulo 8.
7. **Menú de módulos** — 8 `BotonMenu` (`Historial`, `Reportes`, `Alertas SMS`,
   `Bandeja de remisiones`, `Zonas en riesgo`, `Mapa de riesgo`,
   `Configuración`, `Acerca de`).
8. **Nota offline** — tarjeta con ícono `offline_bolt_outlined`: `SQLite es la
   fuente de verdad y funciona sin internet. …`

Estados:

- **Cargando:** los tres números se muestran como `—`; el termómetro dice
  `Cargando rancherías…`.
- **Vacío:** tarjetas en `0`; termómetro con `Aún no hay tamizajes por
  ranchería.`; tarjeta de sync con `Sin tamizajes registrados` /
  `Nunca se sincronizó`.
- **Error:** el aviso del punto 2, con el resto de la pantalla usable (no hay
  pantalla roja).

### 5.2 Gráfico de Evolución (`EvolucionNinoScreen`)

`Scaffold` con AppBar `Evolución del niño` y un `ListView` de 20 px de padding.

1. Nombre del niño (`titleLarge`).
2. `<edad> meses · <sexo>`.
3. `SegmentedButton` `Talla/Edad` | `Peso/Edad` | `Peso/Talla`.
4. Aviso (solo en Peso/Talla): `Sin curvas de referencia para Peso/Talla: la
   tabla local solo contiene Talla/Edad y Peso/Edad.`
5. Tarjeta con el gráfico: `LineChart` de 300 px, sin borde, con rejilla
   horizontal, eje Y rotulado `Talla (cm)`/`Peso (kg)` y eje X
   `Edad (meses)`/`Talla (cm)`. Los pasos de eje se calculan con valores
   "redondos" (0.5, 1, 2, 2.5, 3, 5, 10, 12, 15, 20, 25, 50) y hay margen del
   8 % del rango.
6. Leyenda: `P3` (línea morada `#6A1B9A` discontinua), `P50` (azul `#0D47A1`
   continua), `P97` (gris azulado `#455A64` discontinua) y `Tamizajes` (tres
   puntos rojo/amarillo/verde).
7. Pie de procedencia (ver 2.2).

Colores: la línea que une las evaluaciones del niño es neutra (`#37474F`, 2 px);
**los puntos de cada tamizaje se pintan con el color del semáforo de esa
evaluación** (`Semaforo.fondoDesdeClave(evaluacion.color)`), con radio 6 y borde
blanco de 2 px. Al tocar un punto, el globo muestra la serie y el valor
(`Tamizajes · 12 meses · 75.7 cm`).

Estados:

- **Cargando:** spinner centrado en un bloque de 280 px.
- **Error:** panel con ícono `error_outline`, título
  `No se pudo cargar la evolución` y el mensaje del error.
- **Vacío:** `Sin tamizajes para graficar` +
  `Registre un tamizaje y aquí aparecerá la evolución del niño frente a las
  curvas de referencia.`

### 5.3 Barra de Progreso (`TarjetaProgresoNutricional`)

Tarjeta dentro de la ficha del niño.

1. Encabezado con ícono `speed` y título `Progreso nutricional`.
2. Barra de 18 px de alto, esquinas redondeadas (radio 999), dividida en tres
   zonas con `Expanded(flex: 40 / 20 / 40)`: rojo de Z −4 a −2, amarillo de −2 a
   −1, verde de −1 a +1. El eje está fijado en `zBarraMinimo = -4.0` y
   `zBarraMaximo = 1.0`; fuera de rango el valor se **clampea** a los extremos.
3. Marcador circular de 28 px centrado sobre la posición del Z P/T
   (`posicionEnBarra`), con borde blanco de 3 px y sombra. En los extremos
   sobresale medio marcador (el `Stack` no recorta).
4. Fila inferior: `Z P/T: <z con 2 decimales>` y, a la derecha, la flecha de
   tendencia (`↗` verde, `→` gris `#6B7280`, `↘` rojo) con su texto
   `Mejorando`, `Estable` o `En riesgo`.

Cálculo: la tendencia compara el Z P/T de la última evaluación contra la
anterior con una tolerancia de **0,05 Z**; con una sola evaluación no se afirma
tendencia (`Registre otra medición para ver la tendencia.`) y con cero
evaluaciones el bloque entero es un panel vacío.

Colores: las zonas usan los colores congelados del semáforo; **el marcador toma
su color del Z P/T** (`Semaforo.fondoDesdeClave(zonaDesdeZ(z))`), no del color
persistido de la evaluación (ver limitación en 6.5).

Estados: vacío → `Sin evaluaciones registradas` +
`Registre un tamizaje para ver la barra de progreso y la tendencia del niño.`;
sin evaluación anterior → barra y marcador dibujados, con el texto de
"registre otra medición".

### 5.4 Mapa (`MapaRiesgoScreen` + `MapaLienzoRespaldo`)

`Scaffold` con AppBar `Mapa de riesgo` y un `ListView` de 16 px.

1. Tarjeta `Resumen del mapa`: filas `Rancherías`, `Con GPS`, `Casos rojos`,
   `Tamizajes`.
2. Aviso rojo (solo offline o si fallan las teselas):
   `Mapa no disponible sin conexión` / `Se muestra un lienzo simplificado con
   las rancherías guardadas en este teléfono.`
3. Marco redondeado de 320 px de alto que contiene:
   - **con red:** `FlutterMap` con teselas
     `https://tile.openstreetmap.org/{z}/{x}/{y}.png`, zoom inicial 11
     (3–18), `CameraFit.coordinates` con 48 px de padding si hay más de un
     punto, y un `Marker` de 44×44 por ranchería;
   - **sin red (o si una tesela falla):** el lienzo propio, que dibuja un fondo
     con rejilla y un círculo de 18 px de radio por ranchería en posición
     relativa a la caja geográfica de los puntos (norte arriba), con área táctil
     de 48 px.
4. Texto de ayuda: `Lienzo de respaldo: toca un círculo para ver el resumen de
   la comunidad.` o `Toca un marcador para ver el resumen de la comunidad.`
5. Tarjeta `Sin ubicación registrada` con las rancherías sin coordenadas: chip
   con el nombre de la ranchería (color según criticidad) y
   `N evaluados · M rojos`. El texto de la tarjeta aclara: `Estas rancherías se
   reportan, pero no se dibujan en el mapa porque no tienen GPS capturado.`

Colores de los puntos: rojo `#B3261E` si hay algún caso rojo, amarillo `#F2A104`
si hay amarillos y ningún rojo, verde `#1B6B32` si todo es normal
(`criticidadDe`, con precedencia rojo > amarillo > verde). El número de
evaluados va dentro del círculo con texto blanco (negro `#1A1A1A` sobre el
amarillo) y el círculo tiene borde blanco de 3 px.

Estados: cargando → spinner; error → panel `No se pudo leer el mapa`; sin datos
→ `Sin rancherías registradas` + `Registra un tamizaje para ver en el mapa las
rancherías con casos.`; sin GPS en ninguna ranchería →
`Ninguna ranchería tiene coordenadas GPS registradas, así que no hay puntos que
dibujar. El consolidado sigue abajo.` Nunca se lanza una excepción por falta de
red (SC.4).

### 5.5 Cómo capturar las capturas reales (cuando haya dispositivo)

1. Conectar un dispositivo o emulador: `flutter devices` para confirmar que
   aparece.
2. `flutter run` en ese dispositivo, ingresar y navegar a cada pantalla.
3. Capturar:
   - **Android:** `adb exec-out screencap -p > dashboard.png` (o el atajo del
     sistema: bajar la cortina → "Captura de pantalla").
   - **Alternativa de Flutter:** `flutter screenshot --out=mapa.png` (funciona
     con dispositivos conectados por `flutter run`/`flutter drive`).
4. Repetir para las 4 pantallas: dashboard, gráfico de evolución, ficha del niño
   (barra de progreso) y mapa —tomar dos del mapa: con red y en modo avión—.
5. Guardar las imágenes junto a este README y referenciarlas aquí. **Hoy no
   existen**: esta sección describe el código, no un dispositivo.

---

## 6. Limitaciones conocidas y pendientes

1. **Sin internacionalización ni wayuunaiki.** Todos los textos están escritos
   en español dentro del código; `main.dart` fija `locale: const Locale('es')`
   (con `supportedLocales: [es, en]`, pero sin conmutador). No hay archivos
   `.arb` ni traducciones: para publicar en wayuunaiki hay que extraer los
   literales primero.
2. **Contraste normativo con la Resolución 2465: pendiente.** El exceso de peso
   (`> +1`, `> +2`, `> +3`) no está implementado y hoy clasifica `VERDE`; la
   desnutrición aguda moderada y severa no se distinguen (ambas `ROJO`); Talla
   por Edad solo se calcula como dato informativo. Ver
   `../CONTRASTE_RESOLUCION_2465.md`. La app **no** puede presentarse como
   "clasificación antropométrica completa conforme a la Resolución 2465".
3. **Peso/Talla sin curvas de referencia en el gráfico.** La tabla
   `who_curvas_referencia` solo tiene `talla_edad` y `peso_edad`; el indicador
   Peso/Talla dibuja únicamente los puntos del niño.
4. **No existe panel central para fundaciones.** El dashboard es **local**: se
   arma con SQLite (`contarEvaluacionesDesde`, `contarCasosRojos`,
   `contarPendientes`, `ultimaEvaluacionFecha`, `resumenPorRancheria`). El
   agregado en la nube para donantes y ONG no está implementado y queda fuera
   del alcance de esta iteración.
5. **El marcador de la barra colorea por Z P/T, no por el color persistido de la
   evaluación.** En `lib/widgets/progreso_nutricional.dart` el color es
   `Semaforo.fondoDesdeClave(zonaDesdeZ(z))` sobre `ultima.zPesoTalla`, y la
   tendencia también compara solo `zPesoTalla`. Consecuencia real: un niño
   clasificado `ROJO` por MUAC `< 11,5 cm` o por edema, pero con Z P/T ≥ −1,
   verá el marcador **verde** en la barra aunque su chip en la cabecera de la
   ficha diga `ROJO` (ese chip sí usa `evaluacion.color`). Los cortes de la
   barra son los del motor: `-2,00` exacto es amarillo y `-1,00` exacto es
   verde.
6. **El mapa solo ubica rancherías con un caso ROJO geolocalizado.** Las
   coordenadas salen del último tamizaje `ROJO` de esa ranchería
   (`lat_critico`/`lng_critico` en `resumenPorRancheria`), no de un promedio ni
   del último tamizaje en general. Por eso una ranchería con solo casos
   amarillos o verdes aparece en la lista `Sin ubicación registrada` y no se
   dibuja.
7. **Las curvas de referencia tienen 10 puntos de control** (meses 0, 3, 6, 9,
   12, 18, 24, 36, 48, 60) unidos con suavizado, no una tabla mes a mes.
8. **El mapa real depende de la red.** OpenStreetMap requiere internet; sin red
   (o si una tesela falla) se usa el lienzo de respaldo. El círculo de respaldo
   es una posición relativa, no una proyección cartográfica.
9. **"Última subida confirmada" es por cuenta y ya no depende del dashboard.**
   `FirestoreStrategy` captura el UID al iniciar la subida y, solo cuando
   Firestore confirma escrituras reales, persiste el momento en
   `estado_sincronizacion` (SQLite). `SyncManager` lo relee al iniciar sesión,
   al cambiar de cuenta y tras cada intento. Una ejecución vacía, omitida o
   fallida conserva la fecha anterior; una confirmación parcial fecha los lotes
   realmente confirmados. Cubierto por `test/sincronizacion_autoria_test.dart`
   (escenarios E y F) y por la tarjeta en `test/home_screen_test.dart`.
10. **Dependencias del entorno de desarrollo.** `flutter analyze` reporta
    9 paquetes con versiones nuevas incompatibles con las restricciones
    actuales; no afecta la compilación ni las pruebas, pero conviene revisarlo
    antes de subir versiones.
