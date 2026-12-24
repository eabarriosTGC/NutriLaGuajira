"""Compara dos perfiles RUTAS_GESTION_JSON en el equipo de coordinación."""
import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path
import re


def cargar(path):
    datos = json.loads(path.read_text(encoding='utf8'))
    if not datos['institucion'].strip() or not isinstance(datos['territorios'], dict):
        raise ValueError('Perfil institucional incompleto')
    return datos


def cambios(antes, despues):
    if antes['institucion'] != despues['institucion']:
        raise ValueError('Instituciones distintas')
    a, b = antes['territorios'], despues['territorios']
    resultado = []
    for zona in sorted(a.keys() | b.keys()):
        if not zona or zona.strip() != zona:
            raise ValueError('Territorio inválido')
        actual = b.get(zona)
        if zona in b:
            if not isinstance(actual, dict):
                raise ValueError('Usa el formato territorial v18')
            if not re.fullmatch(r'\+[1-9][0-9]{7,14}', actual['telefono']):
                raise ValueError('Teléfono inválido')
            for campo in ['version', 'aprobadoPor', 'vigenteDesde']:
                if not actual[campo].strip():
                    raise ValueError('Falta trazabilidad de la política')
            if datetime.fromisoformat(actual['vigenteDesde']).tzinfo is None:
                raise ValueError('Falta zona horaria')
            revision = actual['revisionMinutos']
            if type(revision) is not int or not 1 <= revision <= 525600:
                raise ValueError('Plazo de revisión inválido')
            for nivel in ('rojo', 'amarillo', 'apoyo'):
                fila = actual['plazos'][nivel]
                if (not isinstance(fila, list) or len(fila) != 3 or
                        any(type(v) is not int or not 0 <= v <= 525600 for v in fila)
                        or sorted(fila) != fila):
                    raise ValueError('Metas inválidas')
        if a.get(zona) != actual:
            if (isinstance(a.get(zona), dict) and actual and
                    a[zona]['version'] == actual['version']):
                raise ValueError('Una modificación requiere versión nueva')
            resultado.append(dict(territorio=zona, anterior=a.get(zona), nuevo=actual))
    if not resultado:
        raise ValueError('Sin cambios territoriales')
    return resultado


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for nombre in ('anterior', 'nuevo', 'acta'):
        parser.add_argument(nombre, type=Path)
    parser.add_argument('--responsable', required=True)
    parser.add_argument('--motivo', required=True)
    args = parser.parse_args()
    antes, despues = cargar(args.anterior), cargar(args.nuevo)
    if not args.responsable.strip() or not args.motivo.strip():
        parser.error('Responsable y motivo obligatorios')
    acta = dict(institucion=despues['institucion'], cambios=cambios(antes, despues),
                fechaUtc=datetime.now(timezone.utc).isoformat(),
                responsable=args.responsable, motivo=args.motivo,
                sha256=[hashlib.sha256(p.read_bytes()).hexdigest()
                        for p in [args.anterior, args.nuevo]])
    with args.acta.open('x', encoding='utf8') as archivo:
        json.dump(acta, archivo, ensure_ascii=False, indent=2)


if __name__ == '__main__':
    main()
