# Capturas reales — NutriLaGuajira

Fecha de captura: **30/11/2026**  
Equipo: Windows 11, PowerShell 5.1, Flutter **3.47.7** (Dart 3.13.5), Android SDK 36.1.0.  
El proyecto declara `sdk: ^3.13.5`; las pruebas del repositorio se reportaron con Flutter 3.47.9, pero en este PC la versión realmente instalada es **3.47.7**. La compilación y la app funcionaron con esa versión.

## Repositorio y SHA

- Remoto: `https://github.com/eabarriosTGC/NutriLaGuajira.git`
- Rama: `feat/api-rest-remisiones`
- SHA final de la rama: **`2463ae23614bb46289dbd8972e494b9045b7f918`** (`test(api): preparar cuentas Ana y Luis en emuladores locales`)
- Las capturas **01–07** se tomaron con el commit padre **`d70fd4f90e32b729236f50f4fa2398379aad6ac0`**. Entre `d70fd4f` y `2463ae2` el único cambio es `api-remisiones/crear-cuentas-demo.mjs`; no cambia código de la app Flutter.
- Las capturas **08–10** se tomaron ya en **`2463ae2`**.
- No se hizo commit, push, PR ni despliegue.

## Emulador Android

- AVD: **`NutriLaGuajiraDebug`** (perfil `pixel_7`, imagen Google APIs Play Store, x86_64, 4 GB RAM).
- Serial usado en todos los comandos: **`emulator-5554`**.
- Android reportado: **16 / API 36.1**; modelo `sdk_gphone64_x86_64`.
- Pantalla nativa: **1080 × 2400 px**, densidad 420 dpi, orientación vertical.
- Se limpió únicamente la instalación previa de NutriLaGuajira en este AVD dedicado (`pm clear`); no se tocaron otros AVD.

## Compilación y datos

- `flutter pub get`: correcto.
- Build usada para 01–07: `flutter run -d emulator-5554` desde el clon, APK debug del clon.
- Build usada para 08–10: `flutter build apk --debug --target lib/main_emulador.dart` (arranque **local** que reutiliza la configuración de emuladores de `integration_test/firebase_emulador_test.dart`). Se conservó en `soporte/main_emulador.dart`.
- Para 08–10 se ajustó localmente `android/app/google-services.json` al `project_id` **`demo-nutrilaguajira`** porque el SDK nativo tomaba el proyecto de producción. El archivo original se restauró al terminar y **no se commiteó**.
- Firebase: Auth Emulator `127.0.0.1:9099` y Firestore Emulator `127.0.0.1:8081`, proyecto `demo-nutrilaguajira`, reglas de la rama.
- API: `api-remisiones/server.mjs` en `127.0.0.1:8787`, con `IPS_RECEPTORES_JSON` generado por `node api-remisiones/crear-cuentas-demo.mjs`. Solo Luis quedó habilitado en la API.

### Cuentas usadas

| Capturas | Cuenta | Tipo |
|---|---|---|
| 01–07 | `promotor` / `demo123` | Cuenta demo local de SQLite; no sincroniza |
| 08 y 10 | `ana@nutri.example.invalid` | Ana Demo, Firebase Auth Emulator |
| 09 | `luis@nutri.example.invalid` | Luis Demo, Firebase Auth Emulator |

Las contraseñas de Ana y Luis son las definidas por `api-remisiones/crear-cuentas-demo.mjs`; no se imprimen en este documento.

### Datos ficticios de “Caso Demo A”

Ficha creada desde la UI: documento `DEMO-A-001`, nacimiento 15/06/2024, tutor “Tutora Ficticia”, comunidad **“Comunidad de prueba”**. El formulario de evaluación **no permite fechas retrospectivas**; las tres visitas se registraron desde el flujo normal y luego se normalizaron sus fechas, edades y valores derivados con un fixture SQLite local que usa el mismo `NutricionService` de la app (`soporte/_fixture_demo_a.dart` y `soporte/fixture_caso_demo_a.json`).

| Visita | Edad | Peso | Talla | MUAC | Resultado |
|---|---:|---:|---:|---:|---|
| 20/06/2026 09:15 | 24 m | 9.50 kg | 84.0 cm | 11.4 cm | **ROJO** |
| 10/09/2026 10:30 | 26 m | 10.50 kg | 86.0 cm | 12.0 cm | **AMARILLO** |
| 25/11/2026 11:45 | 29 m | 12.00 kg | 87.0 cm | 13.5 cm | **VERDE** |

La visita ROJO tiene una ubicación **simulada** de Riohacha: `11.54440, -72.90720`, inyectada con `adb emu geo fix` y declarada como simulada. No se usaron coordenadas domiciliarias reales, datos de menores reales ni cuentas de producción.

### Ficha de Ana para la remisión

“Caso Remision Ana Demo”, documento `DEMO-REM-001`, 24 meses, 10.20 kg, 84.0 cm, MUAC 11.6 cm, **AMARILLO**, registrada el 30/11/2026 a las 15:20. Se remitió a Luis Demo.

## Capturas

| Archivo | Qué demuestra | Cuenta | Conexión | Comprobación |
|---|---|---|---|---|
| `01_dashboard_promotor.png` | Inicio con tarjetas legibles: 2 tamizajes en 7 días, 3 casos rojos, 4 pendientes y el termómetro de rancherías con “Comunidad de prueba” y 3 tamizajes. | demo local | Wi-Fi activa | Acción comprobada: login demo y carga del dashboard. La imagen no prueba por sí sola que los datos vengan de SQLite; eso se verificó en el código y en el arranque offline de 07. |
| `02_ficha_nino.png` | Ficha de “Caso Demo A”: nombre, chip VERDE, 29 meses, comunidad, sexo y tarjeta de progreso. | demo local | Wi-Fi activa | Navegación comprobada: `Nuevo Tamizaje` → icono `Ficha del niño`. |
| `03_linea_tiempo.png` | Tres visitas ordenadas (25/11, 10/09, 20/06) con sus chips VERDE/AMARILLO/ROJO y la alerta SMS ROJO del 20/06. | demo local | Wi-Fi activa | Es la misma pantalla de 02, con scroll real, como permite el enunciado. |
| `04_evolucion_nutricional.png` | Gráfico Talla/Edad con leyenda P3/P50/P97/Tamizajes, ejes “Edad (meses)” y “Talla (cm)” y tres puntos. | demo local | Wi-Fi activa | **Limitación real:** el eje X de la app es edad en meses, no fechas. Las fechas de las tres visitas están en 03 y 05. |
| `05_detalle_evaluacion.png` | Detalle ROJO del 20/06: resultado, pictograma de atención urgente, Z P/T −2.33, antropometría, comunidad, GPS y estado de sincronización. | demo local | Wi-Fi activa | Navegación comprobada: `Historial` → evaluación del 20/06. |
| `05b_detalle_criterios.png` | Encuadre complementario del mismo detalle con “Criterios aplicados” completos (P/T, T/E, P/E y MUAC). | demo local | Wi-Fi activa | Se añade porque en 1080×2400 el resultado/pictograma y los criterios no caben en un solo encuadre sin alterar la UI. |
| `06_mapa_riesgo.png` | Vista territorial: resumen 4 rancherías / 1 con GPS / 3 rojos / 7 tamizajes, mapa OSM de Riohacha con marcador “3” y lista de rancherías sin GPS. | demo local | Wi-Fi activa | Ubicación simulada documentada; la app usa OpenStreetMap y el lienzo de respaldo si falla la red. |
| `07_historial_sin_conexion.png` | Historial reabierto sin red con las tres visitas de “Caso Demo A” visibles; la barra muestra el icono de avión. | demo local | **Sin conexión** | Comprobado por terminal: `airplane_mode_on=1`, `Active default network: none`, `ping 8.8.8.8` → red inalcanzable. Se cerró y reabrió la app antes de navegar. |
| `08_ana_remision_pendiente.png` | Ana envió la evaluación a Luis Demo: chip “Pendiente”, “Receptor: Luis Demo”, “Acuse pendiente” y criterios de la visita. | Ana Demo | Firebase Emulator | Comprobado: la tarjeta no muestra “Pendiente de enviar al servidor”; el documento existe en Firestore Emulator y la API lo devolvió a Luis. |
| `09_luis_bandeja.png` | Bandeja de Luis con el caso asignado: “Caso Remision Ana Demo”, comunidad, fecha, AMARILLO, “Enviada por Ana Demo”, chip “Pendiente” y botón “Recibida”. | Luis Demo | Firebase Emulator | Capturada **antes** del acuse de la API, para que se vea el caso pendiente. |
| `10_ana_acuse_recibida.png` | Ana ve el acuse: chip “Recibida”, “Recibida por Luis Demo · 30/11/2026 15:27”. | Ana Demo | Firebase Emulator | Comprobado tras el `PUT` de la API; coincide con `confirmadaEn` del servidor. |

La imagen fija no demuestra por sí sola una acción de red. Las acciones de red de 08–10 se verificaron aparte con Firestore/API y se registran en `VERIFICACION_API.md`.

## Limitaciones observadas que se conservaron

1. **Barra de progreso de 02/03:** en esta compilación el riel segmentado no se pinta (el `Stack` calcula ancho cero); sí se ven el marcador circular, “Z P/T: −0.17” y “Mejorando”. No se modificó la UI para la captura.
2. **Gráfico 04:** usa edad en meses en el eje X, no fechas; es el comportamiento real de `EvolucionNinoScreen`.
3. **Detalle 05:** resultado/pictograma y criterios no caben juntos en 1080×2400; se usó un segundo encuadre real (`05b`).
4. **Cuenta demo local:** no sincroniza con Firebase; 01–07 son datos locales de SQLite.
5. **Remisión:** la API y la app usan exclusivamente emuladores; el despliegue en la nube sigue pendiente, como indica el README de la API.

## Cómo repetir una captura

1. Arrancar el AVD y seleccionar el serial:
   ```powershell
   & "$env:LOCALAPPDATA\Android\Sdk\emulator\emulator.exe" -avd NutriLaGuajiraDebug -port 5554
   adb -s emulator-5554 wait-for-device
   ```
2. Instalar/abrir la build del clon:
   ```powershell
   cd entrega_avance1_nutrilaguajira/nutrilaguajira
   flutter pub get
   flutter run -d emulator-5554
   ```
3. Navegar a la pantalla (rutas en la tabla) y capturar:
   ```powershell
   adb -s emulator-5554 shell screencap -p /sdcard/NOMBRE.png
   adb -s emulator-5554 pull /sdcard/NOMBRE.png SALIDA/NOMBRE.png
   ```
4. Para 07, desactivar conectividad, cerrar y reabrir:
   ```powershell
   adb -s emulator-5554 shell cmd connectivity airplane-mode enable
   adb -s emulator-5554 shell am force-stop co.edu.uniguajira.nutrilaguajira
   adb -s emulator-5554 shell am start -n co.edu.uniguajira.nutrilaguajira/.MainActivity
   ```
   Restaurar después con `airplane-mode disable`.
5. Para 08–10, usar el arranque de emuladores de `soporte/main_emulador.dart`, los puertos 9099/8081, `adb reverse tcp:9099 tcp:9099`, `adb reverse tcp:8081 tcp:8081`, y el guion de `VERIFICACION_API.md`.

## Verificación de archivos

- 11 PNG en total: **10 capturas requeridas** + **1 encuadre complementario**.
- Todos son capturas nativas de Android, verticales, 1080 × 2400, sin teclado ni notificaciones personales.
- El ZIP contiene los PNG, este índice, `VERIFICACION_API.md` y la carpeta `soporte/` con el arranque local y el fixture usados.
