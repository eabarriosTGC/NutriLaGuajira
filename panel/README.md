# NutriLaGuajira · Panel institucional

Prototipo de coordinación para una organización ficticia. Se genera una muestra determinista de 90 días en el navegador según la fecha de Colombia. Cada código representa un tamizaje ficticio con un caso de demostración. La ventana seleccionada filtra por la fecha del tamizaje, incluso en agenda. Las visitas vencidas son las abiertas de días anteriores. El resumen prioriza por semáforo y después por antigüedad de la cita.

## Prueba sugerida

1. En Resumen elige Maicao y revisa los últimos 30 días.
2. Abre Visitas vencidas y pulsa un código. Cambia de responsable, registra una intervención y reprograma la visita. Al salir de la lista de vencidas se actualizan los totales.
3. En Remisiones filtra por Pendiente y registra un acuse. Esto no cierra la visita.
4. En Brigadas revisa la distribución de casos. En Reportes descarga el CSV agregado.
5. Reiniciar demo borra las modificaciones de este navegador tras confirmar. La muestra se renueva al recargar en un nuevo día de Colombia.

## Límites de la vista previa

No incluye autenticación ni intercambio con Flutter. El perfil de coordinación es ilustrativo. Los cambios se mantienen en localStorage y no se comparten. No introducir datos reales. Esta versión no consulta Firestore ni incluye claves. Para conectar instituciones se requiere definir membresías, permisos y asignaciones verificadas por servidor. El nombre que figura en la agenda privada de un promotor no concede acceso. El panel tampoco representa una recomendación clínica.

## Desarrollo

Desde panel, ejecutar npm ci, npm test y npm run dev. Para producción local, npm run build genera out. La configuración de Vercel en la raíz solo publica panel/out. La rama de vista previa no cambia main.
