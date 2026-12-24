# Gestión de alertas en campo · piloto aislado
> Historial de la versión 16. La [versión 17](PROTECCION_TERRITORIAL.md) sustituye los cierres locales, los plazos y la preparación de SMS descritos aquí.

## Límites de la prueba

La cola de esta rama reside en SQLite v16 y está separada de las remisiones, las alertas SMS previas y el panel web. No se transfieren borradores privados a otra cuenta. No hay respaldo remoto de la cola. No borrar los datos de la aplicación. No utilizar fichas reales antes de validar los protocolos y los permisos. El responsable registrado es la cuenta activa, no una acreditación de profesión.

## Recorrido para probar en Android

1. Iniciar sesión en un equipo de prueba. Seleccionar una ficha ficticia, entrar en una evaluación y marcar edema sin llenar las medidas. La ruta urgente debe aparecer de inmediato. Esperar a que termine el guardado local de la alerta.
2. Desmarcar la opción y salir sin guardar ninguna evaluación. Detener el proceso y abrir de nuevo con la misma cuenta. En la parte superior del inicio debe aparecer una alerta sin gestión. Entrar y comprobar el motivo, el tiempo transcurrido y la indicación de borrador. Otra cuenta no debe verla.
3. Pulsar Preparar SMS sin enviarlo. El texto genérico no contiene nombres, coordenadas ni medidas. Si el dispositivo admite el intento se abre el editor. El evento acredita únicamente la preparación del texto. Volver y comprobar que sigue sin gestión. Tras un intento real, registrarlo con una nota. No enviar mensajes a destinatarios reales durante la demostración.
4. Intentar registrar una acción con nota vacía. La fase debe conservarse. Registrar después orientación, contacto fallido o una incidencia. Comprobar autor y fecha en el historial. Para corregir una falsa captura usar No aplica con motivo.
5. Comprobar el avance manual Detectada → Notificada → Remitida → Atendida → Cerrada. Una anotación de atención requiere evidencia escrita. La app no confirma dicha evidencia con la IPS. El cierre es administrativo y local. La pérdida de seguimiento queda visible y activa, y el cierre no elimina eventos.
6. En otra captura marcar dos signos, completar la postura y las medidas y guardar la evaluación. Ambas obligaciones deben quedar asociadas. En el historial de la evaluación comprobar postura, sensibilidad, repeticiones, diferencia y marca de control. Usar el modo de alto contraste y repetir con teclado visible en un teléfono pequeño.

## Propiedades y límites

Cada motivo en una misma captura genera una obligación independiente con un identificador de borrador común. La detección y el primer evento se escriben en una transacción. El guardado posterior vincula la evaluación sin borrar la bitácora. Salir del formulario no descarta la obligación. Se guarda el motivo, no una copia completa de la entrevista sin terminar. Un corte antes del commit de SQLite todavía puede perder la escritura. Los tiempos usan el reloj del dispositivo. Los cambios concurrentes sobre una versión obsoleta se rechazan.

La primera acción sobre avisos clínicos se marca pendiente desde la detección. Es una regla operativa conservadora de ensayo. El apoyo logístico no tiene un plazo oficial predeterminado. Se puede configurar al compilar con `--dart-define=SLA_APOYO_MINUTOS=N` con un entero positivo acordado por la institución. Un intento documentado cuenta como gestión inicial, no acredita notificación ni detiene la visibilidad del caso. El vencimiento posterior de una remisión se registra manualmente. No existen avisos automáticos a coordinación ni una tarea de fondo.

La captura separa convulsiones, imposibilidad de beber o lactar, vómito de todo lo ingerido, vómito persistente, signos de deshidratación, fiebre actual y respiración rápida o difícil. Requiere revisión profesional específica por edad. No se diagnostica por texto libre, no se infiere una prueba de apetito y no se implementa el protocolo AIEPI completo. Consultar la [herramienta del Ministerio para primera infancia](https://herramientaclinicaprimerainfancia.minsalud.gov.co/modulo-2/) y validar por separado el grupo de menores de tres meses.

Se exige confirmar la postura observada. El motor elige longitud antes de 24 meses y talla desde los 24 meses. Si la postura no coincide se pide verificar y repetir. No se aplica una corrección automática. Fuera de 45–110 cm o 65–120 cm, respectivamente, se rechaza el cálculo clínico normal. Dentro del rango se interpolan los parámetros LMS entre filas contiguas. El edema bilateral tiene prioridad roja independiente del Z. La aplicación no determina por sí sola su origen nutricional.

El control opcional de peso conserva el primer dato para el cálculo, sin promediar. En la regla piloto se compara la diferencia absoluta en gramos con la sensibilidad declarada de la báscula. Si la supera se pide una tercera medición. La verificación requiere que dos valores coincidan dentro de la sensibilidad. Un par concordante entre la segunda y tercera medidas tampoco sustituye automáticamente la primera. La marca evalúa consistencia, no validez clínica. Sin repetición o sensibilidad se conserva como no verificado. No se usa un límite universal de 100 g.

## Alcance de la evidencia

- El contraste de referencias se ejecuta con `python3 tool/contrastar_oms.py` desde la carpeta Flutter. El inventario de libros OMS 2006 y hashes está en `tool/fuentes_who/README.md`. La fecha original de descarga es desconocida.
- El barrido prueba 484 filas por 6 fronteras y tres posiciones (exacta y ±0,1) con inversión LMS. Es una prueba matemática, no una cohorte independiente. Omite la validación del rango del peso para incluir pesos sintéticos de los extremos. Los casos con edema se comprueban con mediana y validación activa.
- Pruebas en SQLite FFI y widgets no acreditan el funcionamiento en un teléfono físico. No se han validado notificaciones externas ni se han desplegado reglas.

## Sivigila · producto previsto para revisión de la IPS

Primera entrega propuesta como insumo para digitación asistida. No generar archivo de carga ni marcar notificación cumplida hasta validar versión, catálogos, reglas condicionales y contrato de importación con la unidad notificadora.

| Formulario consultado | Coincidencias de la captura | Revisión pendiente |
| --- | --- | --- |
| [113, V03, 01/03/2024](https://www.ins.gov.co/buscador-eventos/Lineamientos/113_Dnt_5_2024.pdf) | Peso, talla y perímetro actuales en 6.8–6.10. Edema en 7.1. | Datos del cuidador, identificación, antecedentes, vacunación, signos específicos y activación de ruta. No deducirlos de una nota general. |
| [114, V00, 12/02/2026](https://www.ins.gov.co/buscador-eventos/Lineamientos/114_Riesgo__Dnt_2026.pdf) | Medidas actuales en 5.3–5.5. | Revisar los criterios por edad, antecedentes y condiciones de riesgo. El instructivo de 5.2 usa un rótulo de peso y una descripción de talla. |

Las dos fichas muestran campos de nacimiento descritos como obligatorios en el texto y marcados NO en la columna de diligenciamiento. No resolver esas diferencias por inferencia. Las medidas actuales figuran con SI y debe verificarse la aplicabilidad por edad del perímetro. No convertir una respuesta ausente en No. Esta matriz es parcial y no acredita la vigencia operativa del diccionario instalado en una IPS.

## Condiciones de salida antes de integrar a main

- [ ] Profesional de nutrición autorizado contrasta 20 a 30 casos reales con la planilla ICBF bajo autorización institucional. Registrar discrepancias, correcciones, versión y firma. Conservar toda información personal fuera de GitHub.
- [ ] Una brigada prueba en teléfono físico en ranchería con consentimiento, sin red, con reinicio, batería limitada y cambio de usuario. Confirmar la atención por el canal institucional independiente.
- [ ] Validar textos y mediación con las comunidades, responsables y plazos con coordinación, y el procedimiento para cambiar de teléfono sin perder gestiones.
- [ ] Antes de habilitar cierre clínico, verificar rol profesional, fecha, evaluación, antropometría y adherencia. El cierre local actual no sirve como alta ni como indicador institucional de recuperación.

## Evidencia de ejecución

[GitHub Actions 51612000939](https://github.com/eabarriosTGC/NutriLaGuajira/actions/runs/51612000939) completó el contraste OMS y el análisis estático sin incidencias. Se aprobaron 369 pruebas, incluida la que marca y desmarca edema en el formulario Flutter, desmonta la pantalla, cierra y reabre SQLite y encuentra la obligación desde la cola sin evaluación guardada. El repositorio de prueba usa SQLite FFI. No se simuló un corte eléctrico durante una escritura ni se envió ningún SMS. La prueba de migración conserva una ficha al pasar desde v15.
