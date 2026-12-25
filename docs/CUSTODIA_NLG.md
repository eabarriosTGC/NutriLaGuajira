# Resguardo y revisión sin conexión · piloto v18
> La [versión 19](CONTINUIDAD_NLG.md) añade perfiles firmados y reanudación selectiva. Este texto describe el comportamiento histórico.

La alerta original sigue en el teléfono que la creó. La copia permite leer, comparar y organizar el relevo. Si ese teléfono se pierde, el archivo por sí solo no habilita la gestión en otro equipo. Sin una copia previa fuera del teléfono tampoco hay recuperación. El piloto debe usar datos ficticios.

## Qué se necesita para abrir una copia

| Material | Generación y custodia | Qué permite |
|---|---|---|
| Clave local de SQLite | 32 bytes aleatorios por instalación Android, guardados mediante flutter_secure_storage | Abrir la base SQLCipher en esa instalación. Nunca se exporta al archivo |
| Clave de resguardo | AES-GCM de 256 bits, nueva por cada exportación mediante newSecretKey, mostrada como 44 caracteres Base64 URL con relleno | Abrir exclusivamente ese paquete con el contexto correcto. Se transfiere manualmente por un canal separado |
| UID | Identificador de sesión de la cuenta original | Se incorpora al contexto autenticado. No es secreto, contraseña ni autorización remota |
| Clave de supervisión | Par Ed25519 independiente, provisionado por la institución | Aprobar o rechazar una solicitud concreta. No descifra la base ni las copias |

Se usa una clave aleatoria externa por archivo. No hay derivación desde PIN, envoltura de claves por Firebase ni clave dentro del archivo. El formato NLG/1 conserva el orden de SecretBox.concatenation de la biblioteca [cryptography](https://pub.dev/documentation/cryptography/latest/cryptography/SecretBox/concatenation.html). Contiene nonce de 12 bytes, texto cifrado y etiqueta de 16 bytes. El texto protegido es JSON UTF-8 con fecha, gestiones y eventos. Los datos asociados corresponden exactamente a UTF-8 de `NLG/1/<uid>`. Un UID distinto no verifica. La cuenta de demostración queda excluida.

La app compara el UID activo antes y después de la operación. En frío y sin red, una instalación ya preparada puede usar la credencial local de la última autenticación admitida. No hay consulta de revocación en tiempo real. Un teléfono nuevo debe habilitar primero la cuenta. Cambiar de correo conservando el UID no cambia el contexto. Recrear una cuenta con otro UID no recupera el anterior. Una contraseña nueva no sustituye la clave del archivo.

**Límite de confianza.** Quien tenga archivo, clave y UID puede leer o producir un paquete válido fuera de la aplicación. La comprobación de integridad no acredita que una institución lo haya emitido. No tratar un estado importado como evidencia de atención o aprobación. El archivo contiene nombres y notas sensibles. Conservarlo en un destino institucional autorizado, guardar la clave por separado y comprobar la apertura en otro equipo. No enviarlos juntos ni copiarlos a un chat. Si se extravía la clave, volver a exportar desde el origen si aún existe.

## Qué sucede cuando dos equipos discrepan

Se compara la misma cuenta y el ID completo de gestión. El código corto del SMS, el nombre, la hora y los enteros locales de SQLite nunca identifican por sí solos una coincidencia. Cada evento nuevo aporta un ID, un identificador aleatorio de la instalación local, un antecedente, una hora y un responsable. El identificador de instalación no es un identificador de hardware ni una certificación del dispositivo. Los eventos heredados no reciben una procedencia inventada.

| Caso | Vista previa |
|---|---|
| Mismo evento, mismo contenido salvo la clave local | Una ocurrencia |
| Mismo ID con diferencias | Se muestran ambas versiones para revisión |
| Una secuencia prolonga la otra | Se sigue el antecedente desde Detectada. Notificada seguida de Remitida da Remitida, aunque el segundo reloj esté atrasado |
| Dos ramas, ciclo, salto, origen incompleto o acción desconocida | Revisión sin elegir un ganador |
| Cierre, exclusión o rechazo importado | Revisar firma y vigencia. Ninguna aprobación automática |
| Dos alertas con ID distinto sobre una misma persona | Permanecen separadas |

La vista previa no cambia SQLite. Para reanudar en otro teléfono aún falta verificar origen de la copia, resolver la ficha por UUID y cuenta, conciliar divergencias autorizadamente y confirmar la unión transaccional. No se debe copiar el ID de niño o evaluación de otro SQLite. Si el equipo original falta, coordinación debe asumir el relevo por el procedimiento institucional y registrar el código de referencia.

## Supervisor sin conexión

1. El custodio crea una clave en un equipo de supervisión con Python 3 y el paquete cryptography. Desde la raíz Flutter ejecutar `python3 tool/supervisar.py crear /ruta/privada/supervisor.pem`. Usar una frase única. Conservar el archivo cifrado fuera del proyecto, fuera del teléfono de captura y con acceso exclusivo. El APK solo necesita la parte pública.
2. Coordinación verifica la identidad del titular y su ámbito. Configurar la compilación con `SUPERVISION_JSON` según el ejemplo. Usar el UID real de una persona distinta a quien detectó la alerta. Nunca utilizar las claves ficticias del flujo de pruebas.
3. El promotor registra una solicitud justificada. El supervisor examina la evidencia directamente en el equipo y coteja la acción y el reto. En su propio equipo ejecuta `python3 tool/supervisar.py aprobar /ruta/privada/supervisor.pem` o sustituye aprobar por rechazar. Introduce el reto, UID y motivo sin información personal. No firmar un texto recibido de terceros sin revisar el caso.
4. En la alerta, abrir “Revisión con firma del supervisor” e introducir la respuesta. Es una firma y un contenido codificado, no un canal confidencial. La app vuelve a consultar la fila y verifica el ámbito, la revisión, la fase, el último evento, el UID y la firma. Una respuesta repetida o desactualizada no se aplica. La aprobación de exclusión solo procede en Detectada y la de cierre administrativo en Atendida. Un rechazo mantiene activa la gestión y admite otra solicitud. Ninguna de estas acciones equivale al alta clínica.

Sin revisor configurado, con el mismo UID o con una solicitud histórica sin contexto suficiente, se mantiene la revisión pendiente. Si existe plazo de revisión, se calcula desde la solicitud. Los cambios posteriores no lo reinician. Registrar el relevo por el canal de coordinación. No hay revocación en línea, certificado de identidad, garantía de hora ni consola de supervisión. La institución debe custodiar y rotar las claves, controlar las compilaciones instaladas y retirar equipos desactualizados.

## Política por territorio

El territorio procede de la comunidad registrada manualmente en la ficha, recortando espacios exteriores. No se lee GPS para decidir la ruta. La institución se fija en la compilación. El promotor carece de editor de plazos. Ejemplo ficticio para un archivo privado que se carga mediante `flutter run --dart-define-from-file=perfil.json`. Los dos valores son cadenas JSON. El marcador de clave pública deja la revisión deshabilitada hasta sustituirlo.

```json
{"RUTAS_GESTION_JSON":"{\"institucion\":\"Ensayo\",\"territorios\":{\"Prueba\":{\"telefono\":\"+12025550123\",\"version\":\"p1\",\"aprobadoPor\":\"coordinacion-demo\",\"vigenteDesde\":\"2026-12-24T08:00:00-05:00\",\"revisionMinutos\":60,\"plazos\":{\"rojo\":[120,360,1440],\"amarillo\":[1440,2880,7200],\"apoyo\":[30,60,120]}}}}","SUPERVISION_JSON":"{\"Ensayo\":{\"Prueba\":{\"uid\":\"UID_SUPERVISOR\",\"publica\":\"SUSTITUIR\"}}}"}
```

Simulación administrativa. Nunca esperar un plazo para activar la ruta de atención. Las tres metas absolutas y el teléfono se guardan al detectar. La regla tiene versión propia, por ejemplo edema.v1. La versión de política, aprobador declarado, fecha declarada y minutos se conservan por alerta en v18. La fecha es metadato, no un programador de activación. Los perfiles v17 se admiten sin atribuirles responsables ni plazos de revisión ficticios.

Antes de distribuir, ejecutar `python3 tool/cambio_sla.py anterior.json nuevo.json acta.json --responsable coordinacion-demo --motivo piloto` con los objetos interiores de RUTAS_GESTION_JSON, no con el envoltorio de compilación. Para el primer perfil usar la misma institución con territorios vacíos como anterior. Archivar el acta junto con la aprobación institucional y la revisión de código. El script compara altas, bajas, valores anteriores y nuevos, exige versión nueva para modificaciones y registra huellas y fecha. Es una herramienta local opcional. No autentica al declarante ni impide que quien compila se salte la revisión.

Si falta ruta, la lista muestra “Sin destinatario”. Usar el canal alterno pactado por la brigada, registrar el intento y verificar la recepción. No se supone que exista un número departamental universal.

## Actualización y ensayo de rendimiento

Al convertir una base plana, se exporta a un destino temporal cifrado y se verifica el conteo. La actualización del esquema se ejecuta allí. Se cierra y reabre el temporal, se comprueban versión, integridad, relaciones y archivos de transacción antes del reemplazo. Ante un fallo previo al reemplazo se conserva el original para reintentar. Puede quedar en claro hasta completar la conversión. No borrar datos. Si ya estaba cifrada, se aplica la transacción de actualización de SQLite. No hay una segunda copia permanente ni reversión automática después del reemplazo. Si falla el arranque posterior, conservar la instalación y la clave y utilizar una actualización compatible bajo asistencia. No instalar encima una versión que requiera SQLite plano.

En un teléfono de ensayo sin datos reales ejecutar `flutter test integration_test/cifrado_test.dart -d SERIAL`. Se simula una excepción de actualización, no un corte eléctrico. Registrar modelo, RAM, versión Android, batería, compilación y las líneas NLG_US. Se descartan cinco calentamientos y se miden 100 inserciones con consulta de la cola creciente. p50 y p95 en microsegundos. Repetir en gama baja y comprobar captura bajo uso normal. No extrapolar los tiempos del emulador ni interpretar el ensayo como comparación directa contra SQLite plano.
