# Contraste: Resolución 2465 de 2016 vs. NutriLaGuajira

> **Actualización del 24 de diciembre de 2026**. El contenido inferior documenta la línea base histórica. Consultar [Decisión en campo](../docs/DECISION_CAMPO.md) para la clasificación P/T, los límites sin redondeo de pantalla y los avisos de la rama de ensayo.

**Fecha del contraste:** 2026-11-29
**Alcance:** niñas y niños menores de 5 años (0–59 meses), indicadores P/T,
T/E y P/E. No cubre 5–17 años, adultos ni gestantes.
**Naturaleza:** revisión técnica de trazabilidad. **No es una certificación
normativa ni reemplaza la revisión de un profesional de salud o del ente
territorial.**

---

## 1. Documentos oficiales descargados

| Documento | Páginas | Fuente | SHA-256 |
|---|---:|---|---|
| Resolución 2465 de 2016 | 47 | <https://www.icbf.gov.co/sites/default/files/resolucion_no._2465_del_14_de_junio_de_2016.pdf> | `5bd5c18f…d62b8f5` |
| Anexo Técnico 3 y 4 (gráficas) | 23 | <https://www.icbf.gov.co/sites/default/files/anexo_tecnico_3_y_4_resolucion_no._2465_de_2016.pdf> | `7587e6ba…98383b` |

Los PDF están en `nutrilaguajira/tool/normativa_co/`; los hashes completos y la
verificación están en el `README.md` de esa carpeta.

> **Nota sobre el anexo.** El Anexo Técnico 3 y 4 publicado por el Ministerio es
> un documento de **gráficas** (P/T, T/E, PC/E, IMC/E y P/E), no una tabla
> numérica LMS. La resolución adopta el patrón OMS 2006/2007 (Artículo 1) y la
> app toma los parámetros LMS de los archivos originales de la OMS. Por eso el
> contraste de datos se hace contra esos archivos, no contra una tabla numérica
> que el anexo no publica.

Para extraer el cuadro oficial:

```bash
cd nutrilaguajira
pdftotext -layout -f 11 -l 11 \
  tool/normativa_co/resolucion_2465_2016.pdf - | less
```

---

## 2. Lo que adopta la resolución

- **Patrón de referencia:** OMS 2006 y 2007 (Artículo 1).
- **Indicadores individuales < 5 años:** P/T, T/E y PC/E.
- **Indicadores poblacionales < 5 años:** IMC/E y P/E.
- **P/T:** indicador trazador para déficit **y exceso** de peso a nivel
  individual.
- **Perímetro del brazo (MUAC):** medida complementaria e independiente desde
  los 6 hasta los 59 meses; **< 11,5 cm** activa la ruta de desnutrición aguda
  (Resolución 5406 de 2015).
- **No menciona el edema** como criterio de clasificación.

Fuente: Resolución 2465 de 2016, Artículo 1, Cuadro No. 2 (p. 11) y párrafo
“Perímetro del brazo” (p. 11).

---

## 3. Contraste Peso/Talla (P/T)

Cuadro oficial (p. 11) frente a `NutricionService._clasificarPorZ`
(`lib/services/nutricion_service.dart:428-433`).

| Punto de corte oficial | Clasificación oficial | App | ¿Coincide? |
|---|---|---|---|
| `> +3` | Obesidad | `VERDE` | ❌ **no implementado** |
| `> +2 a ≤ +3` | Sobrepeso | `VERDE` | ❌ **no implementado** |
| `> +1 a ≤ +2` | Riesgo de sobrepeso | `VERDE` | ❌ **no implementado** |
| `≥ -1 a ≤ +1` | Peso adecuado para la talla | `VERDE` | ✅ |
| `≥ -2 a < -1` | Riesgo de desnutrición aguda | `AMARILLO` | ✅ |
| `< -2 a ≥ -3` | Desnutrición aguda **moderada** | `ROJO` | ⚠️ correcto en gravedad, **sin distinguir moderada** |
| `< -3` | Desnutrición aguda **severa** | `ROJO` | ⚠️ correcto en gravedad, **sin distinguir severa** |

**Hallazgo principal:** el semáforo actual solo modela el lado del **déficit**.
Un niño con Z = +2,5 (sobrepeso) o +3,5 (obesidad) recibe `VERDE` y no genera
ninguna alerta. Esto incumple la clasificación oficial de exceso de peso, que la
resolución considera parte del mismo indicador P/T.

**Segundo hallazgo:** la app agrupa “moderada” y “severa” en un solo `ROJO`.
Para reportes normativos conviene conservar la subcategoría (moderada/severa),
aunque la conducta de remisión sea la misma.

**Bordes:** la app redondea el Z a 2 decimales antes de clasificar (regla de
consistencia visual). En un valor como `-1,004` el redondeo lo lleva a `-1,00`
y lo clasifica `VERDE`, mientras una clasificación sin redondear lo pondría en
“riesgo”. Es una diferencia de borde conocida y documentada, no un error de
tabla.

---

## 4. Contraste Talla/Edad (T/E)

| Punto de corte oficial | Clasificación oficial | App | ¿Coincide? |
|---|---|---|---|
| `≥ -1` | Talla adecuada para la edad | Calcula Z, **no clasifica** | ⚠️ informativo |
| `≥ -2 a < -1` | Riesgo de talla baja | Calcula Z, **no clasifica** | ❌ no reportado |
| `< -2` | Talla baja para la edad / retraso en talla | Calcula Z, **no clasifica** | ❌ no reportado |

La app muestra el Z T/E en el resultado, el historial y el PDF, pero **no lo usa
para el semáforo ni para alertas**. Un niño con talla baja y P/T normal queda
`VERDE`. Es una decisión de alcance del prototipo (el semáforo se definió con
P/T + MUAC + edema), pero **no equivale a la clasificación antropométrica
completa** de la resolución.

---

## 5. Contraste Peso/Edad (P/E)

La resolución clasifica P/E **solo a nivel poblacional**. La app lo calcula como
dato informativo y no lo usa para el semáforo, lo cual es coherente con el uso
normativo.

| Punto de corte oficial | Clasificación oficial | App |
|---|---|---|
| `> +1` | No aplica (verificar IMC/E) | Calcula Z, no clasifica |
| `≥ -1 a ≤ +1` | Peso adecuado para la edad | Calcula Z, no clasifica |
| `≥ -2 a < -1` | Riesgo de desnutrición global | Calcula Z, no clasifica |
| `< -2` | Desnutrición global | Calcula Z, no clasifica |

No se detecta contradicción: la app **no** usa P/E para clasificar individuos.

---

## 6. Criterios complementarios: MUAC y edema

### 6.1 Perímetro del brazo (MUAC)

| Regla | Resolución 2465 | App | ¿Coincide? |
|---|---|---|---|
| Edad de aplicación | 6 a 59 meses | `>= 6` meses | ✅ |
| `< 11,5 cm` | Activa ruta de desnutrición aguda | `ROJO` | ✅ |
| `11,5–12,5 cm` | **No define** una banda de riesgo | `AMARILLO` | ➕ **regla local adicional** |
| `> 12,5 cm` | Sin hallazgo | `VERDE` | ✅ |

La banda amarilla de 11,5–12,5 cm es una decisión de seguridad del proyecto
(para priorizar seguimiento), pero **no proviene de la Resolución 2465**. Debe
declararse como criterio local en la documentación y en la capacitación.

### 6.2 Edema bilateral

La Resolución 2465 **no menciona el edema**. La app lo trata como `ROJO`
independiente del Z. Es un criterio clínico adicional (coherente con el manejo
integrado de la desnutrición aguda), pero **no es un criterio de la resolución**.
No contradice la norma; simplemente la excede.

---

## 7. Contraste de las tablas de referencia

La resolución adopta el patrón OMS 2006/2007. La app usa los archivos originales
de la OMS 2006 en formato LMS. Puntos de verificación (valores idénticos a los
`.xlsx` oficiales que están en `nutrilaguajira/tool/fuentes_who/`):

| Indicador | Clave | L | M | S |
|---|---|---:|---:|---:|
| P/T niño | 75,0 cm (longitud) | -0,3521 | 9,5032 | 0,08295 |
| P/T niña | 80,0 cm (longitud) | -0,3833 | 10,0891 | 0,08940 |
| T/E niño | 12 meses | 1,0000 | 75,7488 | 0,03137 |
| P/E niño | 12 meses | 0,0644 | 9,6479 | 0,10925 |

También se verificó que la fórmula LMS reproduce las columnas de DE publicadas
por la OMS (las diferencias son solo el redondeo a 0,1 de esas columnas). El
detalle de la verificación está en `nutrilaguajira/tool/fuentes_who/README.md`.

**Conclusión de datos:** no se encontró diferencia entre las tablas de la app y
el patrón OMS que adopta la resolución. La brecha está en la **lógica de
clasificación**, no en los valores de referencia.

Este contraste es **ejecutable**: `test/resolucion_2465_test.dart` fija los
bordes `-1,00`, `-1,01`, `-2,00`, `-2,01`, `-3,00` y `-3,01`, el MUAC
`11,4 / 11,5 / 12,5 / 12,6 cm`, el edema y la brecha de exceso de peso. Si
alguien cambia un umbral, la prueba falla y obliga a actualizar este documento.

---

## 8. Resumen de cumplimiento

| Elemento | Estado |
|---|---|
| Patrón de referencia OMS 2006 (LMS) | ✅ |
| P/T déficit (riesgo, moderada, severa) | ✅ (agrupado en amarillo/rojo) |
| P/T exceso (riesgo sobrepeso, sobrepeso, obesidad) | ❌ |
| Distinción moderada / severa | ❌ (ambas `ROJO`) |
| T/E (riesgo y talla baja) | ⚠️ solo cálculo informativo |
| P/E poblacional | ⚠️ solo cálculo informativo (uso correcto) |
| MUAC `< 11,5 cm` desde 6 meses | ✅ |
| MUAC 11,5–12,5 cm | ➕ criterio local, no normativo |
| Edema bilateral | ➕ criterio local/clínico, no normativo |
| PC/E | ❌ fuera de alcance |
| IMC/E | ❌ fuera de alcance |

**Veredicto:** la app es **normativamente parcial**. Es correcta para el
tamizaje de déficit agudo por P/T y para el MUAC `< 11,5 cm`, y sus tablas son
las oficiales. No puede presentarse todavía como “clasificación antropométrica
completa conforme a la Resolución 2465” porque no clasifica exceso de peso ni
T/E, y porque agrupa moderada y severa.

---

## 9. Acciones recomendadas (en orden)

1. **Agregar el lado del exceso en P/T** (`> +1`, `> +2`, `> +3`) con al menos
   dos estados nuevos: `RIESGO_SOBREPESO` y `EXCESO` (sobrepeso/obesidad), sin
   romper el semáforo de déficit.
2. **Conservar la subcategoría** `Desnutrición aguda moderada` vs `severa` en
   `evaluaciones` (campo nuevo o texto), aunque ambas sigan siendo `ROJO`.
3. **Clasificar T/E** como bandera secundaria: `riesgo de talla baja` y `talla
   baja`, visible en resultado/historial/PDF, sin cambiar el color del semáforo
   hasta que el equipo clínico lo apruebe.
4. **Nombrar las categorías con la terminología oficial** en reportes y PDF
   (Peso adecuado, Riesgo de desnutrición aguda, Desnutrición aguda moderada,
   Desnutrición aguda severa, Riesgo de sobrepeso, Sobrepeso, Obesidad).
5. **Declarar MUAC 11,5–12,5 y edema** como criterios locales del proyecto en
   “Acerca de”, guía del promotor y consentimiento.
6. **Evaluar PC/E e IMC/E** solo si el alcance clínico se amplía; hoy están
   fuera del prototipo.

---

## 10. Referencias en el código

| Regla | Archivo |
|---|---|
| Umbrales P/T y MUAC | `nutrilaguajira/lib/services/nutricion_service.dart:136-142` |
| Clasificación por Z | `nutrilaguajira/lib/services/nutricion_service.dart:428-433` |
| Clasificación por MUAC | `nutrilaguajira/lib/services/nutricion_service.dart:435-439` |
| Edema → ROJO | `nutrilaguajira/lib/services/nutricion_service.dart:405-410` |
| Etiquetas del semáforo | `nutrilaguajira/lib/services/nutricion_service.dart:12-14` |
| Tablas P/T y T/E–P/E | `nutrilaguajira/assets/who_referencia_pt.csv`, `…_edad.csv` |
| Fuentes y hashes OMS | `nutrilaguajira/tool/fuentes_who/README.md` |
| PDFs normativos | `nutrilaguajira/tool/normativa_co/` |
| Prueba ejecutable del contraste | `nutrilaguajira/test/resolucion_2465_test.dart` |
