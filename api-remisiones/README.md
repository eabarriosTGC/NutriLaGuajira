# API de remisiones para el piloto

Un sistema externo puede consultar la bandeja de su cuenta receptora y acusar
recibo. El servicio usa los documentos existentes en `remisiones/{uuid}`. La
app Flutter ve el acuse al actualizar la ficha. La persona a la que se asignó
el caso conserva la responsabilidad. Un acuse acredita recepción.

## Ejecutar

Requiere Node.js 22 o superior. El servidor usa las bibliotecas incluidas con
Node. Desde este directorio, con los emuladores de Auth y Firestore activos y
un usuario ficticio creado en Auth:

```bash
export FIREBASE_PROJECT_ID=demo-nutrilaguajira
export FIREBASE_WEB_API_KEY=demo
export FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
export FIRESTORE_EMULATOR_HOST=127.0.0.1:8081
export IPS_RECEPTORES_JSON='{"UID_DEL_RECEPTOR":"IPS de prueba"}'
node server.mjs
```

El proceso escucha en 127.0.0.1:8787 (puerto configurable con PORT).
En IPS_RECEPTORES_JSON se relacionan cuentas Firebase preautorizadas con
nombres institucionales. Cada cuenta ve solo las remisiones dirigidas a su
UID. El operador actualiza el mapa y reinicia el proceso para aplicar una
baja. Esto controla el acceso a la API. Los clientes Flutter siguen sujetos
a las reglas y al directorio de la app. El acceso por turno o por grupo de
usuarios de una IPS requerirá definir las asignaciones con la institución.

El consumidor obtiene y renueva un ID token usando Firebase Auth. La API
consulta la cuenta con ese token y lo propaga a Firestore, que aplica las
reglas del proyecto. Para un servidor distinto del piloto local, el operador
debe configurar el proyecto y su clave web correspondientes y terminar HTTPS
antes del proceso. Evitar registrar cabeceras de autenticación y respuestas.

## Contrato HTTP

Todas las operaciones requieren la cabecera Authorization con un token Bearer.
En estos ejemplos ID_TOKEN es una variable de entorno con el token del receptor.

```bash
curl -H "Authorization: Bearer $ID_TOKEN" \
  'http://127.0.0.1:8787/v1/remisiones?estado=pendiente&limite=50'

curl -X PUT -H "Authorization: Bearer $ID_TOKEN" \
  'http://127.0.0.1:8787/v1/remisiones/UUID_DE_LA_REMISION/acuse'
```

La consulta devuelve `remisiones` y `siguiente`. Cada resumen incluye el ID,
estado, comunidad, clasificación y fecha de evaluación si están disponibles.
Para continuar, enviar el valor de siguiente como parámetro despues. El
límite por defecto es 50, con máximo de 100. La bandeja refleja el estado al
momento de cada consulta. Reiniciar la paginación para ver nuevas entradas.

El PUT se envía sin cuerpo. Devuelve id, estado RECIBIDA, confirmadaPor y
confirmadaEn. Se conserva el primer acuse incluso cuando coinciden el cliente
móvil y el externo. La escritura condicionada a la versión leída y el sello
horario del servidor actualizan el documento original. Ante una respuesta
perdida, repetir el mismo PUT.

Errores: 400 parámetros inválidos, 401 sesión inválida, 403 cuenta sin acceso
a esta API, 404 remisión no disponible para el receptor, 409 conflicto,
503 dependencia temporalmente inaccesible. Las respuestas llevan no-store.

## Prueba de integración

Con Firebase CLI, Java 21 y Node en PATH, ejecutar `./probar-emuladores.sh`.
El script inicia Auth y Firestore temporales con las reglas de la rama. Usa
un proyecto demo, tres cuentas ficticias y clientes sujetos a reglas. Prueba
paginación, aislamiento por receptor, dos acuses concurrentes, reintento y
lectura del mismo documento desde la identidad emisora.

## Recorrido Android y API con dos AVD

Desde la carpeta Flutter, inicia los servicios locales en una terminal:

```sh
firebase emulators:start --project demo-nutrilaguajira --config firebase.emuladores.json --only auth,firestore
```

En cada AVD de pruebas (sustituye SERIAL por el identificador de
`adb devices`), ejecuta desde esa misma carpeta:

```sh
adb -s SERIAL reverse tcp:9099 tcp:9099
adb -s SERIAL reverse tcp:8081 tcp:8081
flutter run -d SERIAL -t tool/entrada_emulador.dart
```

Esta entrada debug usa una instancia Firebase secundaria llamada
`demo-nutrilaguajira` para Auth y Firestore. Usa AVD dedicados con datos
ficticios. Desde `api-remisiones`, ejecuta `node crear-cuentas-demo.mjs`
y usa el UID de Luis que imprime para configurar el servidor original según
la sección Ejecutar. También puedes usar las dos cuentas existentes del
emulador y habilitar a su receptor en el directorio y en la API.

Ana registra y remite una visita. Luis actualiza la bandeja y confirma desde
la app. Ana actualiza la ficha. Repite con otra visita, esta vez confirmando
por REST. Verifica que un segundo PUT conserva la primera fecha y que Ana
ve ese mismo acuse. Para probar el ingreso en frío sin red, inicia sesión
primero con conexión, corta Wi-Fi, datos y túneles ADB y cierra el proceso
sin cerrar sesión desde la app. Prueba el mismo correo con una contraseña
incorrecta y después con la correcta.
