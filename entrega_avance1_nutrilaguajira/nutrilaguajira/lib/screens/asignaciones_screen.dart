import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../services/firebase_entorno.dart';

typedef _Caso = DocumentSnapshot<Map<String, dynamic>>;

class AsignacionesScreen extends StatefulWidget {
  const AsignacionesScreen({super.key});
  @override
  State<AsignacionesScreen> createState() => _AsignacionesState();
}

class _AsignacionesState extends State<AsignacionesScreen> {
  final _codigo = TextEditingController();
  final _uid = Sesion.uid;
  bool _ocupado = false;
  String _aviso = '';
  List<_Caso> _casos = [];
  bool get _vigente =>
      mounted && _uid != null && _uid == Sesion.uid && Sesion.esFirebase;
  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  String _evento() {
    final r = Random.secure();
    return List.generate(
      16,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  Future<void> _consultar([_Caso? anterior, String? resultadoVisita]) async {
    if (!_vigente || _ocupado) return;
    final org = _codigo.text.trim();
    setState(() {
      _casos = [];
      _aviso = '';
      _ocupado = true;
    });
    var confirmado = false;
    try {
      if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(org)) {
        setState(() => _aviso = 'Revisa el código de 32 caracteres.');
        return;
      }
      final db = FirebaseEntorno.firestore;
      final espacio = db.collection('instituciones').doc(org);
      const servidor = GetOptions(source: Source.server);
      final perfil = await espacio
          .collection('miembros')
          .doc(_uid)
          .get(servidor);
      if (!_vigente) return;
      final equipo = perfil.data()?['brigada'];
      if (perfil.metadata.isFromCache ||
          perfil.metadata.hasPendingWrites ||
          perfil.data()?['estado'] != 'activo' ||
          perfil.data()?['rol'] != 'campo' ||
          equipo is! String ||
          equipo.isEmpty) {
        setState(
          () => _aviso =
              'Necesitas un perfil de campo activo con brigada asignada.',
        );
        return;
      }
      final evento = _evento();
      final log = espacio.collection('bitacora').doc(evento);
      final sello = FieldValue.serverTimestamp();
      final datos = {
        'actor': _uid,
        'actualizado': sello,
        'tipo': anterior == null ? 'acceso' : 'casos',
        'objetivo': anterior?.id ?? org,
      };
      await db.runTransaction((tx) async {
        if (anterior != null) {
          final actual = await tx.get(anterior.reference);
          if (actual['receptor'] != _uid ||
              actual['brigada'] != equipo ||
              actual['evento'] != anterior['evento'] ||
              !['asignado', 'recibido', 'seguido'].contains(actual['estado'])) {
            throw StateError('Cambio concurrente');
          }
          final acuse = actual['estado'] == 'asignado';
          final seguimiento = actual['estado'] == 'recibido';
          if (seguimiento && resultadoVisita == null) {
            throw StateError('Falta el resultado');
          }
          final adicional =
              actual['estado'] == 'seguido' && resultadoVisita != null;
          if (adicional) {
            tx.set(espacio.collection('controles').doc(evento), {
              'caso': actual.id,
              'resultado': resultadoVisita,
              'actor': _uid,
              'actualizado': sello,
            });
          }
          tx.update(actual.reference, {
            'actor': _uid,
            'evento': evento,
            'actualizado': sello,
            'estado': acuse
                ? 'recibido'
                : seguimiento || adicional
                ? 'seguido'
                : 'cerrado',
            if (adicional) 'ultimoResultado': resultadoVisita,
            if (adicional)
              'totalControles':
                  (actual.data()?['totalControles'] as int? ?? 1) + 1,
            if (seguimiento) 'resultado': resultadoVisita,
            if (seguimiento) 'seguimientoEn': sello,
            if (acuse) 'recibido': sello,
          });
        }
        if (!_vigente) throw StateError('Sesión vencida');
        tx.set(log, datos);
      });
      confirmado = anterior != null;
      if (!_vigente) return;
      final resultado = await espacio
          .collection('casos')
          .where('receptor', isEqualTo: _uid)
          .where('brigada', isEqualTo: equipo)
          .get(servidor);
      if (resultado.metadata.isFromCache ||
          resultado.metadata.hasPendingWrites) {
        throw StateError('Sin confirmar');
      }
      if (_vigente) {
        setState(() {
          _casos = resultado.docs.toList()
            ..sort((a, b) => (b['creado'] as Timestamp).compareTo(a['creado']));
          _aviso = _casos.isEmpty ? 'Sin casos asignados.' : 'El cierre registra la gestión de la brigada. No acredita atención clínica.';
        });
      }
    } catch (_) {
      if (_vigente) {
        setState(
          () => _aviso = confirmado
              ? 'Cambio guardado. Actualiza para consultar la lista.'
              : 'Consulta de nuevo. Verifica la conexión, el código y tus permisos.',
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _seguimiento(_Caso caso) async {
    final resultado = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('Registrar seguimiento · ${caso.id}'),
        children: [
          for (final opcion in const [
            'Visita realizada',
            'Contacto telefónico',
            'Sin contacto',
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, opcion),
              child: Text(opcion),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (resultado == null || !mounted || !_vigente) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Guardar seguimiento · ${caso.id}'),
        content: Text('$resultado. La gestión seguirá abierta.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (ok == true && _vigente) await _consultar(caso, resultado);
  }

  Future<void> _accion(_Caso caso, String accion) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('$accion · ${caso.id}'),
        content: Text(
          accion == 'Cerrar gestión'
              ? 'El caso quedará cerrado para tu brigada. Esta acción no se puede deshacer.'
              : 'Se registrará tu acuse y la hora del servidor.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok == true && _vigente) await _consultar(caso);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Asignaciones de brigada')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'Usa el código que te entregó la coordinación. Se requiere conexión.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _codigo,
            enabled: !_ocupado,
            autocorrect: false,
            onChanged: (_) => setState(() {
              _casos = [];
              _aviso = '';
            }),
            decoration: const InputDecoration(
              labelText: 'Código institucional',
            ),
          ),
          FilledButton(
            onPressed: _ocupado ? null : () => _consultar(),
            child: const Text('Consultar mis casos'),
          ),
          if (_ocupado) const LinearProgressIndicator(),
          Text(_aviso),
          if (_vigente)
            for (final c in _casos)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.id, style: Theme.of(context).textTheme.titleLarge),
                      Text('${c["municipio"]} · ${c["estado"]}'),
                      if (c.data()?['resultado'] != null)
                        Text('Seguimiento · ${c["resultado"]}'),
                      if (c.data()?['ultimoResultado'] != null)
                        Text(
                          'Control ${c["totalControles"]} · ${c["ultimoResultado"]}',
                        ),
                      if (c['estado'] == 'seguido')
                        OutlinedButton(
                          onPressed: () => _seguimiento(c),
                          child: const Text('Añadir otro seguimiento'),
                        ),
                      if (c['estado'] == 'recibido')
                        FilledButton.tonal(
                          onPressed: () => _seguimiento(c),
                          child: const Text('Registrar seguimiento'),
                        )
                      else if (c['estado'] != 'cerrado')
                        FilledButton.tonal(
                          onPressed: () => _accion(
                            c,
                            c['estado'] == 'asignado'
                                ? 'Confirmar recepción'
                                : 'Cerrar gestión',
                          ),
                          child: Text(
                            c['estado'] == 'asignado'
                                ? 'Confirmar recepción'
                                : 'Cerrar gestión',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    ),
  );
}
