# Política de baja de un receptor de remisiones

Alcance: cómo se comporta NutriLaGuajira cuando el equipo del piloto **da de baja**
a un receptor del directorio (`receptores/{uid}`). Cubre S4.1–S4.3 de la entrega
«remisiones con destinatarios institucionales habilitados».

## 1. Qué significa dar de baja a un receptor

**Significa dejar de recibir remisiones nuevas. No significa perder el acceso a
las remisiones anteriores.**

La distinción es deliberada (S4.1):

- **Nuevas remisiones**: el servidor las deniega. Nadie puede remitir a esa
  persona mientras no vuelva a estar habilitada.
- **Remisiones anteriores**: la bandeja y el histórico de esa cuenta siguen
  visibles y siguen siendo suyos. Puede leerlas y **acusar** las que estén
  pendientes.

Justificación: una remisión que el servidor ya aceptó representa un **caso
clínico en curso**. Revocarla por una baja administrativa haría desaparecer un
caso que puede estar a punto de confirmarse, y el acuse es justamente lo que
cierra el circuito emisor → receptor → emisor. La continuidad clínica pesa más
que la revocación administrativa.

Lo que la baja **no** es:

- no es un borrado de remisiones (el servidor no permite `delete` de
  `/remisiones`: `firestore.rules:196`, `allow delete: if false`);
- no es una revocación de acuses ya hechos;
- no es un derecho al olvido sobre lo que ya se descargó (ver §3);
- no cambia la autoría de nada ni reasigna remisiones a otra persona.

## 2. Qué pasa con cada estado de una remisión

| Estado de la remisión | Qué ve el receptor dado de baja | Qué puede hacer | Qué ve la emisora (Ana) |
|---|---|---|---|
| **Borrador local `RECHAZADA`** (el servidor nunca la aceptó; típicamente porque el destinatario ya estaba de baja) | No la ve: solo existe en el teléfono de Ana | Nada, no es suya | Ve `RECHAZADA` con el motivo (`permission-denied` + «el destinatario ya no está habilitado…») y el borrador conservado. Puede **elegir otro receptor** (crea una remisión nueva) o **reintentar al mismo** (solo tendrá éxito si la persona fue rehabilitada) |
| **Aceptada por el servidor, pendiente de acuse** (`PENDIENTE`) | La ve en su bandeja, con el botón «Recibida» | **Puede acusarla**: el servidor registra `confirmadaPor` = su uid y `confirmadaEn` = `request.time` | Ve el estado real: sigue `PENDIENTE` hasta el acuse y después `RECIBIDA` con el sello del servidor |
| **Ya `RECIBIDA`** | La ve en su bandeja y en el histórico | Nada: el acuse no se reescribe | Nada cambia: queda el histórico con `confirmadaPor`, `confirmadaPorNombre` y la fecha sellada por el servidor |
| **Remisión nueva hacia esa persona** | No existe: el servidor no la acepta | — | El intento falla de forma definitiva: se guarda `RECHAZADA` solo en SQLite con su motivo, y se le ofrece elegir otro receptor |

Notas de implementación que sostienen la tabla:

- `create` de `/remisiones` exige `receptorHabilitado(receptorUid)`
  (`firestore.rules:36`, aplicado en `firestore.rules:106`): el documento
  `receptores/{uid}` debe existir y tener `activo == true`. Una caché local no
  concede habilitación.
- `read` no mira `activo`: solo `emisorUid == auth.uid || receptorUid == auth.uid`
  (`firestore.rules:87-89`).
- La rama de acuse tampoco mira `activo`: exige
  `resource.data.receptorUid == request.auth.uid`, paso a `RECIBIDA` y sello de
  servidor (`firestore.rules:176-195`).
- La baja se puede ejercer de dos formas equivalentes para las reglas: borrar el
  documento (solo un administrador, `firestore.rules:80`) o dejarlo con
  `activo: false` (`firestore.rules:76`). En ambos casos `receptorHabilitado()`
  da falso.
- Un rechazo definitivo no se reintenta solo: sale de la cola de envío y solo
  vuelve con «Reintentar al mismo» (`remision_service.dart`,
  `reintentarRemision`). Un fallo de red nunca es un rechazo.
- Si el teléfono de Ana tiene una **caché vieja** del directorio, el selector
  todavía puede ofrecer a la persona dada de baja mientras no haya red. El
  servidor es la autoridad: al enviar, la remisión se rechaza y queda
  `RECHAZADA`. Es el comportamiento previsto, no un fallo.

## 3. Qué queda en SQLite después de la baja

La baja **no borra nada de los teléfonos**. Tanto en el teléfono del receptor
como en el de la emisora siguen las filas de `remisiones` (esquema local, tabla
`remisiones`, `db_nutrilaguajira.dart:407`) con el **snapshot clínico** que se
descargó en su momento: nombre del niño, comunidad, fecha de la evaluación, edad
en meses, peso, talla, MUAC, edema, clasificación, color, observación, coordenadas
y el estado del acuse.

Consecuencias que conviene decir en voz alta:

- La baja **no es un derecho al olvido**. Una vez que otra institución descargó
  la ficha, la copia sigue en su teléfono aunque se la dé de baja en el
  directorio. La baja corta el flujo futuro, no el pasado.
- Lo único que la baja cambia en la base local es la **caché del directorio**
  (`receptores`): al refrescarla desde el servidor, quien fue dado de baja deja
  de aparecer en el selector (`repositorio.dart:1112`, `guardarReceptores`
  reemplaza la tabla con el directorio vigente).
- Las remisiones **no** se purgan, ni por estado, ni por antigüedad, ni al
  cerrar sesión. No hay ningún camino de borrado remoto.

## 4. Política elegida para los datos ficticios del piloto (SC.2)

Los datos del piloto son **inventados** y todo corre contra emuladores
(Auth + Firestore). El riesgo de privacidad es nulo, así que se elige la
**política de continuidad sin excepciones**:

- no se implementa revocación de remisiones pendientes al dar de baja;
- no se implementa purga del snapshot clínico descargado;
- no se implementa bloqueo de lectura ni de acuse para cuentas dadas de baja.

Verificación de que el código cumple la política:

- `firestore.rules`: `read` y la rama de acuse de `/remisiones` no consultan
  `activo`; `create` sí exige `receptorHabilitado()`; `delete` es `false`.
- `test/baja_receptor_test.dart`: fija el comportamiento en SQLite y en la UI
  (bandeja visible y acusable sin estar en el directorio, snapshot conservado,
  baja fuera del selector, rechazo del servidor guardado como `RECHAZADA`).
- `test/rechazo_remision_test.dart` y `test/remision_service_test.dart` cubren el
  rechazo definitivo y la reconciliación por UUID que evita duplicar o reasignar
  una remisión ya entregada.

## 5. Decisión que la IPS debe tomar antes de usar casos reales (S4.3)

Esta entrega **no** resuelve la decisión; la deja identificada. Antes de cargar
casos reales, la IPS (junto con el equipo de datos y su asesor jurídico) debe
definir al menos:

1. **¿La baja revoca las remisiones pendientes de acuse?**
   - *Continuidad clínica (actual)*: el receptor dado de baja conserva y puede
     acusar lo pendiente. Riesgo: una persona que ya no debería ver nuevos casos
     sigue viendo los últimos que le llegaron.
   - *Revocación*: habría que definir qué pasa con una remisión ya aceptada por
     el servidor (¿vuelve a la emisora?, ¿queda `RECHAZADA`?, ¿se delega en otra
     institución?) y cómo se evita que una revocación borre un caso a punto de
     confirmarse.
2. **¿Qué base legal y qué retención aplican al snapshot clínico que ya está en
   el teléfono de otra institución?** Incluye: si la baja debe impedir nuevas
   lecturas, si se exige borrado lógico de las filas locales ya descargadas, por
   cuánto tiempo se conservan y quién responde por ellas.
3. **¿La baja es reversible y con qué trazabilidad?** Rehabilitar
   (`activo: true`) es técnicamente trivial; falta decidir si es una acción
   válida, quién puede hacerla y qué queda registrado de cada baja y alta.
4. **¿Quién audita las bajas y con qué registro?** Hoy no hay historial de
   altas/bajas del directorio: solo el estado actual del documento
   `receptores/{uid}`.

Actores involucrados: la IPS (decisión y responsabilidad de custodia), el equipo
que administra el directorio del piloto (ejecuta la baja), la emisora (queda con
un borrador `RECHAZADA` que debe reenviar) y el receptor (conserva el acceso a lo
ya recibido).

## 6. Fuera de esta entrega y cómo se ejerce la baja hoy

Fuera de alcance (SC.3): **panel administrativo, despliegue y FCM**. No hay
pantalla para dar de baja ni para rehabilitar a nadie, ni notificación push de la
baja.

Hoy la baja se ejerce **desde el entorno de confianza**, escribiendo
`receptores/{uid}.activo`, igual que la habilitación (las cuentas ordinarias no
pueden hacerlo: `firestore.rules:76-80`, `esAdminDirectorio()`). El fixture del
emulador ya lo contempla: `tool/sembrar_directorio_emulador.dart` siembra un
receptor con `activo: false` (parámetro `--deshabilitado`) para probar la baja
entre captura y subida.

Trazabilidad disponible hoy: ninguna más allá del propio documento. Cualquier
historial de bajas es parte de la decisión abierta de §5.4.

## 7. Resumen en una línea

Dar de baja corta el futuro, no el pasado: **no se pueden crear remisiones
nuevas hacia esa persona, pero conserva su bandeja, puede acusar lo pendiente y
las copias locales ya descargadas siguen en los teléfonos.**
