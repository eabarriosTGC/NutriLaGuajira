# Estrategia de articulación intersectorial — NutriLaGuajira

> Documento de posicionamiento y encaje institucional. **No es especificación técnica**:
> orienta el roadmap, prioriza módulos y define con quién se valida cada decisión.
> Registrado el 2026-11-29 a partir de la definición estratégica del equipo.
> Referencia técnica vigente: `odd/tasks/ui-offline-8-modulos.md`.

## 1. La tesis

NutriLaGuajira **no** debe presentarse como "una app para promotores". Debe presentarse como
**una herramienta de articulación intersectorial** que captura tamizaje en territorio disperso,
sin señal, y lo convierte en información accionable para decidir.

El problema que resuelve es el mismo para todos los actores del ecosistema: **capturar el dato en
la ranchería sin red y convertirlo en una decisión de salud**. La diferencia no está en la función
—el semáforo Verde/Amarillo/Rojo y la cinta MUAC ya existen en campo— sino en que digitaliza un
flujo que el personal de enfermería **ya comprende y ya ejecuta**, sin el retardo de semanas del
flujo de papel.

## 2. Los cuatro actores y su rol

### 🎓 Uniguajira — socio académico y de validación en territorio
Ya tiene Enfermería y Nutrición y Dietética con registro calificado, política de regionalización
hacia Uribia, Manaure y Maicao, y prácticas/movilidades en esos territorios.

- **Práctica formativa**: estudiantes usan la app en práctica comunitaria en lugar de fichas de
  papel. Estandariza la calidad del dato desde la formación.
- **Investigación aplicada**: caso de estudio para tesis y pasantías — validez de herramientas
  digitales en contexto Wayuu, usabilidad en campo, adherencia al seguimiento.
- **Validación clínica y cultural**: que los flujos, el lenguaje y las alertas sean culturalmente
  pertinentes (cómo se comunica un caso ROJO a una familia Wayuu, cómo entra el mediador
  intercultural).
- **Aporte normativo**: marco de la Resolución 2465 de 2016 y directrices de la Resolución 115 de
  2026 para que puntos de corte y alertas sean normativamente correctos.

### 🏥 Enfermería comunitaria y brigadas — el usuario operativo directo
Ya usan semáforo de prioridad y cinta MUAC en campo.

- **Reemplaza el registro manual con offline-first**: llega a la ranchería, toma peso/talla/MUAC,
  usa la app. Z-score inmediato, semáforo sin internet. Elimina el retardo de semanas y los errores
  de transcripción.
- **Alerta en el momento crítico**: caso ROJO (desnutrición aguda severa o edema) → SMS o alerta
  lista para sincronizar apenas haya señal. En brigadas, el tiempo entre detección y derivación es
  determinante.
- **Seguimiento domiciliario**: historial, tendencia (mejorando / estable / en riesgo) y
  priorización de visitas de control de crecimiento y desarrollo.

### 🤝 Fundaciones y ONG — el socio para escalar y sostener
Save the Children (VenEsperanza, 20 salas de lactancia), Fundación Baylor Colombia (IPS en Uribia),
Banco de Alimentos La Guajira: ya operan en territorio con búsqueda activa de desnutrición.

- **Monitoreo y reporte**: evidencia de resultados para donantes y para coordinación con el Estado.
  Reportes consolidados CSV/PDF ya existentes; la sincronización con Firestore alimenta un panel
  central con niños tamizados, casos ROJOS y rancherías. Menos carga administrativa, mejor rendición
  de cuentas.
- **Canal de búsqueda activa**: instrumento estándar de los barridos, con cada caso georreferenciado
  y con plan de seguimiento en lugar de una ficha que se pierde.
- **Articulación con el sector salud**: punto de encuentro entre la fundación que detecta el caso en
  la ranchería y el centro de salud / IPS que debe atenderlo. El reporte georreferenciado y la
  alerta SMS son ese puente operativo.

### 🛠️ El equipo de desarrollo — soporte y continuidad
Mantiene la app, entrena usuarios, ajusta flujos según feedback y garantiza que la arquitectura
offline-first siga funcionando.

## 3. El marco: piloto de vigilancia nutricional digital comunitaria

No "yo les doy una app", sino un **piloto con roles claros**:

| Rol | Quién | Qué aporta |
|---|---|---|
| Validación clínica, cultural y metodológica | Uniguajira | Primeros usuarios y evaluadores; marco normativo (Res. 2465/2016, Res. 115/2026) |
| Operación en campo | Enfermería y brigadas | Usuarios directos de tamizaje y seguimiento; definen usabilidad real (sol, prisa, gama baja) |
| Financiación, escala y sostenibilidad | Fundaciones y ONG | Logística, cobertura territorial, conexión comunitaria; reciben trazabilidad y reportes |
| Desarrollo y soporte técnico | Equipo NutriLaGuajira | Mantenimiento, capacitación, ajuste de flujos, continuidad del offline-first |

## 4. El ecosistema digital real (verificado)

> **Corrección de registro.** Una versión anterior de este documento afirmaba que el INS opera en La
> Guajira una app llamada *Nutrisalud*, en wayuunaiki y español. **Esa afirmación era falsa** y fue
> retirada el 2026-11-29 tras verificación. Se deja constancia porque el resto de §4 y §6 dependía
> de ella. No existe evidencia de ninguna app móvil oficial del INS con ese nombre.

Lo que sí está documentado y es citable:

| Instrumento | Qué es | Implicación para NutriLaGuajira |
|---|---|---|
| **SIVIGILA** | Sistema oficial de vigilancia en salud pública del INS. La desnutrición aguda moderada y severa en 0–59 meses se notifica con la ficha **código INS 113**. | Es el destino natural del dato. NutriLaGuajira **no lo reemplaza**: lo alimenta. |
| **SISVAN Web** | Vigilancia del estado nutricional sobre patrones de crecimiento OMS 2006, con indicadores agregados. | Es reporte, no captura en campo. |
| **VBC / REVCOM** | Vigilancia Basada en la Comunidad: Red Comunitaria de Salud **“Sin Fronteras”** (Maicao) y **REVCOM**, con ~150 promotores del Hospital de Nazaret en la Serranía de la Macuira; articuladas con INS, OIM, Secretaría de Salud Departamental y AECID, más convenio INS–Gobernación de La Guajira. | **La línea más cercana y el mejor punto de entrada**: son promotores haciendo detección en territorio, hoy con procesos manuales y reporte posterior. |
| **Resolución 2465 de 2016** | Adopta indicadores antropométricos, patrones de referencia y **puntos de corte** OMS 2006/2007 para menores de 18 años. | Fija normativamente los cortes del motor: es verificable y citable, no una convención nuestra. |
| **Resolución 115 de 2026** | Manejo hospitalario y ambulatorio, criterios de egreso y seguimiento del niño de 0–59 meses. | Define el seguimiento que la app debe poder reflejar. |

### Posicionamiento correcto

No competimos contra una app oficial inexistente. Competimos contra **papel y reporte diferido**.
El ecosistema real son plataformas de escritorio/web (Sivigila, SISVAN) y una red comunitaria que
todavía depende de procesos manuales. **Ahí está el hueco**, y es más defendible que la comparación
contra un competidor imaginario.

La diferenciación real es: móvil, **offline-first radical**, cálculo local del Z-score y diseño para
el flujo del promotor en la ranchería — no para el reporte administrativo posterior.

### Acción antes de escalar

Mapear en concreto **cómo notifica hoy la red REVCOM/VBC** (qué ficha, quién la digita, en qué
plazo) y exportar en un formato que SIVIGILA/SISVAN puedan consumir, en lugar de crear una isla de
información. La interoperabilidad ya tiene documento propio en el repo
(`entrega_avance1_nutrilaguajira/ROADMAP_INTEROPERABILIDAD.md`): hay que reconciliar ambos.

## 5. Qué significa esto para el producto (implicaciones concretas)

Lo anterior **no reemplaza** los 8 módulos en curso; los justifica y les fija prioridad y criterio
de aceptación institucional.

| Capacidad | A quién sirve | Consecuencia de diseño |
|---|---|---|
| Curvas OMS **oficiales** (hoy DEMO) | Uniguajira (validez clínica) | Bloqueante para validación académica. La curva DEMO sirve para demo, **no** para piloto con estudiantes. |
| Barra de progreso + tendencia | Enfermería (seguimiento domiciliario) | Es exactamente la herramienta de priorización de visitas que nombran las brigadas. |
| Línea de tiempo del niño | Enfermería + Uniguajira | Evidencia de adherencia y de continuidad del cuidado; insumo de investigación. |
| Mapa georreferenciado por ranchería | Fundaciones (búsqueda activa) + IPS | Es el puente operativo fundación → centro de salud. Sin georreferencia, el barrido se pierde. |
| Alto contraste | Enfermería (sol, exteriores) | Usabilidad en campo es criterio de adopción, no adorno. |
| Semáforo con pictogramas y lenguaje claro | Enfermería + familias | Pertinencia cultural y comunicación del caso ROJO a la familia. |
| Tarjeta de estado de sincronización | Todos | Confianza en el dato: sin ella nadie confía en el offline. |
| Dashboard de inicio | Enfermería (uso diario) | Reduce fricción del usuario operativo que trabaja con prisa. |
| **Panel central de fundación** | Fundaciones | **No** lo cubre el dashboard local: requiere Firestore. Es alcance aparte. |

## 6. Brechas reconocidas (no autoradas todavía)

Separadas a propósito para no inflar el alcance sin decisión:

1. **Wayuunaiki / i18n**: la app no tiene internacionalización. Sigue siendo válida como brecha de
   pertinencia cultural ante Uniguajira —pero **no** porque un competidor ya lo tenga: no hay tal
   competidor identificado.
2. **Panel central para fundaciones**: el dashboard del Módulo 5 es local; el reporte agregado a
   donantes vive en la nube (Firestore), y no se debe mezclar con la regla "UI lee solo SQLite".
3. **Export interoperable con SIVIGILA / SISVAN**: acordar formato tras el mapeo de §4. La ficha
   INS 113 es la referencia de campos a cubrir.
4. **Verificación normativa de puntos de corte**: contrastar los umbrales del motor
   (Z P/T −3 / −2 / −1, MUAC 11.5 / 12.5 cm, edema) contra los anexos de la **Res. 2465/2016** y los
   criterios de la **Res. 115/2026**, antes de un piloto con estudiantes. La Res. 2465 es pública y
   trae las tablas: es contrastable, no una opinión.
5. **Curvas OMS oficiales (bloqueante de §5)**: la curva DEMO de `who_curvas_referencia` no sirve
   para validación académica. Fuentes concretas para reemplazarla: anexo de patrones de la
   Res. 2465/2016, gráficas de patrones de crecimiento del Minsalud (OMS 2006) y el generador de
   curvas de la línea de desnutrición de UNICEF Colombia.
6. **Gobierno del dato en comunidades Wayuu**: consentimiento, custodia y anonimización antes de
   compartir con fundaciones o el Estado. No está definido en el repo.

## 7. Pendiente ofrecido

Queda ofrecido y no ejecutado: un **documento de propuesta de articulación de una página** para
presentar a Uniguajira o a una fundación, con roles y piloto mínimo viable.

## 8. Párrafo de antecedentes (listo para informe o propuesta)

> En Colombia la vigilancia del estado nutricional infantil se sostiene sobre dos sistemas del
> Instituto Nacional de Salud: el **SIVIGILA**, que notifica la desnutrición aguda moderada y severa
> en menores de 59 meses mediante la ficha código INS 113, y el **SISVAN**, que produce indicadores
> agregados a partir de los patrones de crecimiento de la OMS 2006. La clasificación antropométrica
> está normada por la **Resolución 2465 de 2016**, que adopta indicadores, patrones de referencia y
> puntos de corte, y el seguimiento del niño por la **Resolución 115 de 2026**. En La Guajira, la
> detección en territorio se apoya además en la **Vigilancia Basada en la Comunidad (VBC)**, con
> redes comunitarias como “Sin Fronteras” en Maicao y REVCOM en la Serranía de la Macuira,
> articuladas con el INS, la OIM y la Secretaría de Salud Departamental. Estos sistemas son
> plataformas de escritorio o web orientadas al reporte: la captura primaria en la ranchería sigue
> dependiendo de planillas y de un reporte posterior, con la demora y la pérdida de trazabilidad que
> eso implica en territorio disperso y sin conectividad. **NutriLaGuajira** se propone como
> complemento operativo de ese ecosistema —no como sustituto—: una herramienta móvil
> *offline-first*, con cálculo local del Z-score y clasificación por semáforo en el punto de
> atención, cuyos datos pueden exportarse para alimentar los sistemas oficiales de vigilancia.

### Fuentes verificadas (2026-11-29)

- INS — Protocolo de vigilancia en salud pública: *Desnutrición aguda en menores de 5 años*, v8
  (2024). https://doi.org/10.33610/QKVK5949
- INS — Ficha de notificación código 113, desnutrición en menores de 5 años.
  https://www.ins.gov.co/Direcciones/Vigilancia/sivigila/FichasdeNotificacion/
- Minsalud — Resolución 2465 de 2016 (indicadores, patrones y puntos de corte).
  https://www.icbf.gov.co/sites/default/files/resolucion_no._2465_del_14_de_junio_de_2016.pdf
- Minsalud — Resolución 115 de 2026.
  https://www.minsalud.gov.co/Normatividad_Nuevo/Resolucion%20No%20115%20de%202026.pdf
- Minsalud — Gráficas de patrones de crecimiento en niños y adolescentes (OMS 2006).
  https://www.minsalud.gov.co/salud/Paginas/primera-infancia-patrones-crecimiento-ninos-adolescentes.aspx
- OIM Colombia — VBC en La Guajira: Red “Sin Fronteras” (Maicao) y REVCOM (Macuira).
  https://colombia.iom.int/es/news/vigilancia-epidemiologica-comunitaria-una-red-que-salva-vidas-en-la-guajira
- INS — Convenio de cooperación y asistencia técnica con La Guajira.
  https://www.ins.gov.co/Noticias/Paginas/INS-firma-convenio-de-cooperaci%C3%B3n-y-asistencia-t%C3%A9cnica-con-La-Guajira.aspx
- UNICEF Colombia — Generador de curvas de indicadores (línea de desnutrición).
  https://lineamientodesnutricion.unicef.org.co/curvas
