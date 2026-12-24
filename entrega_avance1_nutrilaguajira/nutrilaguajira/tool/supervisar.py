"""Firma de revisión fuera del teléfono del promotor. Requiere cryptography."""
import argparse
import base64
import getpass
import json
import os
import re
from pathlib import Path

from cryptography.hazmat.primitives import serialization as ser
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey


def b64(data):
    return base64.urlsafe_b64encode(data).decode('ascii')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('operacion', choices=['crear', 'aprobar', 'rechazar'])
    parser.add_argument('archivo', type=Path)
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
