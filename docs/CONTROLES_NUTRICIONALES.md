# NutriLaGuajira · Controles nutricionales

Versión de ensayo del 21 de diciembre de 2026. El ejemplo utiliza una familia ficticia y una brigada simulada de Uribia. Para practicar, no introducir datos reales ni enviar archivos nominales a terceros.

## Dos registros distintos

| Necesidad | Quién registra | Dónde se consulta |
| --- | --- | --- |
| Medidas, entrevista, valoración y plan | Cuenta de la ficha en Android | Detalle de la evaluación en esa cuenta |
| Recepción y resultados de la gestión | Integrante de campo asignado, con conexión | Asignaciones en Android y casos en el panel con permisos |
| Próxima visita | Responsable en Seguimiento de la ficha | Agenda existente |

Guardar la evaluación privada no envía por sí solo un resultado institucional. Registrar «Visita realizada» no demuestra atención clínica ni recuperación nutricional. Los dos flujos se prueban por separado. El código de caso institucional no identifica automáticamente la ficha privada.

## Ensayo de la ficha personal

1. En una instalación de prueba, abrir Nuevo tamizaje y seleccionar una ficha ficticia. Introducir las medidas del ejercicio. El tipo de registro aparece antes del botón de guardar.
2. Probar Tamizaje rápido. Permite continuar sin entrevista. En Visita domiciliaria, abrir signos, lactancia y entorno, plan y atención posterior. Registrar un dato conocido y dejar otro sin evaluar. Registrar una barrera de transporte o necesidad de mediación. No incluir identificadores en las notas.
3. En Valoración nutricional probar también las seis entradas de las últimas 24 horas, enfermedades recientes, prácticas alimentarias, apetito y evolución. Solo se guarda la modalidad seleccionada al finalizar. «No evaluado» no equivale a «No». Los campos complementarios no cambian el cálculo Z ni el semáforo. Ante signos de alarma se aplica la ruta institucional.
4. Antes de guardar, omitir el peso y comprobar que la vista vuelve al error. Completarlo y guardar. Abrir el detalle en el historial y contrastar cada respuesta. Programar otra visita desde Seguimiento si corresponde.
5. Para ensayar el respaldo, usar una cuenta Firebase de prueba en un entorno aislado. Con sesión iniciada, capturar sin conexión, reconectar y confirmar la subida. En otra instalación con esa misma cuenta, recuperar el historial desde el servidor. Verificar las notas y repetir la descarga sin duplicar visitas. No borrar la instalación de origen. El modo local no tiene respaldo en la nube.
6. En Reportes elegir los filtros y «Planilla de controles por niño · CSV». Cada fila identifica una ficha y un bloque de hasta doce mediciones en orden cronológico. El control trece abre otro bloque. Se incluyen fecha, peso en kg, talla en cm y perímetro braquial en cm. La planilla contiene nombres, fecha de nacimiento y ranchería. No es un conjunto anonimizado.

## Ensayo institucional

Coordinación crea la brigada en Uribia y asigna NG-2401. La enfermera consulta sus casos desde Android, confirma recepción y registra «Visita realizada». Pulsa «Añadir otro seguimiento» y guarda «Contacto telefónico». Coordinación actualiza la vista, comprueba los dos resultados y sus fechas, así como la duración entre asignación y primer seguimiento. Administración comprueba cuatro eventos. Cerrar la gestión es una acción independiente.

La prueba usa Auth y Firestore emulados con el proyecto demo-nutrilaguajira. El recorrido institucional requiere red. Los tiempos incluyen procesos del emulador y no son indicadores de atención real.

## Persistencia y acceso

- SQLite v15 añade evaluaciones.control_nutricional, opcional y versionado. Las evaluaciones anteriores permanecen sin entrevista. El respaldo de la evaluación en promotores/{uid}/evaluaciones/{uuid} incluye controlNutricional cuando corresponde. La recuperación envía a revisión los complementos incompatibles.
- Las respuestas de la entrevista no se agregan a remisiones, informes de coordinación ni a la planilla. Se mantienen los campos que las remisiones ya compartían previamente.
- El primer resultado queda en el caso. Cada resultado adicional crea un documento en instituciones/{org}/controles/{evento} con caso, resultado, actor y hora de servidor. Se escribe en lote con el caso y la bitácora. El panel muestra la secuencia. Android muestra el primer seguimiento y el control adicional más reciente.
- El APK de prueba utiliza la configuración habitual de la aplicación. Las pruebas automáticas usan emuladores. Instalar el APK no instala los emuladores ni cambia las reglas de producción. No desinstalar una versión previa con fichas sin respaldar si Android indica conflicto de firma.

## Alcance de los formatos

La [planilla de seguimiento del ICBF](https://www.icbf.gov.co/formato-captura-datos-antropometricos-de-seguimiento-nutricional-de-ninas-y-ninos-v1) orienta la organización longitudinal. El CSV es una adaptación para revisión con el equipo de campo. No reproduce el libro oficial ni lo sustituye. No se implementó notificación a Sivigila ni certificación clínica. Validar el lenguaje, los permisos y los procedimientos con la institución y las comunidades antes de un piloto con personas.

## Comprobaciones

- Flutter · 352 pruebas aprobadas y análisis sin incidencias. Incluye migración, persistencia, recuperación, reporte y validación de un formulario largo en pantalla pequeña.
- Panel · 12 pruebas aprobadas y compilación de vista previa. Pruebas de reglas en Firestore emulado con controles sucesivos y acceso restringido.
- [Primera ejecución](https://github.com/eabarriosTGC/NutriLaGuajira/actions/runs/50852616027) · dos controles y cuatro eventos para NG-2401. La prueba de recuperación verificó agua, desayuno y plan en dos evaluaciones. Usa dos bases SQLite dentro de un emulador Android API 35, no dos teléfonos físicos.

## Compilación de prueba

[Versión 631a8d6](https://github.com/eabarriosTGC/NutriLaGuajira/commit/631a8d6837648f85d1aa80bf78a9e174589f3c73) · [GitHub Actions](https://github.com/eabarriosTGC/NutriLaGuajira/actions/runs/50853407994) · [APK arm64 en ZIP](https://github.com/eabarriosTGC/NutriLaGuajira/actions/runs/50853407994/artifacts/17461835189)

El APK debug de 108 449 964 bytes se extrajo sin modificaciones. SHA-256 del APK descomprimido `2ca27f569f94702af29c34a99dae104dae39c36a28043f379911d02b7f5c2633`. El recorrido automatizado usa el destino de integración x86_64, distinto del APK arm64 para teléfono. No se desplegaron las reglas ni se modificó producción.

## Resultado con la corrección de pantalla pequeña

[Capturas y registros de la segunda ejecución](https://github.com/eabarriosTGC/NutriLaGuajira/actions/runs/50853407994/artifacts/17461835680) · abrir `android/06-controles.png` y `android/resultado.json`. Las capturas corresponden al navegador de coordinación. Android se comprueba en el [registro de integración](https://github.com/eabarriosTGC/NutriLaGuajira/actions/runs/50853407994/job/156956070811). La carpeta contrato corresponde a otra ejecución que usa REST.

| Evento de NG-2401 | Hora en Colombia | Desde la asignación |
| --- | --- | ---: |
| Asignación | 12:12:06,258 | 0 s |
| Recepción | 12:12:38,848 | 32,590 s |
| Visita realizada | 12:12:42,777 | 36,519 s |
| Contacto telefónico | 12:12:44,712 | 38,454 s |

Quedaron cuatro eventos de bitácora y un caso abierto en estado seguido. El control adicional mantuvo el primer resultado y su fecha. Los tiempos incluyen compilación e interacción automatizada.
