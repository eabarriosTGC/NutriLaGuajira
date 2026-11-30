#!/usr/bin/env python3
"""Convierte las tablas oficiales OMS (xlsx) a los CSV que embarca la app.

No requiere dependencias externas: lee el .xlsx como ZIP + XML.

Fuentes (WHO Child Growth Standards, 2006), descargadas de
https://www.who.int/tools/child-growth-standards/standards :
  - weight-for-length-height: wfl_*_0-to-2-years_zscores.xlsx
                               wfh_*_2-to-5-years_zscores.xlsx
  - length-height-for-age:     lhfa_*_0-to-2-years_zscores.xlsx
                               lhfa_*_2-to-5-years_zscores.xlsx
  - weight-for-age:            wfa_*_0-to-5-years_zscores.xlsx

Genera:
  assets/who_referencia_pt.csv    sexo,talla_cm,tipo,l,m,s
  assets/who_referencia_edad.csv  indice,sexo,edad_meses,l,m,s

Uso (desde la raíz de nutrilaguajira/):
  python3 tool/generar_referencias_who.py
"""

import csv
import math
import os
import re
import zipfile
import xml.etree.ElementTree as ET

NS = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
BASE = os.path.join(os.path.dirname(__file__), "fuentes_who")
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Percentiles 3 y 97 de la normal estándar (z = ±1.880793608...).
Z_P3 = -1.8807936081512509
Z_P97 = 1.8807936081512509


def _col(ref):
    letras = re.match(r"([A-Z]+)", ref).group(1)
    n = 0
    for ch in letras:
        n = n * 26 + (ord(ch) - 64)
    return n - 1


def leer_xlsx(nombre):
    """Devuelve la primera hoja como lista de filas de texto."""
    ruta = os.path.join(BASE, nombre)
    with zipfile.ZipFile(ruta) as z:
        compartidas = []
        if "xl/sharedStrings.xml" in z.namelist():
            raiz = ET.fromstring(z.read("xl/sharedStrings.xml"))
            for si in raiz.findall(f"{NS}si"):
                compartidas.append("".join(t.text or "" for t in si.iter(f"{NS}t")))
        hoja = sorted(
            n for n in z.namelist() if re.match(r"xl/worksheets/sheet\d+\.xml", n)
        )[0]
        raiz = ET.fromstring(z.read(hoja))
        filas = []
        for fila in raiz.iter(f"{NS}row"):
            celdas = {}
            for c in fila.findall(f"{NS}c"):
                tipo = c.get("t")
                v = c.find(f"{NS}v")
                inline = c.find(f"{NS}is")
                if tipo == "s" and v is not None:
                    valor = compartidas[int(v.text)]
                elif tipo == "inlineStr" and inline is not None:
                    valor = "".join(t.text or "" for t in inline.iter(f"{NS}t"))
                elif v is not None:
                    valor = v.text
                else:
                    continue
                celdas[_col(c.get("r"))] = valor
            if celdas:
                filas.append([celdas.get(i, "") for i in range(max(celdas) + 1)])
        return filas


def lms(filas):
    """Filas xlsx -> {clave: (L, M, S)} (la primera fila es el encabezado)."""
    salida = {}
    for fila in filas[1:]:
        if len(fila) < 4 or not fila[0].strip():
            continue
        clave = fila[0].strip()
        salida[clave] = (float(fila[1]), float(fila[2]), float(fila[3]))
    return salida


def num(valor):
    """Formato estable y sin ruido binario (hasta 10 cifras significativas)."""
    texto = f"{valor:.10g}"
    return "0" if texto == "-0" else texto


def percentil(l, m, s, z):
    if abs(l) < 1e-12:
        return m * math.exp(s * z)
    return m * (1.0 + l * s * z) ** (1.0 / l)


def escribir_pt():
    filas = []
    for sexo, archivo_l, archivo_h in (
        ("M", "wfl_boys_0-to-2-years_zscores.xlsx", "wfh_boys_2-to-5-years_zscores.xlsx"),
        ("F", "wfl_girls_0-to-2-years_zscores.xlsx", "wfh_girls_2-to-5-years_zscores.xlsx"),
    ):
        # tipo L = longitud (0-23 meses); tipo H = talla (24-59 meses).
        for tipo, archivo in (("L", archivo_l), ("H", archivo_h)):
            for talla, (l, m, s) in lms(leer_xlsx(archivo)).items():
                filas.append((sexo, float(talla), tipo, l, m, s))
    filas.sort(key=lambda f: (f[0], f[2], f[1]))

    destino = os.path.join(RAIZ, "assets", "who_referencia_pt.csv")
    with open(destino, "w", newline="", encoding="utf-8") as f:
        f.write("# WHO Child Growth Standards (2006) - Peso para la longitud/talla (P/T).\n")
        f.write("# Fuente: https://www.who.int/tools/child-growth-standards/standards/weight-for-length-height\n")
        f.write("# Formato LMS oficial (L, M, S). Generado por tool/generar_referencias_who.py\n")
        f.write("# tipo: L = longitud (0-23 meses, wfl); H = talla (24-59 meses, wfh).\n")
        w = csv.writer(f)
        w.writerow(["sexo", "talla_cm", "tipo", "l", "m", "s"])
        for sexo, talla, tipo, l, m, s in filas:
            w.writerow([sexo, num(talla), tipo, num(l), num(m), num(s)])
    return filas


def tabla_por_edad(sexo):
    """Devuelve {indice: {mes: (L,M,S)}} con los cortes oficiales por edad."""
    if sexo == "M":
        f0, f2, wfa = (
            "lhfa_boys_0-to-2-years_zscores.xlsx",
            "lhfa_boys_2-to-5-years_zscores.xlsx",
            "wfa_boys_0-to-5-years_zscores.xlsx",
        )
    else:
        f0, f2, wfa = (
            "lhfa_girls_0-to-2-years_zscores.xlsx",
            "lhfa_girls_2-to-5-years_zscores.xlsx",
            "wfa_girls_0-to-5-years_zscores.xlsx",
        )
    te = {}
    for mes, valor in lms(leer_xlsx(f0)).items():
        if int(mes) <= 23:  # longitud acostada
            te[int(mes)] = valor
    for mes, valor in lms(leer_xlsx(f2)).items():
        if 24 <= int(mes) <= 60:  # talla de pie
            te[int(mes)] = valor
    pe = {int(mes): valor for mes, valor in lms(leer_xlsx(wfa)).items() if int(mes) <= 60}
    return {"T/E": te, "P/E": pe}


def escribir_edad():
    filas = []
    for sexo in ("M", "F"):
        for indice, valores in tabla_por_edad(sexo).items():
            for mes, (l, m, s) in valores.items():
                if mes > 59:
                    continue
                filas.append((indice, sexo, mes, l, m, s))
    filas.sort(key=lambda f: (f[0], f[1], f[2]))

    destino = os.path.join(RAIZ, "assets", "who_referencia_edad.csv")
    with open(destino, "w", newline="", encoding="utf-8") as f:
        f.write("# WHO Child Growth Standards (2006) - Talla/Edad (T/E) y Peso/Edad (P/E).\n")
        f.write("# Fuente: https://www.who.int/tools/child-growth-standards/standards/length-height-for-age\n")
        f.write("#         https://www.who.int/tools/child-growth-standards/standards/weight-for-age\n")
        f.write("# Formato LMS oficial (L, M, S). Generado por tool/generar_referencias_who.py\n")
        w = csv.writer(f)
        w.writerow(["indice", "sexo", "edad_meses", "l", "m", "s"])
        for indice, sexo, mes, l, m, s in filas:
            w.writerow([indice, sexo, mes, num(l), num(m), num(s)])
    return filas


def escribir_curvas():
    """Imprime la constante Dart de curvas P3/P50/P97 (meses 0,3,...,60)."""
    edades = [0, 3, 6, 9, 12, 18, 24, 36, 48, 60]
    lineas = []
    for indice in ("talla_edad", "peso_edad"):
        clave = "T/E" if indice == "talla_edad" else "P/E"
        for sexo in ("M", "F"):
            valores = tabla_por_edad(sexo)[clave]
            for mes in edades:
                l, m, s = valores[mes]
                lineas.append(
                    "    CurvaReferencia(\n"
                    f"      indice: '{indice}',\n"
                    f"      sexo: '{sexo}',\n"
                    f"      edadMeses: {mes},\n"
                    f"      p3: {num(percentil(l, m, s, Z_P3))},\n"
                    f"      p50: {num(m)},\n"
                    f"      p97: {num(percentil(l, m, s, Z_P97))},\n"
                    "    ),"
                )
    print("\n".join(lineas))


def main():
    pt = escribir_pt()
    edad = escribir_edad()
    print(f"P/T: {len(pt)} filas")
    print(f"T/E + P/E: {len(edad)} filas")


if __name__ == "__main__":
    main()
