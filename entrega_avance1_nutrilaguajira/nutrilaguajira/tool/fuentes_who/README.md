# Fuentes oficiales de las tablas OMS

Estos `.xlsx` son las descargas **originales** de los WHO Child Growth
Standards (2006). No se modifican: el script
[`../generar_referencias_who.py`](../generar_referencias_who.py) los lee y
escribe los CSV que embarca la app (`assets/who_referencia_pt.csv` y
`assets/who_referencia_edad.csv`).

## Origen

- Peso para la longitud/talla:
  <https://www.who.int/tools/child-growth-standards/standards/weight-for-length-height>
- Talla/Edad:
  <https://www.who.int/tools/child-growth-standards/standards/length-height-for-age>
- Peso/Edad:
  <https://www.who.int/tools/child-growth-standards/standards/weight-for-age>

## Archivos y SHA-256

```text
ccfd8e455141c9a39dd728d99b7d7e080a925b06ea4a4d7592229665713dba54  lhfa_boys_0-to-2-years_zscores.xlsx
a44ed06039e0a9dd6920e4a4d928395c541c9732662e49eacd489d2194ccc80d  lhfa_boys_2-to-5-years_zscores.xlsx
6757f5eb96b51ab5cdb4828105929c78b1fb3d73b0fd8fa65682ad9f60f8c083  lhfa_girls_0-to-2-years_zscores.xlsx
a976c56a6d36885cc32bf77c5539ca066e396ef2adad06011cd71d9eb0f0eb5c  lhfa_girls_2-to-5-years_zscores.xlsx
f8f5a77b944ff7a8c1524e76f9d33f8a93cc423d23c2e7f2b10ba6b96a428e69  wfa_boys_0-to-5-years_zscores.xlsx
01e9a6fda2f3723dbc74d3c86bfbfcb9f6d474367d1d7b4a804501a2debd2ef1  wfa_girls_0-to-5-years_zscores.xlsx
e838f4678547ba76399e6f57f0cfcceebb3894eb2b213003b43c014692cc76e8  wfh_boys_2-to-5-years_zscores.xlsx
5d1263d799e6a4fb1292d8ff83fed9e6d686e85353db441c18d9f4c36856a3f7  wfh_girls_2-to-5-years_zscores.xlsx
10158fa492315ae26d8ac993dbdb12e7b79cedf56e872ec6ba424644e5e29ad0  wfl_boys_0-to-2-years_zscores.xlsx
689ec4e19b9112de14f1715aa85e583f0a466fea3adc9ad966e32d87254f8084  wfl_girls_0-to-2-years_zscores.xlsx
```

Para verificarlos:

```bash
sha256sum tool/fuentes_who/*.xlsx
```

## Cómo regenerar

```bash
cd entrega_avance1_nutrilaguajira/nutrilaguajira
python3 tool/generar_referencias_who.py
```

Salida esperada:

```text
P/T: 484 filas
T/E + P/E: 240 filas
```

> **Nota normativa (Colombia).** La Resolución 2465 de 2016 adopta estos
> estándares. La app usa los parámetros LMS oficiales y los puntos de corte
> −1/−2/−3, pero la correspondencia exacta con el anexo de la resolución debe
> validarse antes de uso clínico.

## Revisión técnica del 24 de diciembre de 2026

Los diez libros archivados corresponden a WHO Child Growth Standards 2006. Los nombres, dominios de procedencia y sumas anteriores identifican los ejemplares concretos. La fecha exacta de descarga original no consta en los archivos del proyecto. La fecha de Git no demuestra cuándo se descargaron. Al actualizar, conservar por libro la URL final, fecha UTC de descarga, versión, hash y responsable.

Desde la raíz Flutter y con Python 3.10 o superior, ejecutar `python3 tool/contrastar_oms.py`. Este contraste usa las siete columnas SD de los cuatro libros wfl y wfh. No verifica pacientes ni sustituye el contraste con WHO Anthro.

## Instantánea OMS-2006-NLG-1

Identificador interno de la colección para menores de cinco años. Corresponde a la edición 2006 enlazada arriba. No se atribuye un número de revisión adicional a la OMS ni se incorpora la referencia 2007 para escolares. Desde la raíz Flutter, verificar fuentes y productos con `sha256sum -c tool/fuentes_who/OMS-2006-NLG-1.sha256`. Un cambio de libros o CSV requiere revisar las diferencias y publicar un manifiesto nuevo.
