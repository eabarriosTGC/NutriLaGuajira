# Recuperación en teléfono nuevo y confianza en los datos

Spec para que el promotor retome su trabajo en otro teléfono y sepa qué pasó con sus datos.
Rama base: `integracion/v12-remisiones-jornada` (esquema local **v12**, 298 pruebas en verde).

## Specs

- **S1** — Con una cuenta Firebase y cero fichas locales, el Home ofrece recuperar el historial con la etiqueta exacta «Recuperar mis fichas de otro teléfono». Hoy la recuperación existe en `ConfiguracionScreen` (`configuracion_screen.dart:64`, clave `abrir-recuperar-historial`) y en Mi jornada (`jornada_screen.dart:114`), pero ningún punto de entrada está en la pantalla donde aterriza el promotor.
- **S2** — «Todo sincronizado» y «Nunca se subió desde esta cuenta» no pueden aparecer juntas. Hoy sí co-existen: `EstadoSync(enLinea: true, pendientes: 0, fichasHeredadas: 0, ultimaSubidaConfirmada: null)` produce el título `Todo sincronizado` (`tarjeta_estado_sync.dart:67`) y la fila `Nunca se subió desde esta cuenta` (`:114`). Ese estado deja al promotor sin saber si existe una copia remota.
- **S3** — La app distingue tres hechos y los muestra como tres estados distintos: **cero pendientes locales**, **lectura confirmada del servidor** y **sin conexión**. Hoy el recuadro no puede distinguirlos porque no recibe ninguna señal de lectura remota: `desdeServidor` existe solo en `ResultadoRecuperacionHistorial` (`recuperacion_historial_service.dart:120-141`) y nunca llega a `EstadoSync` (`sync_manager.dart:14-31`).
- **S4** — Prueba decisiva, con la **misma cuenta de Ana en dos instalaciones independientes**: registrar dos visitas sin señal en A, reconectar y confirmar la subida, recuperarlas en B y repetir la descarga. Resultado esperado en B: **un niño, dos visitas y cero duplicados**. Después, cerrar B y volver a abrirlo sin señal para comprobar que ambas visitas siguen disponibles.
- **S6** — Las tres puertas de recuperación (Inicio, Configuración y Mi jornada) publican el mismo resultado. Al volver al panel, el promotor ve «2 visitas recuperadas en este teléfono» sin importar por cuál entró.
- **S7** — Una consulta vacía **confirmada por el servidor** se distingue de un intento que **falló por falta de red**. Hoy ambas pueden terminar en el mismo estado visible.
- **S8** — Si la cuenta cambia mientras termina una descarga, el panel conserva el estado de la cuenta nueva. Si Luis inicia sesión mientras termina la descarga de Ana, el panel de Luis no muestra ni el mensaje ni la lectura de Ana.
- **S5** — El estado «sin conexión» refleja un fallo real de red. Hoy los caminos de fallo de red en `sync_manager.dart:200-207` nunca ponen `enLinea` en `false`, así que un intento fallido puede seguir mostrando el estado en línea.

## Tasks

| ID | Spec | Ruta | Commit |
|---|---|---|---|
| T1 | S3, S5 | worker: modelo `EstadoSync` + `SyncManager` | pendiente |
| T2 | S1 | worker: `home_screen.dart` | pendiente |
| T3 | S2, S3 | worker: `tarjeta_estado_sync.dart` | pendiente |
| T4 | S2, S3 | worker: pruebas que fijan la combinación anterior | pendiente |
| T5 | S4 | inline + emuladores: recorrido de dos teléfonos | pendiente |
| T6 | S6, S7 | worker: publicar el resultado desde la pantalla de recuperación | pendiente |
| T7 | S8 | worker: guardia de cuenta en mensaje y lectura | pendiente |
| T8 | S6 | worker: retirar `_RecuperacionObservada` del inicio | pendiente |

Pruebas que fijan deliberadamente el comportamiento a cambiar y deben reabrirse:
`test/tarjeta_estado_sync_test.dart:95` («sin sincronización registrada lo dice explícitamente») y
`test/home_screen_test.dart:404-410` («sin subida confirmada lo dice explícitamente»), más las
aserciones de `Todo sincronizado` en `tarjeta_estado_sync_test.dart:76` y `home_screen_test.dart:335`.

## Log

**L1 — pedido original del usuario, literal:**

> Andrés, para el piloto en La Guajira yo priorizaría tres cosas: **que el promotor pueda retomar su trabajo si cambia de teléfono, que sepa qué pasó con cada remisión y que la universidad pueda validar si la herramienta funciona en campo**. Ya tienes una base para las tres.
>
> | Prioridad | Qué falta trabajar | Cómo sabrás que está listo |
> |---|---|---|
> | **1. Recuperar el historial en un teléfono nuevo** | La descarga ya existe, pero está escondida en Configuración. Cuando una cuenta Firebase entra y tiene cero fichas locales, mostrar **«Recuperar mis fichas de otro teléfono»**. También aclarar el mensaje de tu captura: «Todo sincronizado» junto a «Nunca se subió desde esta cuenta» deja al promotor sin saber si existe una copia remota. | Con dos teléfonos, Ana sube dos visitas en el primero y las recupera en el segundo desde el inicio. La app distingue **cero pendientes locales**, **lectura confirmada del servidor** y **sin conexión**. |
> | **2. Verificar las correcciones en Android** | Repetir sobre la rama actual las pruebas de alto contraste, ingreso en frío sin señal y remisión con el servidor REST original. Las 40 capturas corresponden a una versión anterior a esos ajustes y al rediseño. | Puedes cerrar la app, abrirla sin señal con la cuenta previamente validada, consultar una ficha y guardar otra visita. El alto contraste conserva la pantalla y la remisión completa el recorrido entre dos dispositivos. |
> | **3. Validar el tamizaje con Uniguajira** | Revisar con un docente de Nutrición o Enfermería los indicadores, las referencias, los casos límite y cómo se explican las alertas. Dos pendientes concretos son la referencia gráfica de Peso/Talla y el formulario que exige MUAC incluso cuando después lo muestra como «no evaluado». | El equipo académico acuerda casos de prueba con resultados esperados y deja documentado qué usos de la app están validados para el piloto. |
> | **4. Dar seguimiento después de «Recibida»** | Hoy Ana puede saber que Luis recibió una remisión. Falta acordar con la brigada o la IPS qué ocurre después, quién tiene responsabilidad y cuándo toca volver a contactar a la familia. | Para cada caso de prueba, el equipo puede responder **quién lo tiene, cuál es la próxima acción y cuándo está prevista**, incluso si la visita se registra sin señal. |
> | **5. Medir si ahorra trabajo frente al papel** | Con tu profesor, probar el mismo caso ficticio en ambos medios: buscar la ficha, registrar una segunda visita y dejar una remisión lista. Medir minutos, datos escritos dos veces y pasos que requieren ayuda. | Puedes explicar a Uniguajira **en qué paso se ganó tiempo, cuánto y dónde la app todavía estorba**. Esa evidencia también sirve como punto de partida para futuras investigaciones. |
>
> **Sobre la identidad guajira**, el siguiente paso visual sería llevar el diseño de los botones a la **ficha del niño y al resumen de jornada**. Son dos pantallas donde el promotor toma decisiones. Antes de extenderlo a toda la app, probaría los botones actuales con promotores y mediadores de la zona: pedirles que encuentren una ficha, registren una visita y revisen una remisión, sin indicarles dónde tocar. Ahí vas a descubrir tanto qué etiquetas se entienden como qué elementos sienten propios.
>
> **Mi elección para la siguiente entrega sería “cambio de teléfono y confianza en los datos”.** Tú mismo encontraste el problema usando la app de manera natural. Resolverlo daría una demostración concreta para tu profesor: registrar una visita sin señal, sincronizarla y recuperarla en otro teléfono sin volver a escribirla.

**L2 — decisión del usuario sobre el orden de trabajo:** integrar primero las ramas en `main`, y después ejecutar la prioridad 1.

**L3 — evidencia de la integración (2026-12-06).** `main` es ancestro de ambas ramas; la divergencia real es **6 contra 6** sobre el punto de división `16dd8c1`. `git merge-tree --write-tree` no reportó conflictos: `versionEsquema = 10` ya venía de los 24 commits compartidos, así que solo la línea de remisiones subió la constante a 12. El árbol integrado queda en **v12** con los bloques `oldVersion < 11` y `oldVersion < 12`. Verificación: `flutter analyze` limpio y **298/298** pruebas en verde.

**L4 — evidencia de formateo.** `dart format --output=none --set-exit-if-changed lib test tool` salía con código 1 por tres archivos de la línea de jornada (`evaluacion_reporte.dart` de `d01cc65`, `nino_detalle_screen_test.dart` de `1f4caa5`, `sincronizacion_autoria_test.dart` de `6b9a97f`). Corregido antes de cualquier merge a `main`.

**L5 — hallazgo que amplía el alcance de S3.** El recuadro no puede distinguir los tres hechos de S3 porque no recibe señal de lectura remota. Es un cambio de modelo, no de copy. Además `enLinea` nunca pasa a `false` en los caminos de fallo de red (`sync_manager.dart:200-207`), y `ConectividadPlus` reporta estado de radio, no alcance real de Internet (`conectividad_service.dart:6-9`).

**L6 — forma de entrega de la integración.** La rama `integracion/v12-remisiones-jornada` acumula ~24.700 líneas en 37 commits medidos contra `origin/main`, pero ese número **no es trabajo nuevo**: son los 24 commits compartidos más los 6 de cada rama, que ya estaban publicados en `origin`. La unidad revisable de la integración es el commit de merge `a4f94b9` con delta cero (no hubo conflictos), no el rango completo. El delta que sí hay que revisar es el de 6 contra 6 entre `feat/jornada-offline` y `feat/ui-offline-8-modulos`. Los cortes propios de esta sesión son `f283d13` (formato) y `6a39d51` (este documento).

**L7 — implementación de T1-T4 y verificación independiente (2026-12-06).**

- *S3/S5 — modelo:* nuevo `enum LecturaRemota { sinLectura, noConfirmada, confirmada }` y campo `EstadoSync.lecturaRemota`, porque un `bool` no distingue «nunca se habló con la nube» de «el servidor respondió y no había nada nuevo». `SyncManager.registrarLecturaRemota({autorUid, confirmada})` ignora a otra cuenta; `cambiarCuenta` lo reinicia y `refrescar` lo conserva. S5: los caminos de fallo ahora apagan `enLinea` (fallo de Firestore ⇒ `false`; ejecución omitida ⇒ se consulta `hayRed()`; excepción inesperada ⇒ `false`).
- *S2/S3 — tarjeta:* el orden ahora es sincronizando → con pendientes → **sin red** → lectura confirmada con subida → lectura confirmada sin subida → lectura no confirmada → sin lectura remota. «Sin conexión» se evalúa antes que cualquier afirmación sobre la cuenta, lo que corrige el defecto de orden que tenía la rama heredadas antes que el offline. «Todo sincronizado» exige lectura confirmada **y** subida propia. El doc-comment enumera los 7 estados reales.
- *S1 — inicio:* `HomeScreen` suma `repo.contarNinos()` al lote paralelo y, con `Sesion.esFirebase` + carga sin error + cero fichas locales, muestra un `BotonMenu` con la etiqueta literal «Recuperar mis fichas de otro teléfono» (clave `recuperar-fichas-otro-telefono`).
- *Verificación:* `flutter analyze` limpio · `dart format --set-exit-if-changed` código 0 · `flutter test` **313/313** (base 298, +15). Confirmado en segunda corrida independiente, no solo en el reporte del ejecutor.
- *Corrección al reporte del ejecutor:* declaró que `_RecuperacionObservada` «duplica el guard `_enCurso`»; en realidad **extiende** `RecuperacionHistorialService` y llama a `super.recuperar`, así que el guard se hereda por instancia. El riesgo real es menor: dos instancias del servicio existen en la app, pero no se ejecutan de forma concurrente desde la navegación disponible.

**L8 — límites conocidos de esta entrega.**

1. `lecturaRemota` vive **solo en memoria**. Al cerrar y reabrir la app vuelve a `sinLectura` y la tarjeta cae en «Sin pendientes de tu cuenta». Es honesto (en frío no se ha leído), pero asimétrico frente a `ultimaSubidaConfirmada`, que sí se persiste por cuenta.
2. **S3 se cumple por la vía del inicio, no por todas.** La recuperación abierta desde Configuración o Mi jornada no publica la lectura, porque esas pantallas quedaron fuera de la superficie autorizada de esta tarea. Queda `sinLectura`.
3. **Copy nuevo por validar** con el usuario y con el equipo académico: «Lectura del servidor confirmada», «El servidor no confirmó la última lectura» y «Sin pendientes de tu cuenta» son texto propuesto, no acordado.
4. **S4 sigue sin ejecutar.** El criterio de aceptación de dos teléfonos (Ana sube dos visitas en el primero y las recupera en el segundo) no se corrió: requiere emuladores con las cuentas Ana y Luis. Nada de esta entrega afirma que ese recorrido funcione en dispositivo.

**L9 — requisito nuevo del usuario, literal (unificación de las tres entradas):**

> El siguiente cambio que haría es unificar las tres entradas de recuperación. Si Ana recupera dos visitas desde Inicio, Configuración o Mi jornada, al volver al panel debería ver el mismo resultado: «2 visitas recuperadas en este teléfono». Si el servidor confirma una consulta vacía, debe distinguirse de un intento que falló por falta de red. Y si Luis inicia sesión mientras termina la descarga de Ana, su panel debe conservar el estado de Luis.
>
> La prueba decisiva para el profesor es usar la misma cuenta de Ana en dos instalaciones independientes: registrar dos visitas sin señal en A, reconectar y confirmar la subida, recuperarlas en B y repetir la descarga. El resultado esperado en B es un niño, dos visitas y cero duplicados. Después, cerrar B y volver a abrirlo sin señal para comprobar que ambas visitas siguen disponibles. Esa corrida sigue pendiente. La persistencia de la fecha de recuperación y la validación de los textos con Uniguajira pueden avanzar por separado.

**L10 — decisión de arquitectura para S6.** El límite conocido n.º 2 de L8 (S3 solo por la vía del inicio) se cierra publicando el resultado en un **único punto de paso**: `RecuperarHistorialScreen`, por donde entran las tres puertas. Eso además permite retirar `_RecuperacionObservada` del inicio, que existía solo para esquivar ese problema, y elimina la segunda instancia del servicio. Publicar desde cada pantalla de origen habría triplicado la lógica y dejado el mismo hueco para la próxima puerta que se agregue.

**L11 — publicación.** La rama `integracion/v12-remisiones-jornada` quedó publicada en `origin` en el commit `be64fd6`, que es exactamente el verificado con 313/313. `main` quedó intacta. El merge a `main` sigue sin ejecutarse.

**L12 — T6-T8 implementados y verificados (2026-12-06).**

- *S6:* la publicación vive en `RecuperarHistorialScreen` como único punto de paso. `mensajeRecuperacion(resultado)` produce «2 visitas recuperadas en este teléfono» y maneja singular, el caso de fichas sin visitas nuevas y el prefijo «Recuperación parcial: ».
- *S7:* el orden es conteos → fallo no confirmado → vacío confirmado. Lectura confirmada sin registros dice «El servidor respondió y no hay registros nuevos para esta cuenta»; un intento no confirmado dice «No se confirmó la lectura del servidor: revisa la conexión y reintenta.»
- *S8:* `registrarLecturaRemota` acepta `mensaje` y lo aplica **después** de `if (autorUid != _autorUid) return;`, así que la misma guardia protege lectura y mensaje. La pantalla además no publica si `Sesion.uid` cambió durante la descarga.
- *T8:* se retiró `_RecuperacionObservada` junto con `_abrirRecuperacion` y `_registrarLecturaRecuperada`. Queda **una sola** instancia del servicio (`app_services.dart:77`); verificado por grep.
- *Verificación:* `flutter analyze` limpio · `dart format` código 0 · `flutter test` **331/331** (base 313, +18, ninguna prueba eliminada). El primer corte se verificó aislado con stash: 38/38.
- *Límite de la prueba de puertas:* las pruebas de Configuración y Mi jornada **no pueden inyectar dobles** a través de esas pantallas, así que cada una verifica en dos partes —que la puerta empuja `RecuperarHistorialScreen` sin cablear nada propio, y que esa pantalla publica el literal exacto con dobles—. La composición completa puerta→pantalla→panel solo se cubre de punta a punta en la puerta del inicio. **No es una prueba de punta a punta para las tres puertas.**
- *Copy propuesto, pendiente de Uniguajira:* «1 visita recuperada en este teléfono», «N fichas recuperadas en este teléfono», «El servidor respondió y no hay registros nuevos para esta cuenta», «No se confirmó la lectura del servidor: revisa la conexión y reintenta.», «Recuperación parcial: ».
- *Limitación nueva:* `EstadoSync.mensaje` es un único campo y no se persiste; una sincronización posterior lo reemplaza por `resultado.detalle`.
