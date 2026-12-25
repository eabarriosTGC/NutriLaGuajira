"""Firma de revisión fuera del teléfono del promotor. Requiere cryptography."""
import argparse
import base64
import getpass
import json
import hashlib
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
import os
import re
from pathlib import Path

from cryptography.hazmat.primitives import serialization as ser
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey


def b64(data):
    return base64.urlsafe_b64encode(data).decode('ascii')


def verificar_copia(path, uid, clave, reto):
    if not 28 <= path.stat().st_size <= 8 * 1024 * 1024:
        raise ValueError('Tamaño no admitido')
    datos = path.read_bytes()
    key = base64.urlsafe_b64decode(clave)
    if len(key) != 32:
        raise ValueError('Clave no válida')
    original = AESGCM(key).decrypt(datos[:12], datos[12:], ('NLG/1/' + uid).encode())
    paquete = json.loads(original)
    for g in paquete['gestiones']:
        if g['autor'] != uid or not g.get('solicitud') or not g['revision_pendiente']:
            continue
        eventos = [e for e in paquete['eventos'] if e['gestion'] == g['id'] and e['autor'] == uid]
        if not eventos or not eventos[-1].get('evento'):
            continue
        campos = [g['id'], uid, g['institucion'], g['territorio'], g['solicitud'], eventos[-1]['evento']]
        if 'perfilSecuencia' in paquete:
            campos.append(paquete['perfilSecuencia'])
        campos.extend([g['politica'], g['fase'], g['revision'], g['regla'], g['inicio']])
        huella = hashlib.sha256(json.dumps(campos, ensure_ascii=False, separators=(',', ':')).encode()).hexdigest()
        tipo = 'EXCLUSION' if g['solicitud'] == 'Solicitar no aplica' else 'CIERRE'
        if reto == f'NLG1-{tipo}-{huella}':
            return eventos
    raise ValueError('No corresponde a la solicitud')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('operacion', choices=['crear', 'aprobar', 'rechazar'])
    parser.add_argument('archivo', type=Path)
    parser.add_argument('--nlg', type=Path, help='Verificar copia adicional antes de firmar')
    args = parser.parse_args()
    secreto = getpass.getpass('Frase de custodia de la clave privada: ').encode()
    if args.operacion == 'crear':
        if len(secreto) < 16 or secreto != getpass.getpass('Repetir: ').encode():
            parser.error('Usa una frase larga, única, de al menos 16 bytes y repítela.')
        key = Ed25519PrivateKey.generate()
        data = key.private_bytes(ser.Encoding.PEM, ser.PrivateFormat.PKCS8,
                                 ser.BestAvailableEncryption(secreto))
        with os.fdopen(os.open(args.archivo, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), 'wb') as f:
            f.write(data)
        print('Pública', b64(key.public_key().public_bytes(ser.Encoding.Raw, ser.PublicFormat.Raw)))
        return
    key = ser.load_pem_private_key(args.archivo.read_bytes(), password=secreto)
    if not isinstance(key, Ed25519PrivateKey):
        parser.error('Tipo de clave incorrecto')
    reto = input('Reto mostrado en el teléfono revisado: ').strip()
    if not re.fullmatch(r'NLG1-(CIERRE|EXCLUSION)-[0-9a-f]{64}', reto):
        parser.error('Reto inválido')
    if args.nlg:
        titular = input('UID emisor de la copia: ').strip()
        try:
            eventos = verificar_copia(args.nlg, titular, getpass.getpass('Clave separada del paquete: '), reto)
        except Exception:
            parser.error('Copia, clave, cuenta o reto inválidos. Sin firma.')
        print('Integridad y reto comprobados. Cotejar con el teléfono original y la evidencia institucional.')
        for e in eventos:
            print(json.dumps([e['instante'], e['accion'], e['evidencia']], ensure_ascii=True))
    else:
        print('Revisión presencial. No se ha leído un archivo .nlg.')
    uid = input('UID del supervisor: ').strip()
    motivo = input('Justificación sin datos personales: ').strip()
    if not uid or not 1 <= len(motivo) <= 400:
        parser.error('Faltan UID o justificación válida')
    print(args.operacion.upper(), reto)
    if input('Tras revisar la evidencia en el dispositivo, escriba CONFIRMO: ') != 'CONFIRMO':
        return
    cuerpo = json.dumps(dict(reto=reto, uid=uid, motivo=motivo,
                             aprobar=args.operacion == 'aprobar'), ensure_ascii=False).encode()
    print(b64(cuerpo) + '.' + b64(key.sign(cuerpo)))


if __name__ == '__main__':
    main()
