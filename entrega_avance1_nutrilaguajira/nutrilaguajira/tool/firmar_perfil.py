"""Firmar o verificar perfiles y actas en el equipo de coordinación."""
import argparse
import base64
import getpass
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey, Ed25519PublicKey

from cambio_sla import cambios
from supervisar import b64


def preparar(perfil, acta, anterior):
    p = json.loads(perfil.read_bytes())
    if p['tipo'] != 'NLG-PERFIL-1' or type(p['secuencia']) is not int or p['secuencia'] < 1:
        raise ValueError('Tipo o secuencia inválidos')
    vence = datetime.fromisoformat(p['vence'].replace('Z', '+00:00'))
    if vence <= datetime.now(timezone.utc) or not p['coordinacion'].strip():
        raise ValueError('Verifique vigencia y responsable')
    org = p['rutas']['institucion']
    cambios({'institucion': org, 'territorios': {}}, p['rutas'])
    for uid, zonas in p['usuarios'].items():
        if not uid or not isinstance(zonas, list) or not set(zonas) <= p['rutas']['territorios'].keys():
            raise ValueError('Ámbito desconocido')
    for zona, supervisor in p['supervisores'].get(org, {}).items():
        if zona not in p['rutas']['territorios'] or not supervisor['uid'].strip():
            raise ValueError('Supervisor sin ámbito')
        Ed25519PublicKey.from_public_bytes(base64.urlsafe_b64decode(supervisor['publica']))
    if not isinstance(p['revocadas'], list):
        raise ValueError('Registro de revocación obligatorio')
    if anterior:
        previo = json.loads(anterior.read_bytes())
        if (previo['rutas']['institucion'] != org or previo['secuencia'] >= p['secuencia']
                or not set(previo['revocadas']) <= set(p['revocadas'])):
            raise ValueError('Retroceso o revocaciones omitidas')
        if previo['rutas'] != p['rutas']:
            esperado = cambios(previo['rutas'], p['rutas'])
            if not acta or json.loads(acta.read_bytes())['cambios'] != esperado:
                raise ValueError('Falta el acta correspondiente al cambio de rutas')
    elif p['secuencia'] != 1:
        raise ValueError('Aporte el JSON anterior de la institución')
    if acta:
        registro = json.loads(acta.read_bytes())
        if registro['institucion'] != org:
            raise ValueError('Acta de otra institución')
        p['actaSha256'] = hashlib.sha256(acta.read_bytes()).hexdigest()
    return json.dumps(p, separators=(',', ':'), ensure_ascii=False).encode()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('perfil', type=Path)
    parser.add_argument('--anterior', type=Path)
    parser.add_argument('--acta', type=Path)
    parser.add_argument('--privada', type=Path)
    parser.add_argument('--salida', type=Path)
    parser.add_argument('--verificar', metavar='PUBLICA')
    args = parser.parse_args()
    if args.verificar:
        data, sig = map(base64.urlsafe_b64decode, args.perfil.read_text().strip().split('.'))
        Ed25519PublicKey.from_public_bytes(base64.urlsafe_b64decode(args.verificar)).verify(sig, data)
        p = json.loads(data)
        if args.acta and p.get('actaSha256') != hashlib.sha256(args.acta.read_bytes()).hexdigest():
            parser.error('El acta no coincide')
        print('Firma comprobada. Versión', p['secuencia'], 'vigencia hasta', p['vence'])
        return
    if not args.privada or not args.salida:
        parser.error('Se requieren --privada y --salida')
    data = preparar(args.perfil, args.acta, args.anterior)
    key = serialization.load_pem_private_key(args.privada.read_bytes(), getpass.getpass('Custodia raíz: ').encode())
    if not isinstance(key, Ed25519PrivateKey):
        parser.error('Se requiere Ed25519')
    raiz = b64(key.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw))
    if any(s['publica'] == raiz for zonas in json.loads(data)['supervisores'].values() for s in zonas.values()):
        parser.error('Separar claves de supervisión y coordinación')
    token = b64(data) + '.' + b64(key.sign(data))
    if len(token) > 262144:
        parser.error('Perfil demasiado grande')
    with args.salida.open('x', encoding='ascii') as archivo:
        archivo.write(token)


if __name__ == '__main__':
    main()
