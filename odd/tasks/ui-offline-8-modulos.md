# UI/UX offline — 8 módulos (gráficos, mapa, dashboard, temas)

App: `entrega_avance1_nutrilaguajira/nutrilaguajira` (Flutter 3.47.9 / Dart 3.13.7).
Rama: `feat/ui-offline-8-modulos`. Fuente de verdad de la UI: **solo SQLite**.

## Specs

S1 — Módulo 1, Curvas OMS.
S1.1 "Agrega la dependencia `fl_chart` en `pubspec.yaml`."
S1.2 "Crea una pantalla llamada `EvolucionNinoScreen` accesible desde la ficha del niño."
S1.3 "Implementa un `LineChart` que muestre la evolución del niño (puntos de Peso/Talla, Talla/Edad o Peso/Edad) superpuesta sobre curvas de referencia."
S1.4 — *reescrita en L7*: la curva ya **no** es DEMO. Las curvas P3/P50/P97 viven en la tabla local `who_curvas_referencia`, sembradas desde `curvasReferenciaOms` en `db_nutrilaguajira.dart`, derivadas de los CSV oficiales `assets/who_referencia_pt.csv` y `assets/who_referencia_edad.csv` (generados desde los 10 .xlsx de los WHO Child Growth Standards 2006 por `tool/generar_referencias_who.py`). El gráfico debe consumirlas con `Repositorio.curvasReferencia(indice:, sexo:)` y documentar su procedencia real y cómo regenerarlas. Requisito original conservado en espíritu: procedencia documentada y enlace al mecanismo de actualización de la tabla.
S1.5 "Eje X: Edad en meses. Eje Y: Peso (kg) o Talla (cm)."
S1.6 "Muestra los puntos del niño con colores según el semáforo de esa evaluación."

S2 — Módulo 2, Barra de progreso y tendencia.
S2.1 "En la ficha/detalle del niño, agrega un widget visual de "Progreso Nutricional"."
S2.2 "Diseña una barra horizontal segmentada con tres zonas: Rojo (izquierda), Amarillo (centro), Verde (derecha)."
S2.3 "Coloca un indicador (marcador) que represente la posición actual del niño según su último Z-score P/T."
S2.4 "Añade una flecha de tendencia al lado del marcador" con "↗ (Verde) si el Z-score actual es mayor que el anterior", "→ (Gris) si es igual o la diferencia es muy pequeña", "↘ (Rojo) si el Z-score actual es menor que el anterior".
S2.5 "Muestra un texto corto: "Mejorando", "Estable" o "En riesgo"."

S3 — Módulo 3, Timeline.
S3.1 "En la ficha del niño, agrega una vista de "Línea de Tiempo" (vertical)."
S3.2 "Lista cronológicamente (del más reciente al más antiguo) los eventos: evaluaciones registradas, alertas SMS enviadas y cambios de estado (si los hay)."
S3.3 "Cada ítem debe mostrar: fecha, tipo de evento (ícono), color del semáforo (si aplica) y una nota breve (ej. "Tamizaje: Peso 7.2kg, Z: -2.5")."

S4 — Módulo 4, Mapa offline.
S4.1 "Agrega las dependencias `flutter_map` y `latlong2`."
S4.2 "Crea una pantalla `MapaRiesgoScreen` accesible desde el menú principal."
S4.3 "Usa `flutter_map` con teselas de OpenStreetMap (o un lienzo simplificado si no hay conexión)."
S4.4 "Para entornos offline, configura un `TileProvider` que use caché o, como fallback para el demo, dibuja un lienzo con círculos posicionados relativamente."
S4.5 "Agrupa las evaluaciones por `comunidad` (ranchería) usando consultas SQL locales."
S4.6 "Muestra marcadores en las coordenadas GPS capturadas" con color según criticidad: "Rojo: Hay casos de desnutrición aguda severa/moderada.", "Amarillo: Hay casos en riesgo.", "Verde: Todo normal."
S4.7 "Al tocar un marcador, muestra un resumen: Nombre de la comunidad, número de niños evaluados, número de casos rojos."

S5 — Módulo 5, Dashboard de inicio.
S5.1 "Rediseña la pantalla principal (Home) para que sea un dashboard visual en lugar de un menú simple."
S5.2 "Debe mostrar: 1. Un saludo y el nombre del promotor. 2. Tarjetas de resumen: "Tamizajes esta semana", "Casos Rojos detectados", "Alertas pendientes por sincronizar". 3. Un acceso rápido a "Nuevo Tamizaje". 4. Un mini-mapa o termómetro de las rancherías con más riesgo (usando los datos del Módulo 4). 5. La tarjeta de estado de sincronización enriquecida (ver Módulo 8)."

S6 — Módulo 6, Alto contraste.
S6.1 "Implementa un sistema de temas en Flutter (`ThemeData`)."
S6.2 "Crea un tema "Alto Contraste" con: fondo blanco puro, texto negro de alto peso, tipografía más grande (escala 1.2x) y botones grandes."
S6.3 "Agrega un interruptor (Switch) en la pantalla de configuración o en el menú lateral para activar/desactivar este modo."
S6.4 "Guarda la preferencia del usuario en `SharedPreferences`."

S7 — Módulo 7, Semáforo con pictogramas.
S7.1 "Actualiza el widget del semáforo nutricional para incluir: Un ícono grande representativo: ✅ (Verde), ⚠️ (Amarillo), 🚨 (Rojo)."
S7.2 "Un texto claro debajo del estado: "Crecimiento adecuado", "En riesgo, vigilar de cerca", "Requiere atención urgente"."
S7.3 "Asegúrate de que estos textos sean legibles incluso en condiciones de mucha luz solar (usar negrita)."

S8 — Módulo 8, Tarjeta de estado enriquecida.
S8.1 "Indicador visual de "Todo sincronizado" (nube con check) vs "Datos solo en este teléfono" (nube con línea tachada)."
S8.2 "Número de registros pendientes por subir."
S8.3 "Fecha y hora del último tamizaje registrado."
S8.4 "Última fecha de sincronización exitosa con Firestore."

SC — Restricciones técnicas (todas obligatorias).
SC.1 "NO reemplaces la lógica de cálculo del Z-score; solo úsala para alimentar los gráficos."
SC.2 "NO consultes Firestore para poblar los gráficos o el mapa. Usa SOLO SQLite."
SC.3 "Asegúrate de que todas las consultas SQL nuevas (agrupaciones por comunidad, historial) sean eficientes para no afectar el rendimiento en dispositivos de gama baja."
SC.4 "Si usas `flutter_map` y no hay internet, la app no debe crashear. Debe mostrar un mensaje de "Mapa no disponible sin conexión" o usar un lienzo básico de respaldo."
SC.5 "Si alguna dependencia falla al compilar en tu entorno, déjala comentada en `pubspec.yaml` y explica en el README cómo instalarla manualmente."
SC.6 "Prioriza que la app siga funcionando offline."

SE — Entregables.
SE.1 "Código actualizado y compilable."
SE.2 "`pubspec.yaml` actualizado con las nuevas dependencias."
SE.3 "Un archivo `README_UI.md` que explique: Cómo probar cada nuevo módulo. Cómo ~~reemplazar la curva DEMO de la OMS por la real~~ **regenerar las curvas OMS oficiales** (ver S1.4). Cómo funciona el modo de alto contraste."
SE.4 "Capturas de pantalla (o descripción detallada) de cómo se ven el Dashboard, el Gráfico de Evolución, la Barra de Progreso y el Mapa."

## Tasks

| ID | Specs | Route | Commit |
|----|-------|-------|--------|
| T1 | S6, S7 | writer | `feat(ui): tema de alto contraste persistente y semáforo con pictogramas` |
| T2 | S2 | writer | `feat(ui): barra de progreso nutricional con tendencia` |
| T3 | S5 | writer | `feat(ui): dashboard del promotor en la pantalla de inicio` |
| T4 | S1 | writer | `feat(ui): grafico de evolucion con curvas OMS demo` |
| T5 | S4 | writer | `feat(ui): mapa offline de riesgo por rancheria` |
| T6 | S3, S8 | writer | `feat(ui): linea de tiempo del nino y tarjeta de estado enriquecida` |
| T7 | SE.1-SE.4 | parent | `docs(ui): README_UI con pruebas, curva OMS real y alto contraste` |

## Log

L1: "Actúa como un desarrollador experto en Flutter, especializado en UI/UX para aplicaciones de salud en entornos rurales y con arquitecturas Offline-First. Trabaja directamente sobre el repositorio actual "NutriLaGuajira" (https://github.com/eabarriosTGC/NutriLaGuajira). CONTEXTO ACTUAL - La app ya cuenta con: SQLite local (sqflite), cálculo de Z-score P/T, T/E y P/E, semáforo nutricional, Firebase Auth + Firestore (sincronización offline), captura GPS, generación de reportes CSV/PDF y alertas SMS. - La fuente de verdad para la UI SIEMPRE debe ser SQLite. No consultes Firestore para renderizar gráficos o mapas; usa los datos locales. - El objetivo de esta iteración es enriquecer la experiencia visual y de usuario (UX/UI) para diferenciar la app, sin romper la lógica offline existente. [Módulos 1-8 y restricciones técnicas detallados en S1-S8 y SC]"

L3: INCIDENTE — escritor concurrente. Durante T0 apareció en el working tree un refactor ajeno y sin commitear: `assets/who_referencia_demo.csv` y `who_edad_demo.csv` borrados, `who_referencia_pt.csv` + `who_referencia_edad.csv` + `tool/generar_referencias_who.py` nuevos, `nutricion_service.dart` reescrito a LMS real (L/M/S con split longitud/talla), `referencia_who.dart` con `l/m/s`, `versionEsquema` a 7. Causa confirmada: agente `opencode` (PID 36815) trabajando en el mismo árbol (proceso `flutter build bundle` visto en vivo). No es obra de ningún worker de esta sesión.

Consecuencias registradas:
- Los archivos afectados se solapan con T0: `db_nutrilaguajira.dart`, `repositorio.dart`, `app_services.dart`, `main.dart`, `tema.dart`, `seleccion_nino_screen.dart`, `detalle_evaluacion_screen.dart`.
- Sobre `db_nutrilaguajira.dart` conviven ambos cambios: el bloque `oldVersion < 6` (curvas DEMO, T0/S1.4) y el `oldVersion < 7` (ajeno). Los artefactos de T0 sobrevivieron intactos y el árbol compila: `flutter analyze` = 0 issues, `flutter test` = 126 verdes.
- Queda anulado el supuesto de línea base "árbol limpio" de L2 y no se puede commitear T0 aislado: el mismo archivo contiene ambos trabajos.

Decisión del humano (L4): esperar a que `opencode` cierre su refactor y continuar T1..T7 sobre su base. Hasta entonces no se escribe en el proyecto.

L5: Orientación estratégica recibida (guardada en `ESTRATEGIA_ARTICULACION.md`). Reencuadra el producto como **herramienta de articulación intersectorial**, no como "app para promotores", con cuatro actores: Uniguajira (validación clínica/cultural/metodológica + marco Res. 2465/2016 y Res. 115/2026), enfermería y brigadas (usuario operativo; ya usan semáforo y MUAC), fundaciones/ONG (financiación, escala, panel central) y el equipo de desarrollo (soporte). Riesgo del ecosistema: el INS ya opera **Nutrisalud** en wayuunaiki y español → posicionamiento complementario, no competidor, y mapeo de interoperabilidad antes de escalar.

Efecto sobre este documento: **no cambia el alcance de T1..T7**, pero fija el criterio de aceptación institucional y agrega dos hechos relevantes:
- La curva DEMO de S1.4 es apta para demo y **no** para piloto con estudiantes de Uniguajira: la curva oficial es bloqueante para validación académica.
- El "panel central de fundación" NO es el dashboard de S5. S5 es local (SQLite); el agregado para donantes vive en Firestore y queda fuera de alcance.

Brechas registradas y **NO autoradas** (no entran en T1..T7): wayuunaiki/i18n, panel central en la nube, formato de export compatible con Nutrisalud, verificación normativa de los cortes (Z −3/−2/−1 y MUAC 11.5/12.5) y gobierno del dato en comunidades Wayuu.

Riesgo del ecosistema: ~~el INS ya opera **Nutrisalud** en wayuunaiki y español~~ **RETIRADO, ver L6**. Lo verificado es SIVIGILA (ficha INS 113), SISVAN y la red comunitaria VBC/REVCOM.

L6: CORRECCIÓN DE HECHO. La afirmación de L5 sobre una app del INS llamada "Nutrisalud" en La Guajira es **falsa** y se retira. El humano la rectificó y la verificación independiente lo confirma: no hay evidencia de tal app. `ESTRATEGIA_ARTICULACION.md` fue reescrito en §4, §6 y §7-§8 con fuentes primarias.

Ecosistema real verificado: **SIVIGILA** (notificación de desnutrición aguda moderada/severa en 0-59 meses, ficha código INS 113, protocolo v8 2024), **SISVAN** (indicadores agregados sobre patrones OMS 2006), **VBC/REVCOM** (Red "Sin Fronteras" Maicao y REVCOM con ~150 promotores del Hospital de Nazaret en Macuira; INS + OIM + Secretaría de Salud Departamental + AECID; convenio INS-Gobernación), **Res. 2465/2016** (adopta indicadores, patrones y puntos de corte OMS 2006/2007) y **Res. 115/2026** (manejo y seguimiento 0-59 meses).

Efecto sobre el alcance: **ninguno sobre T1..T7**. Pero refuerza dos cosas:
- La curva oficial (S1.4) sigue siendo bloqueante, ahora con fuente concreta: anexo de patrones de la Res. 2465/2016, gráficas de crecimiento del Minsalud y el generador de curvas de UNICEF Colombia. La DEMO se queda como tal.
- Cambia el destino de interoperabilidad: no "Nutrisalud" sino **SIVIGILA/SISVAN**, con la ficha INS 113 como referencia de campos. Sigue fuera de alcance.

L7: opencode terminó y verificó el humano: "Descargué e integré las tablas oficiales, no solo las dejé en una carpeta: la app ya calcula con ellas." Integró **mi** tabla `who_curvas_referencia` en vez de descartarla: `curvasReferenciaDemo`/`seedCurvasDemo` pasaron a ser `curvasReferenciaOms`/`seedCurvasOms` con percentiles derivados de los CSV oficiales. Conservó el DDL, el índice `idx_curva_lookup`, el bloque `oldVersion < 6`, `Repositorio.curvasReferencia` y todos los artefactos de T0. Esquema final v7.

Cierre del incidente (T9): árbol estable, todos mis artefactos de T0 presentes, `flutter analyze` = 0 issues y `flutter test` = 139/139 (verificado por el padre, no solo reportado por el otro agente).

Consecuencia: **S1.4 queda satisfecho con curvas reales** y T4 pasa de "dibujar una DEMO" a "dibujar las curvas oficiales que ya existen". Se reescribió S1.4 y la parte correspondiente de SE.3.

Fuera de alcance, decidido por el humano y **no autorado a esta sesión**: lo que opencode propuso como siguiente paso (clasificar exceso de peso >+1/>+2/>+3, subcategoría moderada/severa, bandera T/E, nombres oficiales en reportes/PDF). No entra en T1..T7.

L8: CIERRE. Los 7 slices están commiteados en `feat/ui-offline-8-modulos`:
- T1 S6+S7 → `eb31eb1`
- T2 S2 → `4331715`
- T4 S1 → `8d1bdcc`
- T5 S4 → `8050566`
- T6 S3+S8 → `f6ef4ba`
- T3 S5 → `a2c524f`
- T7 SE.3+SE.4 → último commit de docs
- Base consolidada (opencode + fundación) → `4f6e1db`

Límite de slice: `4f6e1db` tiene ~4576 líneas porque consolida dos flujos ya existentes que no se podían separar sin cirugía. Del resto, cada commit es una unidad de conducta revisable por separado; el total acumulado supera el umbral de ~400 líneas por slice, así que **la forma de entrega al publicar queda a decisión del humano** (PR único, PRs encadenados, o revisión por commit).

Verificación final: `flutter analyze` = 0 issues; `flutter test` = 223/223, con corridas repetidas para descartar flakiness. Congelados intactos: `nutricion_service.dart`, `semaforo.dart`, `componentes.dart`, `test/resolucion_2465_test.dart`.

Defecto propio encontrado y corregido durante T7: S8.4 no se cumplía de punta a punta. `PreferenciasApp.registrarSincronizacion` existía pero **nadie la llamaba desde `lib/`**, así que "Última sincronización" se perdía al cerrar la app. Se cableó en `HomeScreen._alCambiarSync` (volcado best-effort al notifier) con dos tests en `test/home_screen_test.dart`. Limitación residual declarada: si la sincronización ocurre con el dashboard desmontado, el volcado no se ejecuta; moverlo al `SyncManager` lo cerraría y no está hecho.

Hallazgo ajeno, NO corregido y fuera de alcance: `tool/generar_referencias_who.py` define `escribir_curvas()` (línea 176) pero `main()` nunca la llama, así que regenerar los CSV no regenera la constante Dart `curvasReferenciaOms`. Queda documentado en `README_UI.md` §3.2 como limitación. Si se toca, es trabajo sobre el generador, no sobre la UI.

L2: Exploración (handoff del explorador, path:line). Hallazgos que gobiernan las Tasks:
- No existe pantalla de detalle del niño. `Repositorio.ninoPorId` y `historial(ninoId:)` no tienen consumidores. Hay que crear `NinoDetalleScreen`.
- `EstadoSync.ultimaSincronizacion` es solo memoria (`sync_manager.dart:141-143`); no persiste. El último tamizaje no existe como atributo: requiere SQL nuevo.
- `SharedPreferences` solo se usa en `firebase_auth_service.dart`; no hay persistencia de tema.
- Inyección de dependencias por singletons estáticos `AppServices` + convención de testeo: parámetro opcional de constructor (`HistorialScreen({super.key, this.repo})`).
- Congelados (no modificar): `nutricion_service.dart` entero; colores de `semaforo.dart`.
- Esquema v5; migraciones por cadena `if (oldVersion < N)` en `_onUpgrade` misma tabla DDL compartida `static const`.
- Nota: `FLUTTER_ROOT` roto en el repo de Flutter global (`git fetch --tags` fatal), pero `flutter --version`, `pub get` y `pub add --dry-run` funcionan. `fl_chart 1.3.2`, `flutter_map 8.3.2`, `latlong2 0.10.1` resuelven sin conflicto.
