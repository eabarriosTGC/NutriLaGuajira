# Uribia · Seguimiento de un caso desde la web y Android

**NutriLaGuajira · Prueba de integración del 16 de diciembre de 2026**

El propósito es que la coordinación distinga tres momentos de una asignación. La enfermera recibe el encargo, registra el resultado y conserva la posibilidad de cerrar la gestión por separado. Fundación Horizonte, las cuentas y el caso NG-2401 son ficticios. La visita registrada es una simulación.

## Resultado de la ejecución

**Aprobado en Android emulado y navegador.** [Ejecución 49877771402](https://github.com/eabarriosTGC/NutriLaGuajira/actions/runs/49877771402) · [Código probado](https://github.com/eabarriosTGC/NutriLaGuajira/commit/a001716f4827ce15a25a6eba7f564778dfa7fa80) · [Evidencias de GitHub Actions](https://github.com/eabarriosTGC/NutriLaGuajira/actions/runs/49877771402/artifacts/17037299132).

| Hito de NG-2401 | Hora de Colombia | Desde la asignación |
| --- | --- | ---: |
| Coordinación asignó el caso en Uribia | 14:03:58,217 | 0 s |
| La enfermera confirmó la recepción desde Android | 14:04:38,080 | 39,863 s |
| La enfermera registró «Visita realizada» | 14:04:41,949 | 43,732 s |

El intervalo entre el acuse y el seguimiento fue de **3,869 s**. La compilación de Gradle posterior a la asignación consumió 25,5 s. La prueba automatizada también incluyó instalación, arranque, esperas de interfaz y autenticación. No usar estos tiempos como indicador de atención en campo.

La web de coordinación se actualizó y se comprobó la aparición del acuse y del resultado. El filtro de Uribia se activó en Territorio. Una lectura posterior confirmó un único caso, estado `seguido` y resultado `Visita realizada`. Administración comprobó exactamente tres eventos del caso en bitácora. No se ejecutó el cierre de NG-2401.

### Dónde comprobarlo

- En la carpeta `android` del artefacto, abre `04-resultado.png`, `05-territorio.png` y `resultado.json`. Comprueba que `android` vale `true`. Las marcas originales están en UTC.
- En el [registro del trabajo](https://github.com/eabarriosTGC/NutriLaGuajira/actions/runs/49877771402/job/153704865498) busca `URIBIA_ANDROID asignado`, `URIBIA_ANDROID recibido`, `URIBIA_ANDROID seguimiento confirmado` y el segundo `URIBIA_OK`. La prueba verificó los textos de la pantalla de Flutter en Android API 35, x86_64. No se usó un teléfono físico.
- El artefacto registró 12 archivos entre las dos corridas. Hay cinco capturas web y un JSON por recorrido. Las capturas móviles automáticas no quedaron en el paquete. La evidencia de Android son las comprobaciones de interfaz y el registro del trabajo. GitHub puede requerir sesión y conserva los artefactos temporalmente.
- La carpeta `contrato` corresponde a otra corrida, en la que REST asumió las acciones de la enfermera. Sus tiempos son independientes.

### Datos originales del recorrido con Android

```json
{
  "android": true,
  "id": "NG-2401",
  "municipio": "Uribia",
  "estado": "seguido",
  "resultado": "Visita realizada",
  "creado": "2026-12-16T19:03:58.217Z",
  "recibido": "2026-12-16T19:04:38.080Z",
  "seguimientoEn": "2026-12-16T19:04:41.949Z",
  "acuseMs": 39863,
  "seguimientoMs": 43732,
  "eventos": 3
}
```

## Recorrido para la demostración

| Paso | Acción | Evidencia esperada |
| --- | --- | --- |
| 1 | Administración entra en **Instituciones**, selecciona Fundación y registra Fundación Horizonte · Simulación. Conserva el código de 32 caracteres. | Espacio independiente de la fundación. |
| 2 | En **Brigadas**, crea **Brigada Norte** y selecciona Uribia. | La brigada figura activa en Uribia. |
| 3 | Coordinación Norte y Enfermera Ana solicitan ingreso con cuentas distintas. Administración actualiza **Equipo**, verifica las identidades y asigna los roles Coordinación y Personal de campo, respectivamente. Vincula a Ana a la brigada. | Dos cuentas activas con funciones distintas. El código por sí solo no otorga acceso. |
| 4 | Coordinación abre **Asignaciones**, introduce NG-2401 y selecciona a Enfermera Ana. | El caso aparece como asignado en Uribia. Empieza el conteo de tiempo. |
| 5 | Ana abre **Asignaciones de brigada** en Android, introduce el código institucional y pulsa **Consultar mis casos**. | Aparece NG-2401 en Uribia. Consultar la lista no confirma la recepción. |
| 6 | Ana pulsa **Confirmar recepción** y acepta el diálogo. | El servidor registra el acuse y el caso queda recibido. |
| 7 | Ana pulsa **Registrar seguimiento**, elige **Visita realizada** y pulsa **Guardar**. | Se muestra el resultado. Queda disponible **Cerrar gestión**. |
| 8 | Coordinación pulsa **Actualizar** en **Asignaciones** y filtra Uribia en **Territorio**. | Se ven resultado, tiempo hasta el acuse y tiempo hasta el seguimiento. El caso sigue abierto. |

## Interpretación y alcance

Los dos intervalos parten de la asignación original. Una reasignación previa al acuse conserva ese origen. El reloj del servidor incluye el arranque de la automatización y cualquier compilación posterior a la asignación. Los tiempos de laboratorio no miden la rapidez de una brigada en territorio.

La versión admite un primer seguimiento por asignación con tres resultados posibles. Se puede elegir **Visita realizada**, **Contacto telefónico** o **Sin contacto**. No se transmite texto libre ni se vincula la ficha clínica. Una gestión cerrada tampoco demuestra recuperación nutricional. El módulo requiere conexión y actualización manual.

En un ensayo independiente con Firestore Emulator se rechazaron el cierre anticipado, el texto libre y el reintento con una versión antigua. También se comprobó el aislamiento frente a otra institución, investigación y una cuenta suspendida. Se verificó el cierre posterior al seguimiento con otro caso, NG-1234. Pasaron las 12 pruebas del panel.

## Reproducción técnica

La [automatización](../.github/workflows/uribia.yml) compila el panel y dirige las peticiones de Chromium a Firebase Auth y Firestore Emulator del proyecto `demo-nutrilaguajira`. La web de ensayo en memoria no participa. La [prueba Flutter](../entrega_avance1_nutrilaguajira/nutrilaguajira/integration_test/uribia_test.dart) autentica una cuenta de prueba y abre directamente la pantalla de asignaciones. No cubre la navegación desde Inicio ni el formulario de entrada móvil.

1. En `panel`, ejecuta `npm ci`, `npm install --no-save playwright firebase-tools@15` y `npx playwright install chromium`.
2. Compila con `VERCEL_ENV=preview VERCEL_GIT_COMMIT_REF=feat/gestion-institucional npm run build`. Sirve `out` en 127.0.0.1, puerto 8533.
3. Desde el proyecto Flutter, con Flutter 3.47.9 y Java 21, ejecuta `flutter pub get`. Con un emulador Android en emulator-5554, ejecuta `adb reverse tcp:9099 tcp:9099` y `adb reverse tcp:8081 tcp:8081`.
4. En ese mismo directorio ejecuta el siguiente comando con emuladores de Firebase vacíos. Para probar solo el contrato REST, omite `--android`.

```bash
../../panel/node_modules/.bin/firebase emulators:exec \
  --only auth,firestore --config firebase.emuladores.json \
  --project demo-nutrilaguajira \
  "cd ../../panel && node tests/uribia.mjs --android"
```

El [guion de la web](../panel/tests/uribia.mjs) separa las evidencias en `panel/evidencia/contrato` y `panel/evidencia/android`. Cada recorrido completo genera capturas web y un archivo `resultado.json` con el origen, las marcas del servidor y los intervalos en milisegundos. La automatización intenta obtener capturas móviles con ADB. El registro del trabajo permite comprobar las acciones de Flutter incluso si una captura falta. No se despliegan reglas en producción.
