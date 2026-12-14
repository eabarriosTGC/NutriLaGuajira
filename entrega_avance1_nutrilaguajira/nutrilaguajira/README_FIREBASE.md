# Firebase en NutriLaGuajira (Firestore + Auth)

Esta guía explica cómo dejar operativa la sincronización **sin romper el modo
offline**. La regla de oro de la arquitectura:

> **SQLite es la fuente de verdad local.** Firestore es solo el canal de
> transporte y respaldo. El cálculo del Z-score y el semáforo siguen siendo
> 100 % locales.

📐 El diseño detallado de colecciones, campos, tipos, relaciones, ejemplo real
de documentos y flujo de sincronización está en
[`DISENO_FIRESTORE.md`](DISENO_FIRESTORE.md).

---

## 1. Dependencias y estructura

Agregadas en `pubspec.yaml`:

| Paquete | Uso |
|---|---|
| `firebase_core` | Inicialización del SDK |
| `firebase_auth` | Login de cada promotor (UID) |
| `cloud_firestore` | Sincronización en lotes + alertas críticas |
| `connectivity_plus` | Detectar offline → online |
| `shared_preferences` | Guardar UID y hash salado para login offline |
| `crypto` | SHA-256 del hash local (nunca se guarda la clave) |

Archivos nuevos relevantes:

```
lib/services/firebase_auth_service.dart   login online + respaldo offline
lib/services/firestore_strategy.dart      sincronizar() e implements SincronizacionStrategy
lib/services/firestore_almacen.dart       WriteBatch sobre Firestore (abstraído para pruebas)
lib/services/sync_manager.dart            conectividad automática + contador pendientes
lib/services/conectividad_service.dart    envoltura de connectivity_plus
lib/services/uuid_local.dart              id estable para documentos remotos
firestore.rules                           reglas de seguridad
firestore.indexes.json                    índices (vacío por ahora)
```

`SmsIntentStrategy` **no se eliminó**: sigue siendo el canal por defecto de la
cola de alertas (`AppServices.alertas`). `FirestoreStrategy` además publica la
alerta en `alertas_criticas` durante la sincronización.

---

## 2. Colocar las credenciales de Firebase

1. Descarga `google-services.json` desde Firebase Console:
   **Configuración del proyecto → Tus apps → Android**.
2. Guárdalo exactamente en:

   ```
   android/app/google-services.json
   ```

3. Verifica que `android/app/google-services.json` corresponda al paquete
   `co.edu.uniguajira.nutrilaguajira` y al proyecto `nutrilaguajira`.
4. `lib/firebase_options.dart` ya existe. Si cambias de proyecto, regénéralo con:

   ```bash
   flutterfire configure
   ```

5. El plugin de Gradle ya está aplicado en
   `android/app/build.gradle.kts` (`com.google.gms.google-services`) y declarado
   en `android/settings.gradle.kts`.

> **Si falta `google-services.json`**, la app **no se cierra**: en la consola de
> Flutter verás un mensaje `[NutriLaGuajira] Firebase no está disponible...` y
> todo seguirá funcionando con SQLite en modo local.

---

## 3. Configurar Firebase Console

1. **Authentication → Sign-in method**: habilita **Correo electrónico/contraseña**.
2. **Authentication → Users → Add user**: crea un usuario de prueba, por ejemplo:

   ```
   Correo:      promotor1@nutrilaguajira.edu.co
   Contraseña:  Demo12345
   ```

   Ese correo es el que se escribe en la pantalla de login. No hace falta que el
   usuario confirme el correo para el piloto (puedes desactivar la verificación
   o confirmarlo manualmente).
3. **Firestore Database → Create database**: modo producción.
4. Publica las reglas:

   ```bash
   firebase login
   firebase use nutrilaguajira
   firebase deploy --only firestore:rules
   ```

   También puedes pegar el contenido de `firestore.rules` en
   **Firestore → Rules → Publish**.

> ⚠️ **La base debe llamarse exactamente `(default)`**, no `default`. El SDK
> de Flutter siempre usa `(default)`; si creas una base llamada `default` la
> app recibirá `The database (default) does not exist...`. Si usas la CLI:
>
> ```bash
> firebase firestore:databases:create "(default)" --location us-east1
> firebase deploy --only firestore:rules
> ```
>
> En este proyecto la base quedó creada en `us-east1` (no hay región de
> Firestore en Colombia; es la de menor latencia habitual desde La Guajira).

### Cuenta demo vs. cuenta Firebase

| Identificador | Dónde se valida | ¿Sincroniza? |
|---|---|---|
| `promotor` / `demo123` | Tabla `usuarios` de SQLite | **No** (UID local; las reglas exigen Auth) |
| `correo@dominio.com` | Firebase Auth | **Sí**, en `promotores/{uid}/...` |

La cuenta demo se conserva para calificar el avance sin Internet. Para ver la
sincronización usa un correo creado en Firebase Console.

---

## 4. Esquema de datos en Firestore

```
promotores/{uid}/ninos/{uuid}
  idLocal, uuid, nombres, apellidos, documento, fechaNacimiento, sexo,
  tutor, comunidad, createdAt, actualizadoEnLocal, promotorUid,
  origen, sincronizadoEn (serverTimestamp)

promotores/{uid}/evaluaciones/{uuid}
  idLocal, uuid, ninoUuid, ninoNombre, comunidad, fecha, edadMeses,
  pesoKg, tallaCm, muacCm, edema, zPesoTalla, zTallaEdad, zPesoEdad,
  clasificacion, color, observacion, lat, lng, alertaCritica,
  actualizadoEnLocal, promotorUid, origen, sincronizadoEn

promotores/{uid}/seguimientos/{uuidMovimiento}
  promotorUid, ninoUuid, orden, anteriorUuid, accion, responsable,
  nota, registrada, proxima, sincronizadoEn (serverTimestamp)

alertas_criticas/{uid}_{uuidEvaluacion}
  promotorUid, ninoUuid, ninoNombre, comunidad, evaluacionUuid,
  severidad: "ROJO", clasificacion, color, fecha, edadMeses, pesoKg,
  tallaCm, muacCm, edema, lat, lng, atendida: false, origen
```

Notas:

- El `uuid` local (no el `id` autoincremental) es el id del documento. Así dos
  dispositivos no colisionan y reintentar es idempotente (`set(merge: true)`).
- Cada lote usa `WriteBatch` (máximo 400 escrituras por lote en este código).
- Los ROJOS generan además un documento en `alertas_criticas`. En el modelo
  actual **solo su autor autenticado puede leerlo**; el acceso de una IPS o
  brigada requiere una tarea aparte (Custom Claims o colección agregada).
- Estrategia de conflictos: **última escritura gana** con `sincronizadoEn`
  (hora del servidor) y `actualizadoEnLocal`.
- No se usa Firebase Storage: no se suben PDF ni imágenes en esta fase.

---

## 5. Cómo probar la sincronización

### A. Flujo offline → online

1. Abre la app con el emulador/dispositivo **en modo avión**.
2. Inicia sesión con el **correo** creado en Firebase (la primera vez requiere
   red; después el hash local permite entrar offline).
3. Registra un infante y uno o dos tamizajes (incluye uno con edema o Z bajo
   para obtener ROJO).
4. Comprueba en la pantalla principal:
   - la tarjeta de sincronización dice **“Sin conexión”** y muestra los
     pendientes;
   - aún no hay documentos en Firestore.
5. Desactiva el modo avión. El listener de `connectivity_plus` dispara la
   sincronización automáticamente.
6. Verifica en Firebase Console → Firestore:

   ```
   promotores/{tu-uid}/ninos/{uuid}
   promotores/{tu-uid}/evaluaciones/{uuid}
   alertas_criticas/{tu-uid}_{uuidEvaluacion}   (solo si hubo ROJO)
   ```

7. La tarjeta debe pasar a **“Todo sincronizado”**. En SQLite,
   `evaluaciones.sincronizado = 1` y `updated_at` quedó con la marca del envío.

### B. Sincronización manual

Toca el icono de nube/sync en la tarjeta de la pantalla principal. Si estás
offline, los datos permanecen pendientes y la app no se cierra ni muestra un
error bloqueante.

### C. Alertas críticas y acceso central

En el modelo actual cada alerta crítica es privada de su autor. Un promotor
autenticado puede leer su propia alerta; otra cuenta no puede hacerlo, aunque
conozca el ID del documento. Esto se verifica con Auth/Firestore Emulator en
`integration_test/firebase_emulador_test.dart`.

El panel de IPS/brigada y las notificaciones FCM quedan para una entrega
posterior. Cuando se aborden, deben usar un rol explícito (Custom Claims) o una
colección agregada; **no** se debe abrir la lectura de `alertas_criticas` a
cualquier usuario autenticado.

### D. Migración de autoría

La migración v7→v8 agrega `autor_uid` a niños, evaluaciones y alertas. Los
registros existentes quedan con `autor_uid = NULL`: se conservan en SQLite, no
se atribuyen a la primera cuenta que entre y **no se muestran ni exportan** como
datos nominales. La cuenta activa solo ve el conteo agregado de fichas heredadas
pendientes de revisión. Una ficha heredada tampoco admite evaluaciones ni
alertas nuevas hasta que exista una revisión de autoría fuera de esta entrega.

La migración v8→v9 agrega `origen` a niños y evaluaciones para conservar la
procedencia que trae el documento remoto. Las filas anteriores quedan con
`origen = NULL`.

### E. Recuperar el historial en una instalación nueva

La acción **Configuración → Recuperar mi historial** solo aparece con una cuenta
Firebase. Lee las colecciones propias `ninos`, `evaluaciones` y `seguimientos`
bajo `promotores/{uid}` con `Source.server`, en páginas de 50.

- Identifica por UID + UUID estable; ignora `idLocal`.
- Importa primero las fichas y resuelve la evaluación por `ninoUuid` contra el
  id local de esa instalación.
- En fichas y evaluaciones cada página es una transacción SQLite. Un corte deja consistente lo
  confirmado y el botón **Reintentar** completa lo que falte.
- Las filas recuperadas quedan `sincronizado = 1`. No crean alertas, no envían
  SMS, no se encolan y no cambian la última subida confirmada.
- Si el UUID ya existe con un cambio local pendiente, se conserva el local y se
  informa el conflicto. Los registros locales que no están en Firestore y las
  fichas heredadas no se tocan.
- Una evaluación sin `ninoUuid` o un documento incompleto se informa como
  “requiere revisión” y no se inserta.
- La pantalla distingue lectura confirmada por servidor y resultado parcial. La
  ruta real usa `Source.server`; una página de caché se rechaza y no se importa,
  y no se muestra el resultado de la cuenta anterior si cambió la sesión.

La integración real se ejecuta en `integration_test/firebase_emulador_test.dart`
con Auth + Firestore Emulator y dos bases SQLite independientes. No se usaron
dos dispositivos físicos ni Admin SDK.

### Respaldo de la agenda desde SQLite v14

- La migración conserva las filas de v13 y crea un ID estable por movimiento. El prefijo numérico ordena los documentos de cada ficha. La referencia al movimiento anterior permite detectar versiones divergentes. Las horas se guardan en ISO local del dispositivo, sin conversión de zona.
- Se confirma primero la ficha. El nuevo documento referencia su UUID y no incluye el ID numérico del teléfono. Un reintento vuelve a escribir en la misma ruta. Solo se marcan los lotes confirmados de esa cuenta.
- Se leen todas las páginas de movimientos antes de aplicar la agenda en una transacción. Los registros modificados localmente se conservan. Las ramas incompatibles se informan para revisión. El tamaño en memoria de esta operación crece con el historial de la cuenta.
- El permiso existente para el propietario bajo `promotores/{uid}` cubre la colección en las reglas del repositorio. No se otorgan permisos al responsable anotado. El modelo sigue siendo un respaldo operativo, sin versiones protegidas contra borrado por su propietario.
- Pruebas con SQLite y adaptadores simulados en `test/respaldo_agenda_test.dart`. La prueba ampliada de Android con el SDK se encuentra en `integration_test/firebase_emulador_test.dart`. Consulta [AGENDA.md](AGENDA.md) para el recorrido manual.

### F. Remisión mínima de una evaluación

Ana remite una evaluación concreta a Luis y este acusa «Recibida».

```text
remisiones/{uuid}
  evaluacionUuid, ninoUuid
  emisorUid, emisorNombre
  receptorUid, receptorNombre
  estado: "PENDIENTE" | "RECIBIDA"
  creadaEn, actualizadaEn
  confirmadaEn, confirmadaPor, confirmadaPorNombre
  ninoNombre, comunidad, fechaEvaluacion, edadMeses
  pesoKg, tallaCm, muacCm, edema
  clasificacion, color, observacion, lat, lng, origen

receptores/{uid}
  nombre, activo, actualizadoEn
```

La instantánea compartida sirve para reconocer el caso y la visita en la
bandeja. **No** incluye documento, tutor, fecha de nacimiento, historial
completo ni acceso a `promotores/{uid}/...`.

- La remisión se guarda primero en SQLite (`sincronizada = 0`). Si no hay red,
  sobrevive al cierre y se reintenta con el mismo UUID.
- Solo el emisor crea. Solo el receptor asignado confirma. Los campos de
  identidad y vínculo no se reescriben.
- Repetir el acuse no cambia la fecha de la primera confirmación.
- Una subida tardía de Ana no revierte `RECIBIDA`: las reglas impiden modificar
  una remisión ya recibida y el cliente relee el estado confirmado.
- La actualización de bandeja y ficha es manual; no hay FCM ni bandeja IPS.

Reglas añadidas (`firestore.rules`):

```text
match /receptores/{uid} {
  allow read: if request.auth != null;
  allow create, update: if request.auth != null
                        && request.auth.uid == uid
                        && request.resource.data.activo == true;
  allow delete: if false;
}

match /remisiones/{remisionId} {
  allow read: if request.auth != null
              && (resource.data.emisorUid == request.auth.uid
                  || resource.data.receptorUid == request.auth.uid);
  allow create: if request.auth != null
                && request.resource.data.emisorUid == request.auth.uid
                && request.resource.data.estado == 'PENDIENTE';
  allow update: if ... // emisor solo pendiente; receptor solo el acuse
  allow delete: if false;
}
```

La integración real verifica lectura individual y por consulta de bandeja,
tercera cuenta sin acceso, Luis sin acceso a la carpeta de Ana, confirmación
repetida y subida tardía. Las reglas se probaron en emulador y **no se
desplegaron**.

---

## 6. Reglas de seguridad

`firestore.rules` implementa:

```text
match /promotores/{uid}/{document=**} {
  allow read, write: if request.auth != null && request.auth.uid == uid;
}

match /alertas_criticas/{alertaId} {
  allow read: if request.auth != null
              && resource.data.promotorUid == request.auth.uid;
  allow create: if request.auth != null
                && request.resource.data.promotorUid == request.auth.uid;
  allow update, delete: if request.auth != null
                        && resource.data.promotorUid == request.auth.uid;
}

match /{document=**} { allow read, write: if false; }
```

Con esto, extraer el APK y la configuración no permite leer los datos de otros
promotores. Las reglas locales se verifican en el emulador; **el despliegue a
producción queda fuera de esta entrega** y debe hacerse de forma explícita antes
del piloto.

---

## 7. Manejo de errores y limitaciones

- **Fallo de red / permisos / configuración**: `FirestoreStrategy` captura la
  excepción, escribe un `debugPrint` y devuelve un resultado fallido. Los datos
  siguen con `sincronizado = 0` y se reintentan al recuperar red, al volver a la
  app o al pulsar el icono de nube.
- **Doble envío**: `set(merge: true)` + id de documento estable hacen la
  operación idempotente.
- **Login offline**: requiere haber iniciado sesión al menos una vez con red en
  ese dispositivo. Al cerrar sesión se borran UID, correo y hash local.
- **Seguridad del hash offline**: se guarda SHA-256 salado, nunca la contraseña.
  Si el modelo de amenaza crece, conviene sustituirlo por un token de refresco
  de Firebase o biometría del sistema.
- **Costos**: piloto académico dentro de la capa gratuita de Firestore
  (50 000 lecturas y 20 000 escrituras/día). Cada sincronización escribe solo
  registros pendientes.
- **No incluido**: panel web, notificaciones push, Firebase Storage y
  resolución automática de conflictos por campo.

---

## 8. Checklist de entrega

- [x] `firebase_core`, `firebase_auth`, `cloud_firestore`, `connectivity_plus`,
      `shared_preferences` y `crypto` en `pubspec.yaml`.
- [x] `FirebaseAuthService` con login online + respaldo offline.
- [x] `FirestoreStrategy implements SincronizacionStrategy`.
- [x] Guardado local marca `sincronizado = 0` (infantes, evaluaciones y agenda).
- [x] Sincronización por lotes a `promotores/{uid}/...` con `WriteBatch`.
- [x] Alerta ROJO en `alertas_criticas`.
- [x] Escucha de conectividad + sincronización al volver a la app.
- [x] Indicador de nube con pendientes en la pantalla principal.
- [x] `firestore.rules` y `firestore.indexes.json`.
- [x] Cierre de sesión limpia (`Firebase Auth` + `SharedPreferences`).
- [x] Pruebas automatizadas del canal SQLite → Firestore con nube simulada.
