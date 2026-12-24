# Decisión en campo · prueba técnica para menores de cinco años

24 de diciembre de 2026 · Para revisión por nutrición, enfermería, coordinación y mediadores comunitarios. Probar con fichas ficticias. No es un protocolo aprobado.

## Cómo ensayar

1. Seleccionar una ficha de prueba de 18 meses. Antes de llenar las medidas, marcar edema bilateral. Comprobar que aparece el aviso local incluso sin señal y antes de guardar. Desmarcarlo si se trataba de una prueba.
2. En Visita domiciliaria, seleccionar dificultad para despertar y transporte no disponible. Deben aparecer la ruta urgente y la gestión del traslado. La alerta aporta contexto al promotor y no acredita que alguien haya recibido el aviso. Con mediación requerida se agrega una indicación para solicitar apoyo.
3. Seleccionar solo transporte no disponible. Debe ofrecer ayuda logística sin convertir la barrera en diagnóstico. Un valor sin evaluar no equivale a ausencia del signo. La prueba de apetito en texto libre no se interpreta automáticamente.
4. Con 18 meses, introducir 111 cm. Al guardar se solicita revisar edad y medida. La necesidad de actuar ante una alarma es independiente de completar la ficha. No sustituir valores para forzar el cálculo.
5. Abrir una evaluación guardada. Distinguir el semáforo de déficit, la categoría P/T y las señales privadas. Son dimensiones distintas. La vista histórica interpreta los datos registrados, no confirma el estado actual del niño.

## Referencias y decisiones

- [Resolución 2465 de 2016, cuadro 2, p. 11](https://www.minsalud.gov.co/Normatividad_Nuevo/Resolucion%202465%20de%202016.pdf). P/T se clasifica con el Z disponible antes de redondearlo para la pantalla. Se tolera ruido numérico inferior a 1e-12 cerca de enteros. Los límites exactos −3, −2, −1, +1, +2 y +3 corresponden respectivamente a moderada, riesgo de desnutrición, adecuado, adecuado, riesgo de sobrepeso y sobrepeso. El edema requiere evaluación clínica y se prioriza sobre la categoría de peso en pantalla.
- [Patrones OMS de peso por longitud y talla](https://www.who.int/tools/child-growth-standards/standards/weight-for-length-height). El repositorio ya contiene los diez libros de referencia de P/T, T/E y P/E. La verificación compara sus sumas con el inventario del repositorio y regenera los CSV. No equivale a una verificación independiente contra software clínico. La referencia usada es longitud de 45 a 110 cm antes de 24 meses y talla de 65 a 120 cm desde los 24 hasta los 59 meses.
- [Resolución 115 de 2026](https://minsalud.gov.co/Normatividad_Nuevo/Resolucion%20No%20115%20de%202026.pdf). La ruta de atención inmediata de la desnutrición aguda moderada y severa no se debe posponer a una sincronización. Las indicaciones locales son propuestas para revisión institucional. El rechazo de alimentos no se interpreta como resultado de una prueba clínica de apetito.
- El semáforo previo se conserva como indicador de déficit. La banda amarilla de perímetro braquial de 11,5 a 12,5 cm es una decisión local previa. T/E y P/E continúan informativos. No se validaron el cálculo de valores extremos frente a WHO Anthro, la postura real de medición ni la corrección de edad por prematuridad. No se recalculan ni reescriben registros antiguos.
- Pendiente de validación con la IPS la repetición de mediciones según instrumento y sensibilidad. La p. 22 de la Resolución 2465 contiene una diferencia entre la regla descrita y su ejemplo. No aplicar 100 g como umbral universal ni bloquear la atención.
- [Vigilancia del riesgo, INS](https://www.ins.gov.co/Noticias/Paginas/protocolo-vigilancia-salud-publica-riesgo-desnutricion.aspx). Separar riesgo (114) y desnutrición aguda (113). Antes de exportar, confirmar definiciones, periodicidad y excepciones, catálogos, versión e importación con la unidad notificadora. Ningún color equivale por sí solo a un caso notificado.

## Gobernanza propuesta para un piloto

| Dato | Acceso previsto | Límite |
| --- | --- | --- |
| Respuestas, notas y alertas de la entrevista | Profesional titular de la ficha | Sin copia automática de la entrevista en coordinación ni SMS |
| Remisión | Emisor y receptor autorizado | Revisar la instantánea de datos compartidos, incluida la observación del tamizaje |
| Asignación y resultado operativo | Equipo autorizado según rol | Acuse, visita, atención verificada y cierre requieren evidencia separada |
| Investigación | Equipo autorizado con protocolo aprobado | Solo información agregada y revisada por riesgo de reidentificación |

Antes de cualquier uso nominal, acordar responsables de tratamiento, finalidad, autorización y explicación comprensible para familias, custodios, plazos por tipo de registro y copia, revocación de acceso, rectificación, borrado y manejo de incidentes. No hay un plazo aprobado ni eliminación automática en esta entrega. Validar con las comunidades el idioma, la figura de acompañamiento elegida por la familia y el consentimiento para registrar su papel. No atribuir validación cultural a textos provisionales.

Para el panel, contar intentos y confirmaciones de sincronización por separado. Medir el tiempo desde la última evaluación por comunidad con fecha de corte y distinguir falta de conectividad de falta de atención. Definir el denominador de remisiones cerradas solo tras enlazar casos autorizados con sus remisiones. Registrar por separado los campos faltantes y los marcados sin evaluar.

## Comprobación reproducible de las tablas P/T

Desde la carpeta de Flutter, el siguiente contraste reconstruye los pesos de las siete columnas SD de cada fila, desde −3 hasta +3. Compara el CSV que embarca la app con los valores publicados a una cifra decimal en los cuatro libros de peso por talla y longitud incluidos. En esta ejecución coincidieron las 484 filas y las 3388 comparaciones quedaron dentro de 0,05 kg de diferencia por redondeo. Ese margen corresponde a las columnas impresas del libro y **no** es un criterio de repetición de medidas en campo. Este control no cubre interpolación, Z extremos ni validación de pacientes.

```bash
python3 - <<'PY'
import csv
from pathlib import Path
from tool.generar_referencias_who import leer_xlsx

with open('assets/who_referencia_pt.csv', encoding='utf-8') as archivo:
    filas = csv.DictReader(x for x in archivo if not x.startswith('#'))
    tabla = {(r['sexo'], float(r['talla_cm']), r['tipo']):
             tuple(float(r[k]) for k in 'lms') for r in filas}
assert len(tabla) == 484
errores = []
for libro in Path('tool/fuentes_who').glob('wf[lh]*xlsx'):
    sexo = 'M' if 'boys' in libro.name else 'F'
    for fila in leer_xlsx(libro.name)[1:]:
        l, m, s = tabla.pop((sexo, float(fila[0]), libro.name[2].upper()))
        for z, valor in zip(range(-3, 4), fila[4:11], strict=True):
            peso = m * (1 + l*s*z)**(1/l)
            errores.append(abs(peso - float(valor)))
assert not tabla and len(errores) == 3388 and max(errores) <= 0.050000001
print(len(errores), 'comparaciones verificadas')
PY
```
