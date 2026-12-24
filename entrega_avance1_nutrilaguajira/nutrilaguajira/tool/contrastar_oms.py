import csv
from pathlib import Path
from generar_referencias_who import leer_xlsx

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
