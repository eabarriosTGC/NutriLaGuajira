# Transferencia de alertas · ensayo v19

Solo datos ficticios. La versión 19 puede retomar una gestión activa en otra base, con el mismo UID y un perfil firmado vigente. No restaura la ficha clínica, las evaluaciones ni las fotos. El teléfono anterior no se desactiva por sí solo. No hay comunicación con coordinación ni revocación por red en este módulo.

## Antes de la salida

1. Preparar los dos teléfonos con la misma raíz pública institucional y el perfil firmado más reciente. No necesitan un mismo APK exacto. Una instalación nueva necesita habilitar la cuenta antes de quedar sin conexión. Sin red se comprueba la identidad local previamente guardada, sin consultar revocaciones de Firebase. Una cuenta nueva con el mismo correo y diferente UID no abre la copia.
2. Abrir Gestión de alertas, candado, Importar perfil firmado. Confirmar institución y secuencia. Si falla, no dar por provisionado el equipo.
3. En el teléfono A, registrar una alerta y abrir Crear archivo cifrado. Transcribir los 44 caracteres, incluidos signos y relleno, en papel. Revisarlos antes de salir de la pantalla. Marcar el sobre con un folio interno sin nombres. Sellarlo y entregarlo en persona al custodio de turno designado por coordinación. Registrar folio, responsables, hora y entrega en el libro de custodia. El custodio guarda el sobre bajo llave en sede. Un responsable distinto conserva el archivo en el medio institucional autorizado fuera del teléfono. No guardar la clave junto al archivo ni en fotos, mensajería o correo.
4. Antes de dar por respaldada la jornada, comprobar que el equipo B abra la copia con el titular y el custodio presentes. Devolver y volver a sellar el sobre. Actualizar el resguardo después de cada cambio importante. Si se extravía el sobre, generar una nueva exportación mientras A esté disponible y registrar el incidente. Si se pierden A y la clave, no hay recuperación. Una nueva exportación no invalida archivos ya copiados.
5. El paquete contiene nombres, UUID, comunidad, reglas, notas, teléfonos y eventos que pueden identificar personas. No es anónimo. AES-GCM usa una clave aleatoria independiente de 256 bits por exportación. No hay contraseña, PIN ni KDF del usuario. El UID se usa como dato asociado, no como secreto. Quien tenga clave, UID y archivo puede leer o fabricar una copia fuera de la app. Cotejar la procedencia y las actuaciones por un segundo canal institucional antes de continuar. Los datos asociados y el formato están en [Custodia v18](CUSTODIA_NLG.md).

## Relevo por pérdida

En B, con el UID original, abrir el candado y Consultar archivo. Usar la clave del sobre. Comparar el código, la comunidad y el historial con coordinación. Elegir Reanudar en este teléfono en la alerta correspondiente. Se confirma una alerta por vez. La app autentica otra vez los bytes, vuelve a leer la cola dentro de una transacción y registra solo la extensión compatible del historial. Si se cancela, no se escribe. Verificar que la alerta aparezca como recuperada. Registrar el contacto real y continuar el procedimiento. Si se recupera A, no gestionar simultáneamente en ambos equipos.

- Se conserva el UUID de ficha como referencia y el nombre de la copia. No se enlaza por nombre, documento ni entero SQLite. El registro recuperado no crea una ficha para sincronización. Al reexportarlo conserva la referencia original.
- Repetir la importación no duplica eventos. Una copia anterior no rebaja la fase. Un historial compatible se ordena por su antecedente. Nunca por el reloj ni el color.
- Solicitudes pendientes, cierres, historiales con decisiones, datos incompatibles, eventos sin procedencia y ramas simultáneas requieren revisión. No se admite elegir una rama destructivamente. Conservar los originales y registrar la conciliación externa. La vista permite comparar ambas evidencias. No hay resolución automática de ramas divergentes ni traslado de solicitudes de aprobación pendientes.
- La alerta mantiene las metas originales. Las direcciones SMS y permisos actuales proceden del perfil institucional, nunca del teléfono declarado en la copia. Si faltan, escalar por el canal de contingencia. El panel Escalar a coordinación agrupa revisiones sin supervisor habilitado, sin plazo o vencidas, muestra el responsable y permite registrar un intento. Sin perfil vigente corresponde a coordinación de brigada. La tarea es visible de inmediato cuando falta revisor. No implica notificación ni atención.

## Raíz, perfil y revocación

Desde la raíz Flutter, con Python 3.11 o superior y cryptography instalado, ejecutar las operaciones de claves en equipos separados. Sustituir todas las rutas de muestra. Usar una frase única de custodia para cada archivo privado. La utilidad crea una clave privada Ed25519 en PEM PKCS#8 cifrado y solicita permisos 0600. No incluir claves privadas ni perfiles reales en Git o en el APK.

```bash
python3 tool/supervisar.py crear /custodia/raiz.pem
python3 tool/supervisar.py crear /supervision/revisor.pem
flutter build apk --dart-define=NLG_RAIZ=PUBLICA_RAIZ_BASE64URL
```

Coordinación controla la raíz y la distribución. El revisor mantiene otra clave. La raíz pública debe estar instalada por una vía de confianza. El archivo nunca elige su propio verificador. Sin NLG_RAIZ se conserva el modo v18, sin importación operativa ni revocaciones por perfil. Nunca distribuir las raíces de ensayo incluidas en CI. Usar una raíz distinta por institución.

Copiar [perfil de ejemplo](../entrega_avance1_nutrilaguajira/nutrilaguajira/tool/perfil_ejemplo.json) a un directorio privado. Sustituir UID, clave pública de supervisión, coordinación, vencimiento UTC, rutas y comunidad exacta. Los plazos son ejemplos administrativos sin validez clínica. La selección territorial usa la comunidad de la ficha, no GPS. El perfil es firmado pero legible. Contiene identificadores y rutas. Distribuirlo solo a personal autorizado.

```bash
python3 tool/firmar_perfil.py perfil1.json --privada /custodia/raiz.pem --salida v1.nlgperfil
python3 tool/firmar_perfil.py v1.nlgperfil --verificar PUBLICA_RAIZ_BASE64URL
python3 tool/cambio_sla.py rutas1.json rutas2.json acta.json --responsable coordinacion --motivo ensayo
python3 tool/firmar_perfil.py perfil2.json --anterior perfil1.json --acta acta.json --privada /custodia/raiz.pem --salida v2.nlgperfil
python3 tool/firmar_perfil.py v2.nlgperfil --verificar PUBLICA_RAIZ_BASE64URL --acta acta.json
```

Los archivos rutas1 y rutas2 contienen solo el objeto rutas de cada perfil. El acta suelta no tiene firma independiente. El cambio de rutas exige acta concordante y su huella queda dentro del perfil firmado. La validación del acta se hace en la herramienta de coordinación. No demuestra que el operador que declara la aprobación sea la persona indicada.

Para una baja, incrementar secuencia, añadir la clave pública saliente a revocadas, retirar o reemplazar la entrada del supervisor y redistribuir. El directorio es una lista de permisos completa por UID, institución y comunidad. No se permite reducir la lista de revocaciones ni reinstalar versiones anteriores en la misma base. Se bloquean nuevas aprobaciones con la clave revocada. No se reescribe la historia. Investigar por separado el intervalo de compromiso. El teléfono sin actualizar desconoce la baja hasta importar el nuevo perfil o vencer el anterior. Un equipo nuevo no sabe qué versión fue la última. Cotejar el número con coordinación. El vencimiento depende del reloj local. La sustitución de la raíz exige una nueva distribución y un procedimiento de migración supervisado.

## Firma de evento estricta

El reto incluye solicitud, estado, revisión, último evento y secuencia del perfil vigente. Si se añade evidencia antes de aplicar una respuesta, obtener un nuevo reto y pedir una nueva firma. Un rechazo o cierre ya registrado se conserva. Los cierres administrativos no acreditan alta clínica.

La revisión habitual se hace sobre el historial del teléfono en presencia del supervisor, sin compartir la clave del paquete. Para verificar además una exportación reciente, usar la opción siguiente con autorización del custodio. El custodio introduce la clave por separado. El equipo de supervisión procesa la copia completa en memoria. Si solo se utiliza la revisión presencial, la herramienta indica que no leyó un archivo.

```bash
python3 tool/supervisar.py aprobar /supervision/revisor.pem --nlg copia.nlg
```

La opción comprueba autenticidad AES-GCM, UID y correspondencia del reto antes de permitir firmar. No acredita origen institucional por sí misma. No firmar sin cotejar las evidencias. Para rechazar, sustituir aprobar por rechazar. Android verifica la respuesta y vuelve a consultar el perfil y la alerta en la transacción.

## Evidencia exigida

La integración de Android ejecuta el ensayo de continuidad con tres bases temporales cifradas en un emulador. Comparten dispositivo y almacén seguro. Se comprueba la apertura mediante clave del archivo, la reanudación, la divergencia, la firma caducada, el cierre válido y la revocación. Las acciones son simuladas. Antes del piloto quedan dos teléfonos independientes con almacenes distintos, control de custodia, medición en gama baja, validación por nutrición de 20–30 casos autorizados y confirmación operativa de Sivigila por la IPS.
