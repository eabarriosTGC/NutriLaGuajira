# Cómo probar NutriLaGuajira (guía para el equipo)

Todo lo necesario para instalar la app, recorrer los flujos actuales y reportar
hallazgos sin preguntar nada.

Hay dos formas de tener la app en el teléfono:

- **Compilar desde el código** (recomendado): es la única que incluye
  remisiones, Mi jornada y los módulos de interfaz más recientes.
- **Instalar el APK publicado `v0.4.0-sprint4`**: sirve para probar el estado
  del Sprint 4 técnico (tamizaje, semáforo, GPS, historial, reportes, alertas,
  zonas), pero **no** trae Firebase, remisiones ni Mi jornada.

---

## 1. Instalar la app

### 1.1 Compilar e instalar (recomendado)

Requisitos: Flutter (probado con 3.47.9 stable) y Android 7.0 (API 24) o
superior.

```bash
cd entrega_avance1_nutrilaguajira/nutrilaguajira
flutter pub get
flutter build apk --debug
```

Ese comando deja el APK en
`build/app/outputs/flutter-apk/app-debug.apk`.

**Instalación por USB** (teléfono con depuración USB activada):

```bash
adb devices                                   # debe listar el teléfono como "device"
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell am start -n co.edu.uniguajira.nutrilaguajira/.MainActivity
```

`-r` reinstala conservando los datos locales; si el APK instalado tiene otra
firma, Android lo rechaza y hay que desinstalar primero.

Sin cable también sirve `flutter run` con el teléfono conectado por USB o con
un emulador: compila, instala y muestra los registros en la consola.

### 1.2 APK publicado (solo Sprint 4 técnico)

El release más reciente es
[`v0.4.0-sprint4`](https://github.com/eabarriosTGC/NutriLaGuajira/releases/tag/v0.4.0-sprint4),
firmado con clave de release y dividido por arquitectura
(`app-arm64-v8a`, `app-armeabi-v7a`, `app-x86_64`). Descarga el que corresponda
al teléfono e instálalo.

> Ese APK **no incluye** la sincronización con Firebase, ni remisiones, ni Mi
> jornada, ni los módulos de interfaz posteriores al Sprint 4. Si un flujo de
> esta guía no aparece en el menú, es porque estás probando el APK publicado y
> no una compilación del código.

Si Android muestra **Play Protect: "No se pudo analizar la app"**, toca
**"Instalar de todas formas"**: es un APK fuera de la tienda.

### 1.3 Desinstalar

Desinstalar la app **borra la base de datos local**: las fichas y los tamizajes
viven en el teléfono. Si quieres empezar de cero, desinstala y vuelve a
instalar; la semilla de demostración se recrea sola.

---

## 2. Entrar

| Camino | Credenciales | Qué permite |
|---|---|---|
| Cuenta local demo | usuario `promotor`, contraseña `demo123` | Todo lo local. No sincroniza, no recupera historial ni confirma remisiones. |
| Cuenta Firebase | correo y contraseña creados en Firebase Console | Lo local más subida a Firestore, recuperación del historial propio y remisiones. |

En la pantalla de acceso hay un botón **"Usar credenciales demo"** que rellena
los dos campos. Prueba también una clave incorrecta: debe salir "Usuario o
contraseña incorrectos" sin dejar entrar.

Para la parte de nube, la configuración del proyecto está en
[`README_FIREBASE.md`](entrega_avance1_nutrilaguajira/nutrilaguajira/README_FIREBASE.md).
Puedes trabajar **sin red** en cualquier momento: SQLite es la fuente de verdad.

---

## 3. Casos que deben dar cada color

En **Nuevo tamizaje** elige el infante de la tabla y escribe exactamente estos
valores (la app acepta coma o punto decimal: `8,7` = `8.7`).

| Caso a verificar | Infante | Peso | Talla | MUAC | Edema | Resultado esperado |
|---|---|---|---|---|---|---|
| **Verde** | José Ángel Epieyú Uriana | `9,5` | `75` | `13,5` | No | VERDE · Z P/T = **0.00** |
| **Amarillo** | Yuliana Andrea Ipuana Pushaina | `8,7` | `80` | `12,2` | No | AMARILLO · Z P/T = **−1.70** |
| **Rojo por Z** | Andrés David Jusayú González | `8,8` | `85` | `12,0` | No | ROJO · Z P/T = **−3.64** |
| **Rojo por edema** | Andrés David Jusayú González | `12` | `86` | `12,4` | **Sí** | ROJO · Z P/T = **+0.09** |

El último es el caso más importante: **el Z-score de Peso/Talla es normal pero
el edema bilateral fuerza ROJO**. Si ese da verde, hay un bug real.

Los mismos valores se pueden reproducir sin la app:

```bash
cd entrega_avance1_nutrilaguajira/nutrilaguajira
dart run tool/calcular_demo.dart
```

El script imprime, para cada caso semilla, los parámetros LMS usados y el
desglose del criterio.

---

## 4. Validaciones (deben rechazar)

| Prueba | Qué debe pasar |
|---|---|
| Peso `-5` | "El peso debe estar entre 0.5 y 30 kg" |
| Peso `0` o `35` | mismo mensaje |
| Talla `200` | "La talla debe estar entre 30 y 130 cm" |
| MUAC `2` | "El MUAC debe estar entre 5 y 25 cm" |
| Dejar campos vacíos y guardar | mensajes de obligatorio en cada uno |
| Registrar un infante con fecha de nacimiento futura | "La fecha de nacimiento no puede ser futura" |
| Registrar un infante de 60 meses o más | "El infante debe tener menos de 60 meses" |
| Abrir un infante de 60+ meses en el tamizaje | el botón "Calcular semáforo y guardar" queda **deshabilitado** |
| Documento repetido | "Ya existe un infante registrado con ese documento" |
| MUAC en un infante menor de 6 meses | el criterio dice "MUAC no evaluado: ... < 6 meses" |

---

## 5. Persistencia (la prueba clave)

1. Guarda un tamizaje nuevo.
2. **Cierra la app de verdad**: botón de recientes → deslizar la tarjeta hacia
   arriba (no alcanza con volver al inicio).
3. Vuelve a abrir y entra con la misma cuenta.
4. Ve a **Historial**: el tamizaje tiene que estar ahí, con su color.

Si el registro desapareció, es un bug crítico: repórtalo con la marca del
teléfono y la versión de Android.

---

## 6. Flujos de seguimiento

### 6.1 Mi jornada y los tres grupos de remisiones

**Ruta:** panel del promotor → `Mi jornada`.

La pantalla se arma solo con SQLite y tiene dos bloques:

1. **Preparar el teléfono**
   - `Cuenta:` con el nombre de la sesión activa.
   - `Fichas disponibles en este teléfono`.
   - `Evaluaciones pendientes de subir` (cuenta Firebase) o
     `Evaluaciones solo locales (demo)` (cuenta demo).
   - Botón `Consultar fichas locales` → abre las fichas con buscador
     (ver 6.3).
   - Con cuenta Firebase, enlace `Recuperar mi historial con conexión`
     (ver 6.5). La cuenta demo no lo muestra.
2. **Resumen de hoy** (con la fecha del día debajo)
   - `Niños distintos visitados` y `Evaluaciones registradas`.
   - `Pendientes de envío`: remisiones creadas hoy que todavía no salieron del
     teléfono.
   - `Enviadas, sin acuse todavía`: ya están en Firestore y el receptor no las
     ha confirmado.
   - `Con recepción confirmada`: el receptor ya acusó recibo.
   - Botón `Exportar evaluaciones de hoy` → abre Reportes con el día ya
     cargado.

Qué verificar:

- Los tres grupos cuentan **solo remisiones creadas hoy**. Una remisión de ayer
  confirmada hoy no aparece en el resumen.
- Los números son del teléfono, no de la nube: si otro dispositivo creó
  remisiones, aquí no se ven hasta actualizar la bandeja.
- Crea una remisión (6.4) y vuelve a Mi jornada: debe sumar en
  `Pendientes de envío` o en `Enviadas, sin acuse todavía`, según el estado.

### 6.2 Nueva medición desde la ficha del niño

**Ruta:** `Consultar fichas locales` (o el historial) → toca un infante →
`Ficha del niño` → botón `Nueva medición`.

- El formulario abre con el infante ya elegido; no hay que buscarlo otra vez.
- Al guardar y volver, la ficha se actualiza sola: nueva fila en la lista de
  evaluaciones, línea de tiempo, progreso y evolución.
- Con la cuenta demo y sin red, la ficha se arma igual: todo sale de SQLite.

### 6.3 Fichas locales con buscador

**Ruta:** `Mi jornada` → `Consultar fichas locales`, o el acceso de fichas del
panel.

- Arriba aparece el campo `Buscar por nombre o documento`.
- Escribe parte del nombre o del documento: la lista se filtra sin distinguir
  mayúsculas (`José`, `jose`, `jose angel` encuentran la misma ficha).
- Si no hay coincidencias: `Sin coincidencias en este teléfono`.
- Solo aparecen fichas de la cuenta activa. Las fichas heredadas de versiones
  anteriores (sin autoría verificable) no se listan.

### 6.4 Remisión de una evaluación entre dos cuentas

Necesitas **dos cuentas Firebase** (por ejemplo Ana y Luis) en dos teléfonos o
en el mismo emulador con bases separadas. La cuenta demo no remite.

**Antes de empezar, habilita a la receptora.** En el teléfono de Luis:

1. Entra con su cuenta → `Bandeja de remisiones`.
2. Pulsa `Actualizar bandeja y reintentar`. Ese paso registra su cuenta como
   receptora habilitada; sin él, Ana no verá a quién remitir.

**Ana remite:**

1. Registra o elige un infante y guarda una evaluación.
2. Abre `Historial` → la evaluación → `Detalle del tamizaje`.
3. En la tarjeta de remisión, pulsa `Remitir a un receptor`.
4. Elige el receptor en la hoja `Remitir a` y confirma.

**Luis acusa:**

1. `Bandeja de remisiones` → `Actualizar bandeja y reintentar`.
2. En `Recibidas`, la tarjeta de la remisión → botón `Recibida`.
3. En `Emitidas por mí` queda el registro de lo que él haya remitido.

**Ana ve el acuse:** `Bandeja de remisiones` →
`Actualizar bandeja y reintentar`, y luego la ficha del niño o el detalle del
tamizaje: la remisión aparece como `Recibida`, con quién la confirmó y la fecha.

Qué verificar:

- **Sin red:** el paso de remitir y el de acusar quedan en cola local y se
  reintentan al volver la conexión; la app no pierde el registro si se cierra.
- **Una sola vez:** repetir el acuse no cambia la primera fecha.
- **Privacidad:** Luis recibe la remisión, no la carpeta de Ana. No puede ver
  otras fichas, historial ni evaluaciones de ella.
- **Alcance:** el único estado posible después de pendiente es `Recibida`. No
  hay rechazo, cierre clínico ni notificación push.

### 6.5 Recuperar mi historial (Firestore → SQLite)

**Ruta:** `Configuración` → `Recuperar mi historial`, o `Mi jornada` →
`Recuperar mi historial con conexión`. Solo con cuenta Firebase.

1. Entra en una instalación nueva con la misma cuenta que ya subió registros.
2. Abre `Recuperar mi historial` → `Recuperar`.
3. Al terminar, `Historial` y las fichas deben mostrar lo recuperado.
4. Repite la operación: no debe duplicar.

Qué verificar:

- La recuperación es **explícita**: no ocurre sola al iniciar sesión.
- Solo trae fichas y evaluaciones propias ya sincronizadas; no alertas, ni
  asignaciones, ni datos de otras cuentas.
- Una página servida desde caché se rechaza: si el teléfono está sin red, la
  operación no debe presentarse como confirmada.
- Los conflictos se informan en la misma pantalla; los registros locales con
  cambios sin subir se conservan.

### 6.6 Reportes y alertas

- `Reportes`: elige rango de fechas, comunidad y estado → `Vista previa` (PDF)
  o exporta CSV. Se guardan en el almacenamiento de la app y se comparten con
  el menú del sistema.
- `Exportar evaluaciones de hoy` (en Mi jornada) hace lo mismo con el día ya
  cargado.
- `Alertas SMS`: una evaluación ROJA encola una alerta. El envío abre el
  compositor de mensajes con el cuerpo ya escrito y **sin destinatario**: lo
  eliges tú. Las fallidas se pueden reintentar.

### 6.7 Mapa y zonas

- `Zonas en riesgo`: consolidado por ranchería ordenado por criticidad.
- `Mapa de riesgo`: usa teselas de OpenStreetMap cuando hay red; sin conexión
  dibuja un lienzo de respaldo con las rancherías guardadas. Tocar un punto
  abre el resumen de la comunidad.

---

## 7. Correr el proyecto y los tests

```bash
git clone https://github.com/eabarriosTGC/NutriLaGuajira.git
cd NutriLaGuajira/entrega_avance1_nutrilaguajira/nutrilaguajira
flutter pub get
flutter test      # suite completa; 257 casos en verde al 2026-12-06
flutter run       # requiere dispositivo o emulador Android conectado
```

Pruebas puntuales de los flujos de esta guía:

```bash
flutter test test/jornada_screen_test.dart
flutter test test/nino_detalle_screen_test.dart
flutter test test/remisiones_screen_test.dart test/remision_service_test.dart
flutter test test/recuperacion_historial_test.dart
```

Notas:

- El conteo de pruebas cambia entre ramas: `main` no tiene la misma suite que
  las ramas de trabajo. Si el número no coincide, mira la rama en la que estás
  (`git branch --show-current`).
- Las pruebas de integración con Firebase Emulator se ejecutan aparte, con
  `tool/ejecutar_integracion_firebase.sh`, y necesitan Java y los emuladores
  levantados.
- La API de remisiones tiene sus propias pruebas con Node y emuladores; ver
  [`api-remisiones/README.md`](api-remisiones/README.md).

---

## 8. Cómo reportar un hallazgo

Abre un *issue* en el repo (o mándalo por el chat) con esta plantilla:

```
Pantalla:        (login / Mi jornada / ficha / evaluación / resultado / historial / remisiones / ...)
Pasos:           1) ... 2) ... 3) ...
Cuenta:          (demo / Firebase · correo)
Datos usados:    peso=..., talla=..., MUAC=..., edema=..., edad=...
Esperado:        ...
Obtenido:        ...
Captura:         (adjunta)
Dispositivo:     marca/modelo · Android xx · rama y versión del APK
```

Sin los **datos usados** no se puede reproducir: el resultado depende del peso,
la talla, el sexo y la edad en meses. Si el hallazgo es de sincronización o
remisiones, indica si había red y en qué cuenta.

---

## 9. Lo que NO es un bug (alcance actual)

- **La cuenta demo no sincroniza** ni recibe remisiones: es local por diseño.
- **La sincronización es de subida** más una recuperación manual del historial.
  No hay descarga automática en un teléfono nuevo.
- **Remisiones: solo acuse.** No existe rechazo, cierre del caso ni
  notificación push; la bandeja y la ficha se actualizan a mano.
- **El mapa real necesita red.** Sin conexión se usa el lienzo de respaldo, que
  es una posición relativa, no una proyección cartográfica.
- **Las tablas de referencia son las OMS 2006 (LMS)** para P/T, T/E y P/E. La
  app es normativamente parcial: no clasifica el exceso de peso y no distingue
  desnutrición aguda moderada de severa.
- **El login no tiene seguridad real**: la cuenta demo guarda la clave en
  SQLite en texto plano, es una puerta de entrada del prototipo.
- **No se pueden editar ni borrar evaluaciones** desde la interfaz.
- **No hay cifrado local** ni cifrado de los datos en el teléfono.
- **Solo Android**: no hay versión iOS.
- **La validación en campo con promotores** está pautada para **2027-1**.

---

## 10. Acceso al repositorio

El repositorio es **público**: no hace falta invitación para clonar ni para
descargar el APK del release. Si el equipo decide pasarlo a privado, hay que
agregar a cada persona en *Settings → Collaborators* (con permiso de lectura o
escritura según si va a hacer commits).
