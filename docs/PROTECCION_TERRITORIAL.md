# Alertas fuera de línea · piloto Android v17
> Documento histórico. Ver [custodia v18](CUSTODIA_NLG.md) para firma, revisión de eventos y migración actual.

Solo datos ficticios. La alerta permanece en el dispositivo. El panel de coordinación no puede detectar inactividad ni recibir solicitudes de revisión automáticamente. Hasta que exista ese canal, la brigada debe revisar la cola y acordar el relevo con coordinación antes de terminar la jornada. La aplicación no acredita atención ni notificación oficial.

## Si nadie actúa

Inicio cuenta las alertas activas y las que alcanzaron su plazo. En Gestión, desplegar el código para consultar la siguiente meta, la hora de detección y el historial. Los cálculos dependen del reloj local. La pantalla se actualiza cada minuto mientras está abierta. No hay servicio de vigilancia en segundo plano.

| Nivel operativo preliminar | Notificar | Remitir | Verificar atención |
| --- | ---: | ---: | ---: |
| Rojo | 120 min | 360 min | 1440 min |
| Amarillo | 1440 min | 2880 min | 7200 min |

Ejemplos de simulación sin activar. Todas las metas cuentan desde la detección. No son plazos legales ni autorizan esperar. Aplicar de inmediato la ruta institucional cuando corresponda. Las preguntas preliminares requieren validación por edad. El nivel de la alerta puede diferir del semáforo P/T.

El responsable de la compilación incorpora un perfil por institución aprobado por coordinación. Ejemplo ficticio para probar el formulario sin enviar mensajes.

```bash
flutter run --dart-define='RUTAS_GESTION_JSON={"institucion":"Simulación","territorios":{"Prueba":"+12025550123"},"plazos":{"rojo":[120,360,1440],"amarillo":[1440,2880,7200],"apoyo":[30,60,120]}}'
```

La clave territorial debe coincidir con la comunidad de la ficha. El teléfono debe ser institucional y público, con prefijo internacional. El perfil es legible en el APK. No incluir secretos. Una entrada ausente o inválida deshabilita el SMS y las tres metas. La indicación inicial de acción inmediata sigue separada. Los cambios de perfil no cambian el destino ni las fechas ya registradas. Verificar el número antes de enviar. No hay selector de directorio ni permisos institucionales confiables en esta versión.

El borrador abre la aplicación de SMS del teléfono. La persona puede editar, cancelar o enviar. El texto incluye un código seudónimo NLG de doce caracteres hexadecimales y una petición de contacto. Omite nombre, documento, coordenadas y medidas. La coordinación debe devolver la llamada por canal autorizado para cotejar el código con la cola del emisor. Sin sincronización no existe búsqueda central. El código no autentica a nadie. El operador telefónico puede ver los metadatos.

Preparar, intentar, notificar, remitir y registrar atención son eventos diferentes. La pérdida de seguimiento y el vencimiento se registran manualmente con evidencia tras alcanzar la meta. Las solicitudes justificadas de exclusión y cierre administrativo siguen activas y visibles en la vista de revisión. Los cierres históricos se conservan y señalan para revisión. Ningún usuario local puede aprobar. El cierre clínico es independiente y permanece sin implementar. No calcular altas a partir de estos datos.

Cada motivo nuevo conserva una regla versionada. Con talla fuera de referencia, al intentar guardar se marca el borrador con alerta, se rechaza la evaluación y se mantiene la alerta. Si se corrige y se guarda, se enlaza la evaluación y se retira la marca vigente. No se conserva el valor de la medición rechazada.

## Protección y cambio de teléfono

En Android, la ruta normal usa SQLCipher con clave aleatoria por instalación guardada mediante flutter_secure_storage. La conversión necesita espacio para una copia completa. Verifica recuentos, versión e integridad antes de reemplazar la base. Si falla, conservar la instalación y solicitar asistencia. No borrar datos, desinstalar ni volver a un APK que abra la base en claro. No se garantiza borrado forense de bloques antiguos. Esta medida no protege capturas, exportaciones CSV/PDF, otras cachés ni un teléfono desbloqueado. Las rutas de prueba FFI no verifican el cifrado Android.

1. En Gestión de alertas, pulsar el candado con una cuenta previamente autenticada. Crear archivo cifrado. Guardar la clave fuera del teléfono y por separado del fichero.
2. Transferir el archivo únicamente a un destino autorizado fuera del teléfono. Comprobarlo antes de salir. Si se pierde el teléfono antes de transferir, las alertas exclusivamente locales se pierden.
3. En otra instalación con la misma cuenta, abrir Consultar archivo e ingresar la clave. Comparar código, regla y acciones. Una instalación nueva puede requerir red para el primer acceso.
4. Revisar el relevo con coordinación. La consulta no inserta datos, cambia estados, envía SMS ni reemplaza la copia viva. Una copia antigua no refleja gestiones posteriores.

El paquete contiene alertas, nombres, identificadores, rutas y evidencias de la cuenta. El límite es 8 MiB. Usa AES-GCM con clave aleatoria de 256 bits por paquete y contexto autenticado NLG/1 más UID. El UID no es secreto. Quien obtenga archivo y clave podría descifrarlo fuera de la aplicación. No hay firma de la institución ni respaldo de fichas completas. El selector de archivos y el destino pueden conservar copias cifradas.

## Aceptación externa pendiente

Solicitar al referente departamental y a la IPS piloto que documenten entidad, fecha, responsable, versión operativa de 113 y 114, campos condicionales, catálogos y método admitido. Pedir una prueba con registro ficticio y dejar constancia del resultado. Hasta contar con esa confirmación, conservar el [análisis de digitación asistida](GESTION_ALERTAS.md) como propuesta.

Antes de uso real, validar con nutrición los signos, edades y criterios en 20–30 casos autorizados, acordar responsables, custodia y metas, probar pérdida de red, interrupción de migración y recuperación en dos teléfonos físicos. No introducir datos clínicos en GitHub.
