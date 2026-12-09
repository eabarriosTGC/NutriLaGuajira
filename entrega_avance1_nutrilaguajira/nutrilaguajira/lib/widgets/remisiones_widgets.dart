import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/models/evaluacion.dart';
import '../data/models/remision.dart';
import '../data/repositorio.dart';
import '../services/fechas.dart';
import '../services/remision_service.dart';

/// Mensaje único cuando el directorio del piloto no tiene a quién remitir.
const String mensajeDirectorioVacio =
    'El directorio del piloto todavía no tiene receptores habilitados. Lo '
    'administra el equipo del piloto: pide que habiliten a la persona que debe '
    'recibir la remisión.';

/// Pide al directorio un receptor **habilitado** distinto de [excluirUids].
///
/// Excluye al emisor y, cuando corresponde, al destinatario original que ya
/// no está habilitado (S3.2): una remisión rechazada no se reasigna, se crea
/// otra hacia una persona distinta. Devuelve `null` si se cancela o si el
/// directorio está vacío (en ese caso ya avisó por pantalla).
Future<ReceptorHabilitado?> elegirReceptorDelDirectorio({
  required BuildContext context,
  required RemisionService servicio,
  required Set<String> excluirUids,
}) async {
  final receptores = await servicio.listarReceptores();
  final disponibles = receptores
      .where(
        (receptor) => receptor.activo && !excluirUids.contains(receptor.uid),
      )
      .toList();
  if (!context.mounted) return null;
  if (disponibles.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(mensajeDirectorioVacio),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return null;
  }
  return showDialog<ReceptorHabilitado>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Remitir a'),
      children: [
        for (final receptor in disponibles)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(receptor),
            child: _OpcionReceptor(receptor: receptor),
          ),
      ],
    ),
  );
}

/// Acción de Ana para remitir una evaluación concreta y ver su acuse.
class RemisionEvaluacionCard extends StatefulWidget {
  const RemisionEvaluacionCard({
    super.key,
    required this.evaluacion,
    this.repo,
    this.servicio,
  });

  final Evaluacion evaluacion;
  final Repositorio? repo;
  final RemisionService? servicio;

  @override
  State<RemisionEvaluacionCard> createState() => _RemisionEvaluacionCardState();
}

class _RemisionEvaluacionCardState extends State<RemisionEvaluacionCard> {
  late final Repositorio _repo =
      widget.repo ?? (AppServices.listo ? AppServices.repo : Repositorio());
  Remision? _remision;
  bool _cargando = true;
  bool _ocupado = false;

  RemisionService? get _servicio =>
      widget.servicio ?? (AppServices.listo ? AppServices.remisiones : null);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final uuid = widget.evaluacion.uuid;
    final remisiones = uuid == null
        ? const <Remision>[]
        : await _repo.remisionesPorEvaluacion(uuid);
    if (!mounted) return;
    setState(() {
      _remision = remisiones.isEmpty ? null : remisiones.first;
      _cargando = false;
    });
  }

  Future<void> _remitir() => _remitirExcluyendo(const <String>{});

  /// Remite esta evaluación al receptor que elija Ana. [excluir] agrega UIDs
  /// que no se ofrecen: al elegir otro receptor tras un rechazo se excluye al
  /// destinatario original, que ya no está habilitado.
  Future<void> _remitirExcluyendo(Set<String> excluir) async {
    final servicio = _servicio;
    final uid = Sesion.uid;
    if (servicio == null || uid == null || !Sesion.esFirebase) {
      _avisar('Inicia sesión con una cuenta Firebase para remitir.');
      return;
    }
    final nino = await _repo.ninoPorId(widget.evaluacion.ninoId);
    if (!mounted) return;
    if (nino == null) {
      _avisar('No se encontró la ficha de esta evaluación.');
      return;
    }
    setState(() => _ocupado = true);
    try {
      final receptor = await elegirReceptorDelDirectorio(
        context: context,
        servicio: servicio,
        excluirUids: <String>{uid, ...excluir},
      );
      if (receptor == null || !mounted) return;
      final resultado = await servicio.crearRemision(
        evaluacion: widget.evaluacion,
        nino: nino,
        receptor: receptor,
        emisorUid: uid,
        emisorNombre: Sesion.nombre,
      );
      if (!mounted) return;
      _avisar(resultado.detalle);
      await _cargar();
    } catch (error) {
      if (mounted) _avisar('No se pudo remitir: $error');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// S3.2: el destinatario original fue deshabilitado; se crea una remisión
  /// nueva (UUID nuevo) y la rechazada se conserva con su motivo.
  Future<void> _elegirOtroReceptor() async {
    final rechazada = _remision;
    if (rechazada == null) return;
    await _remitirExcluyendo(<String>{rechazada.receptorUid});
  }

  /// S3.3: único camino de salida del rechazo para el mismo destinatario.
  Future<void> _reintentarAlMismo() async {
    final servicio = _servicio;
    final uid = Sesion.uid;
    final rechazada = _remision;
    if (servicio == null || uid == null || rechazada == null) return;
    setState(() => _ocupado = true);
    try {
      final reapertura = await servicio.reintentarRemision(rechazada.uuid);
      final envio = Sesion.esFirebase
          ? await servicio.enviarPendientesEmisor(uid)
          : null;
      if (!mounted) return;
      _avisar(
        <String>[
          reapertura.detalle,
          if (envio != null) envio.detalle,
        ].where((texto) => texto.isNotEmpty).join(' '),
      );
      await _cargar();
    } catch (error) {
      if (mounted) _avisar('No se pudo reintentar: $error');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _actualizarEstado() async {
    final servicio = _servicio;
    final uid = Sesion.uid;
    if (servicio == null || uid == null || !Sesion.esFirebase) {
      _avisar('Inicia sesión con una cuenta Firebase para actualizar.');
      return;
    }
    setState(() => _ocupado = true);
    try {
      final resultado = await servicio.actualizarEmitidas(uid);
      if (mounted) _avisar(resultado.detalle);
      await _cargar();
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _reintentar() async {
    final servicio = _servicio;
    final uid = Sesion.uid;
    if (servicio == null || uid == null) return;
    setState(() => _ocupado = true);
    try {
      final resultado = await servicio.enviarPendientesEmisor(uid);
      if (mounted) _avisar(resultado.detalle);
      await _cargar();
    } finally {
      if (mounted) setState(() => _ocupado = false);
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
    if (_cargando) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    final remision = _remision;
    final esquema = Theme.of(context).colorScheme;
    return Card(
      key: const Key('remision-evaluacion-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.send_outlined, color: esquema.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Remisión',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                if (remision != null)
                  Chip(
                    label: Text(remision.estado.etiqueta),
                    backgroundColor: remision.recibida
                        ? esquema.primaryContainer
                        : remision.rechazada
                        ? esquema.errorContainer
                        : esquema.surfaceContainerHighest,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (remision == null) ...[
              Text(
                'Envía esta visita a un receptor habilitado. La remisión no '
                'cambia la autoría ni comparte toda la carpeta.',
                style: TextStyle(color: esquema.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                key: const Key('remitir-evaluacion'),
                onPressed: _ocupado ? null : _remitir,
                icon: const Icon(Icons.send),
                label: const Text('Remitir a un receptor'),
              ),
            ] else ...[
              Text(
                'Receptor: ${remision.receptorNombre ?? remision.receptorUid}',
              ),
              if (remision.recibida) ...[
                const SizedBox(height: 4),
                Text(
                  'Ya fue entregada y confirmada por '
                  '${remision.confirmadaPorNombre ?? remision.confirmadaPor ?? '—'}'
                  '${remision.confirmadaEn == null ? '' : ' · ${Fechas.conHora(remision.confirmadaEn!)}'}. '
                  'No se puede cambiar de destinatario.',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ] else if (remision.rechazada) ...[
                const SizedBox(height: 4),
                Text(
                  remision.rechazoMotivo ??
                      'El servidor rechazó esta remisión.',
                  key: const Key('remision-rechazo-motivo'),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: esquema.error,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'El borrador sigue guardado en este teléfono. Elige otra '
                  'persona habilitada o reintenta al mismo destinatario.',
                  style: TextStyle(color: esquema.onSurfaceVariant),
                ),
              ] else ...[
                const Text(
                  'Acuse pendiente. El receptor verá la remisión en su bandeja.',
                ),
                if (!remision.sincronizada)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Borrador guardado en este teléfono. Se enviará cuando '
                      'haya red.',
                      style: TextStyle(color: esquema.tertiary),
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (remision.rechazada) ...[
                    // S3.2: la acción principal y más visible es cambiar de
                    // receptor; la rechazada se conserva con su motivo.
                    FilledButton.icon(
                      key: const Key('elegir-otro-receptor'),
                      onPressed: _ocupado ? null : _elegirOtroReceptor,
                      icon: const Icon(Icons.group_add_outlined),
                      label: const Text('Elegir otro receptor'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('reintentar-mismo-receptor'),
                      onPressed: _ocupado ? null : _reintentarAlMismo,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reintentar al mismo'),
                    ),
                  ] else ...[
                    OutlinedButton.icon(
                      key: const Key('actualizar-estado-remision'),
                      onPressed: _ocupado ? null : _actualizarEstado,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Actualizar estado'),
                    ),
                    if (!remision.sincronizada && !remision.recibida)
                      FilledButton.icon(
                        key: const Key('reintentar-remision'),
                        onPressed: _ocupado ? null : _reintentar,
                        icon: const Icon(Icons.cloud_upload),
                        label: const Text('Reintentar envío'),
                      ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opción del selector de destinatarios (S1.4): nombre en primer plano y, en
/// segunda línea, `institución · municipio · cargo` para distinguir receptores
/// con el mismo nombre. Un receptor sin institución muestra solo el nombre.
class _OpcionReceptor extends StatelessWidget {
  const _OpcionReceptor({required this.receptor});

  final ReceptorHabilitado receptor;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final secundaria = receptor.etiquetaSecundaria;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          receptor.nombre,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        if (secundaria.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              secundaria,
              style: TextStyle(fontSize: 12, color: esquema.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// Resumen de remisiones de una ficha para que Ana vea el acuse sin abrir
/// cada evaluación.
class RemisionesDelNinoCard extends StatelessWidget {
  const RemisionesDelNinoCard({
    super.key,
    required this.remisiones,
    required this.onActualizar,
  });

  final List<Remision> remisiones;
  final VoidCallback onActualizar;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      key: const Key('remisiones-nino-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.inbox_outlined, color: esquema.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Remisiones',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'Actualizar estado',
                  onPressed: onActualizar,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            for (final remision in remisiones) ...[
              const Divider(),
              Text(
                'Visita ${Fechas.conHora(remision.fechaEvaluacion)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                'Para ${remision.receptorNombre ?? remision.receptorUid} · '
                '${remision.estado.etiqueta}',
              ),
              if (remision.recibida)
                Text(
                  'Confirmada por '
                  '${remision.confirmadaPorNombre ?? remision.confirmadaPor ?? '—'}'
                  '${remision.confirmadaEn == null ? '' : ' · ${Fechas.conHora(remision.confirmadaEn!)}'}',
                  style: TextStyle(color: esquema.primary),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
