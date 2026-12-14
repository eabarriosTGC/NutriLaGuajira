# Agenda de visitas en Android

## Uso en campo

1. Abre **Inicio → Agenda de visitas → Buscar niño y programar**. Busca por nombre o ranchería. Comprueba la fecha de nacimiento. También puedes entrar por **Ficha del niño → Visitas e intervenciones**.
2. Pulsa **Programar visita**, elige una fecha y hora futuras del teléfono y revisa el responsable. El objetivo es opcional. Acepta los avisos de Android si los quieres recibir sin conexión.
3. Los días con un punto tienen visitas pendientes. Pulsa una fecha para filtrarlas. **Pendientes** reúne todas las citas abiertas. **Hoy** incluye las de hoy, aunque ya haya pasado la hora. **Vencidas** muestra toda cita abierta cuya hora ya pasó. Los filtros se superponen.
4. **Registrar intervención** añade una nota sin cerrar la cita. Puedes actualizar el nombre del responsable. **Reprogramar** cambia la próxima cita y conserva la anterior en el historial. **Completar visita** requiere describir la intervención. **Cancelar visita** requiere un motivo. Tras cerrar puedes programar otra.
5. **Historial de remisiones** muestra las remisiones emitidas que están guardadas para esa ficha. Actualiza el estado desde la ficha al recuperar conexión. Un acuse acredita recepción. La agenda no deduce atención ni cambia el estado de la remisión.

## Alcance y privacidad

- SQLite v14 guarda los movimientos de cada cuenta en el teléfono. Se mantiene una próxima visita por niño. El personal decide a quién programar y cuándo. El sistema no calcula plazos clínicos.
- El responsable es un nombre de referencia. No concede acceso ni envía la ficha a otra persona. Evita incluir datos identificativos adicionales en las notas.
- Con cuenta Firebase cada movimiento se guarda primero en SQLite y la app solicita una subida. La cuenta demo permanece local. El respaldo incluye responsable, objetivos, notas y motivos de cancelación. Limita el texto a lo necesario para el seguimiento.
- Una cita vencida se calcula con la hora del teléfono. Al recuperar la agenda se reconstruyen los avisos futuros, sujetos a los permisos de Android.
- Android recibe solo horas futuras y muestra un aviso genérico al llegar el turno. Puede agrupar avisos o retrasarlos por ahorro de energía. Si se deniega el permiso, la agenda sigue disponible. Al salir de la cuenta se eliminan las alarmas y al entrar se reconstruyen. Tras forzar la detención, vuelve a abrir la app. Si cambias de zona horaria, revisa y abre de nuevo la agenda.

## Cambio de teléfono

1. Actualiza la app en el equipo original conservando sus datos. Inicia sesión con tu cuenta Firebase. Las citas de la versión 13 quedan pendientes de su primera subida.
2. Con señal, pulsa **Sincronizar ahora**. Revisa que no queden registros pendientes y que la última subida confirmada corresponda a tus cambios.
3. En el nuevo equipo usa la misma cuenta y entra en **Configuración → Recuperar mi historial**. También puedes usar el acceso del inicio si no hay fichas locales. Comprueba la cantidad de movimientos nuevos y revisa si hay conflictos.
4. Abre **Agenda de visitas** y comprueba los responsables, las notas y las próximas citas. Activa los avisos en Android. Conserva el equipo anterior hasta verificar los datos. Un registro que nunca se subió solo existe en ese equipo.

La recuperación es manual. Antes de continuar una agenda en otro equipo, sincroniza el anterior y recupera en el nuevo. Si dos equipos editan sin intercambiar cambios y se bifurca el historial, se informa el conflicto. No hay fusión automática. Las remisiones conservan su circuito de actualización independiente.

## Prueba pendiente en dispositivo

Usa datos ficticios. Activa modo avión, programa una cita, deja la app en segundo plano y bloquea la pantalla. Comprueba el aviso sin datos personales y la aparición en Vencidas. Repite con el permiso denegado y con un reinicio del teléfono. Reprograma y cancela otra visita, comprueba que no se avise a la hora anterior. Verifica el aislamiento al cambiar de cuenta.

Las pruebas en test/agenda_test.dart usan SQLite real mediante FFI y un doble del canal de Android. Cubren la migración, el cierre y la reapertura de la base, aislamiento, reprogramación, estados y controles de pantalla. La entrega física del aviso requiere probar un teléfono o emulador.
