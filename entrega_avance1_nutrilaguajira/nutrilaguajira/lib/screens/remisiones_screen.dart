import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/models/remision.dart';
import '../data/repositorio.dart';
import '../services/fechas.dart';
import '../services/remision_service.dart';
import '../widgets/componentes.dart';

/// Bandeja mínima de remisiones: recibidas por la cuenta activa y emitidas por
/// ella. La actualización es manual; no hay FCM ni bandeja institucional.
class RemisionesScreen extends StatefulWidget {
  const RemisionesScreen({super.key, this.repo, this.servicio});

  final Repositorio? repo;
  final RemisionService? servicio;

  @override
  State<RemisionesScreen> createState() => _RemisionesScreenState();
}

class _RemisionesScreenState extends State<RemisionesScreen> {
  late final Repositorio _repo =
      widget.repo ?? (AppServices.listo ? AppServices.repo : Repositorio());
  List<Remision> _recibidas = const <Remision>[];
  List<Remision> _emitidas = const <Remision>[];
  bool _cargando = true;
  bool _actualizando = false;
  String? _mensaje;

  RemisionService? get _servicio =>
      widget.servicio ?? (AppServices.listo ? AppServices.remisiones : null);

  @override
  void initState() {
    super.initState();
    _cargarLocal();
  }

  Future<void> _cargarLocal() async {
    final uid = Sesion.uid;
    if (uid == null) {
      if (mounted) setState(() => _cargando = false);
      return;
    }
    final recibidas = await _repo.remisionesRecibidas(uid);
    final emitidas = await _repo.remisionesEmitidas(uid);
    if (!mounted) return;
    setState(() {
      _recibidas = recibidas;
      _emitidas = emitidas;
      _cargando = false;
    });
  }

  Future<void> _actualizar() async {
    final servicio = _servicio;
    final uid = Sesion.uid;
    if (servicio == null || uid == null || !Sesion.esFirebase) {
      setState(() {
        _mensaje =
            'Inicia sesión con una cuenta Firebase. La cuenta demo es local.';
      });
      return;
    }
    setState(() {
      _actualizando = true;
      _mensaje = null;
    });
    try {
      final receptor = await servicio.registrarReceptorActual(
        uid: uid,
        nombre: Sesion.nombre,
      );
      final envio = await servicio.enviarPendientesEmisor(uid);
      final acuses = await servicio.enviarConfirmacionesPendientes(
        uid,
        receptorNombre: Sesion.nombre,
      );
      final bandeja = await servicio.actualizarBandeja(uid);
      final emitidas = await servicio.actualizarEmitidas(uid);
      if (!mounted) return;
      setState(() {
        _mensaje = [
          receptor.detalle,
          envio.detalle,
          acuses.detalle,
          bandeja.detalle,
          emitidas.detalle,
        ].where((texto) => texto.isNotEmpty).join(' ');
      });
      await _cargarLocal();
    } finally {
      if (mounted) setState(() => _actualizando = false);
    }
  }

  Future<void> _confirmar(Remision remision) async {
    final servicio = _servicio;
    final uid = Sesion.uid;
    if (servicio == null || uid == null || !Sesion.esFirebase) {
      _avisar('Solo una cuenta Firebase receptora puede confirmar.');
      return;
    }
    try {
      final resultado = await servicio.confirmarRecibida(
        remision: remision,
        receptorUid: uid,
        receptorNombre: Sesion.nombre,
      );
      if (mounted) _avisar(resultado.detalle);
      await _cargarLocal();
    } catch (error) {
      if (mounted) _avisar('No se pudo confirmar: $error');
    }
  }

  void _avisar(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Bandeja de remisiones')),
      body: SafeArea(
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.inbox_outlined,
                                color: esquema.primary,
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Remisiones asignadas a mi cuenta',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Solo ves las remisiones dirigidas a tu cuenta. '
                            'Los demás niños y evaluaciones de la emisora '
                            'siguen privados.',
                            style: TextStyle(
                              color: esquema.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!Sesion.esFirebase)
                    const PanelVacio(
                      icono: Icons.cloud_off,
                      titulo: 'Cuenta demo local',
                      mensaje:
                          'La cuenta demo no recibe remisiones remotas. Usa '
                          'una cuenta Firebase habilitada.',
                    )
                  else ...[
                    FilledButton.icon(
                      key: const Key('actualizar-remisiones'),
                      onPressed: _actualizando ? null : _actualizar,
                      icon: _actualizando
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.sync),
                      label: Text(
                        _actualizando
                            ? 'Actualizando…'
                            : 'Actualizar bandeja y reintentar',
                      ),
                    ),
                    if (_mensaje != null) ...[
                      const SizedBox(height: 10),
                      Text(_mensaje!, key: const Key('remisiones-mensaje')),
                    ],
                    const SizedBox(height: 18),
                    Text(
                      'Recibidas',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    if (_recibidas.isEmpty)
                      const Text('No tienes remisiones asignadas.')
                    else
                      for (final remision in _recibidas)
                        _TarjetaRemision(
                          remision: remision,
                          onConfirmar: remision.recibida
                              ? null
                              : () => _confirmar(remision),
                        ),
                    const SizedBox(height: 20),
                    Text(
                      'Emitidas por mí',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    if (_emitidas.isEmpty)
                      const Text('Todavía no has remitido evaluaciones.')
                    else
                      for (final remision in _emitidas)
                        _TarjetaRemision(remision: remision),
                  ],
                ],
              ),
      ),
    );
  }
}

class _TarjetaRemision extends StatelessWidget {
  const _TarjetaRemision({required this.remision, this.onConfirmar});

  final Remision remision;
  final VoidCallback? onConfirmar;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      key: Key('remision-${remision.uuid}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    remision.ninoNombre,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Chip(
                  label: Text(remision.estado.etiqueta),
                  backgroundColor: remision.recibida
                      ? esquema.primaryContainer
                      : esquema.surfaceContainerHighest,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${remision.comunidad} · '
              '${Fechas.conHora(remision.fechaEvaluacion)}',
            ),
            Text(
              'Clasificación: ${remision.clasificacion ?? '—'} · '
              'Peso: ${remision.pesoKg?.toStringAsFixed(2) ?? '—'} kg · '
              'Talla: ${remision.tallaCm?.toStringAsFixed(1) ?? '—'} cm',
            ),
            if (remision.emisorNombre != null)
              Text('Enviada por ${remision.emisorNombre}'),
            if (remision.recibida) ...[
              const SizedBox(height: 4),
              Text(
                'Confirmada por '
                '${remision.confirmadaPorNombre ?? remision.confirmadaPor ?? '—'}'
                '${remision.confirmadaEn == null ? '' : ' · ${Fechas.conHora(remision.confirmadaEn!)}'}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: esquema.primary,
                ),
              ),
            ],
            if (!remision.sincronizada)
              Text(
                'Pendiente de sincronizar',
                style: TextStyle(color: esquema.tertiary, fontSize: 12),
              ),
            if (onConfirmar != null) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                key: Key('confirmar-${remision.uuid}'),
                onPressed: onConfirmar,
                icon: const Icon(Icons.check),
                label: const Text('Recibida'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
