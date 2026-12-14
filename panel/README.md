# NutriLaGuajira · Panel institucional

## Demostración pública

Prototipo de coordinación para una organización ficticia. Se genera una muestra determinista de 90 días en el navegador según la fecha de Colombia. Cada código representa un tamizaje ficticio con un caso de demostración. La ventana seleccionada filtra por la fecha del tamizaje, incluso en agenda. Las visitas vencidas son las abiertas de días anteriores. El resumen prioriza por semáforo y después por antigüedad de la cita.

## Prueba sugerida

1. En Resumen elige Maicao y revisa los últimos 30 días.
2. Abre Visitas vencidas y pulsa un código. Cambia de responsable, registra una intervención y reprograma la visita. Al salir de la lista de vencidas se actualizan los totales.
3. En Remisiones filtra por Pendiente y registra un acuse. Esto no cierra la visita.
4. En Brigadas revisa la distribución de casos. En Reportes descarga el CSV agregado.
5. Reiniciar demo borra las modificaciones de este navegador tras confirmar. La muestra se renueva al recargar en un nuevo día de Colombia.

## Límites de la demo pública

No incluye autenticación ni intercambio con Flutter. El perfil de coordinación es ilustrativo. Los cambios se mantienen en localStorage y no se comparten. No introducir datos reales. Esta versión no consulta Firestore ni incluye claves. Para conectar instituciones se requiere definir membresías, permisos y asignaciones verificadas por servidor. El nombre que figura en la agenda privada de un promotor no concede acceso. El panel tampoco representa una recomendación clínica.

## Desarrollo

Desde panel, ejecutar npm ci, npm test y npm run dev. Para producción local, npm run build genera out. La configuración de Vercel en la raíz solo publica panel/out. La rama de vista previa no cambia main.

## Vista privada de Firebase

La rama feat/panel-firebase activa el modo de consulta únicamente en el entorno Preview de Vercel. En el proyecto conectado a GitHub, la protección de Vercel es independiente del ingreso por correo y contraseña de Firebase. La URL pública de demostración sigue usando el conjunto ficticio de otro proyecto. No mezclar los dos entornos.

1. En Android sincroniza la cuenta y revisa la última subida confirmada.
2. En la vista privada utiliza el mismo correo y contraseña. La app web envía las credenciales directamente a Firebase Auth. La contraseña no pasa por una función de Vercel. La sesión del panel se mantiene en memoria y se descarta a los 15 minutos, al salir o al recargar.
3. Comprueba los tamizajes por fecha y color. La agenda usa todo el historial, independientemente del filtro. Usa Actualizar tras una nueva subida. Un movimiento no confirmado en el teléfono aún puede faltar.
4. Si la agenda tiene versiones incompatibles, revisa los dispositivos de origen. La consulta excluye esas fichas. La app interpreta las citas sin zona horaria como hora local de Colombia.
5. Cierra sesión antes de cambiar de usuario.

El panel solicita por REST solo campos seleccionados de evaluaciones y seguimientos bajo el UID autenticado. La respuesta se resume en el navegador. Se piden páginas de hasta 200 documentos y se interrumpe la operación si se exceden 100 páginas por colección. Cada actualización vuelve a leer el historial y puede generar costos de lectura. No existen escrituras ni permisos administrativos en esta integración. El acceso efectivo depende de las reglas de Firestore desplegadas. Revisarlas antes de usar datos identificables.

Configuración de compilación en panel/next.config.mjs. La vista previa usa el identificador público del cliente Firebase disponible en la configuración Android del mismo proyecto si no se define NUTRI_FIREBASE_WEB_KEY. Se recomienda una clave de cliente web específica de Firebase para este entorno antes del piloto. Se incorpora al cliente y debe ser una clave pública para Firebase, nunca una credencial de servicio. Si hay restricciones exclusivas de Android se requiere una clave web permitida. En desarrollo local se activa con NUTRI_FIREBASE_WEB_KEY y npm run dev. Las compilaciones de producción siguen sirviendo la demostración.

Las pruebas unitarias se ejecutan con npm test. Cubren paginación, aislamiento, estados de visitas, respuestas denegadas y datos simulados. Para pruebas de acceso entre cuentas usar exclusivamente usuarios ficticios y emuladores. No habilitar acceso a todas las carpetas de promotores para construir indicadores institucionales. Los roles, las asignaciones entre usuarios y la consulta de remisiones permanecen fuera de esta vista.
