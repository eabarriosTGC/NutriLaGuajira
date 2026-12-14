import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/models/nino.dart';
import '../data/models/remision.dart';
import '../data/repositorio.dart';
import '../services/avisos_visitas.dart';
import '../services/fechas.dart';

class SeguimientoScreen extends StatefulWidget {
  const SeguimientoScreen({super.key, required this.nino, required this.repo});
  final Nino nino;
  final Repositorio repo;
  @override
  State<SeguimientoScreen> createState() => _SeguimientoScreenState();
}

class _SeguimientoScreenState extends State<SeguimientoScreen> {
  late final _uid = widget.repo.autorActual;
  List<Seguimiento> _historial = [];
  List<Remision> _envios = [];
  bool _cargando = true, _error = false, _ocupado = false;
  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final n = widget.nino;
    try {
      if (_uid == null ||
          _uid != n.autorUid ||
          _uid != widget.repo.autorActual) {
        throw StateError('Sesión');
      }
      final lista = await widget.repo.movimientos(n.id!);
      final envios = n.uuid == null
          ? <Remision>[]
          : await widget.repo.remisionesPorNino(n.uuid!, emisorUid: _uid);
      if (_uid != widget.repo.autorActual) throw StateError('Sesión');
      if (mounted) {
        setState(() {
          _historial = lista;
          _envios = envios;
          _cargando = false;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _editar(AccionVisita accion) async {
    if (_ocupado) return;
    final actual = _historial.firstOrNull;
    final datos = await showDialog<_Cambio>(
      context: context,
      builder: (_) => _Formulario(
        accion: accion,
        responsable: actual?.responsable ?? Sesion.nombre,
      ),
    );
    if (datos == null || !mounted || _ocupado) return;
    setState(() => _ocupado = true);
    var mensaje = 'Guardado en este teléfono';
    try {
      await widget.repo.registrarVisita(
        ninoId: widget.nino.id!,
        uid: _uid!,
        anterior: actual?.id,
        accion: accion,
        responsable: datos.persona,
        nota: datos.nota,
        fecha: datos.fecha,
      );
      if (AppServices.listo && Sesion.esFirebase && Sesion.uid == _uid) {
        AppServices.sync.agendaModificada(_uid);
      }
      final activo = await AvisosVisitas.actualizar(
        widget.repo,
        pedir: datos.fecha != null,
      );
      if (!activo && datos.fecha != null) {
        mensaje =
            'Visita guardada sin aviso. Revisa los permisos de notificaciones.';
      }
    } catch (_) {
      mensaje = 'No se guardó. Revisa la fecha y vuelve a intentarlo.';
    }
    if (!mounted) return;
    await _leer();
    if (!mounted) return;
    setState(() => _ocupado = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(mensaje)));
  }

  @override
  Widget build(BuildContext context) {
    final ultima = _historial.firstOrNull;
    final turno = ultima?.proxima;
    final tema = Theme.of(context);
    final tarde = ultima?.vencida(DateTime.now()) ?? false;
    Widget boton(AccionVisita a, IconData icono, {bool principal = false}) {
      final accion = _ocupado ? null : () => _editar(a);
      return principal
          ? FilledButton.icon(
              onPressed: accion,
              icon: Icon(icono),
              label: Text(a.titulo),
            )
          : OutlinedButton.icon(
              onPressed: accion,
              icon: Icon(icono),
              label: Text(a.titulo),
            );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Seguimiento')),
      body: _error
          ? Center(
              child: TextButton(
                onPressed: _leer,
                child: const Text('No se pudo leer la ficha. Reintentar'),
              ),
            )
          : _cargando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.nino.nombreCompleto,
                  style: tema.textTheme.headlineSmall,
                ),
                Text(widget.nino.comunidad),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          turno == null
                              ? 'Sin visita programada'
                              : '${tarde ? "Vencida" : "Próxima visita"} · ${Fechas.conHora(turno)}',
                          style: tema.textTheme.titleMedium?.copyWith(
                            color: tarde
                                ? tema.colorScheme.error
                                : tema.colorScheme.primary,
                          ),
                        ),
                        if (ultima != null)
                          Text('Responsable: ${ultima.responsable}'),
                        const SizedBox(height: 12),
                        if (turno == null)
                          boton(
                            AccionVisita.programar,
                            Icons.event_available,
                            principal: true,
                          )
                        else ...[
                          boton(
                            AccionVisita.completar,
                            Icons.task_alt,
                            principal: true,
                          ),
                          boton(AccionVisita.reprogramar, Icons.edit_calendar),
                        ],
                        boton(AccionVisita.intervenir, Icons.note_add_outlined),
                        if (turno != null)
                          TextButton(
                            onPressed: _ocupado
                                ? null
                                : () => _editar(AccionVisita.cancelar),
                            child: const Text('Cancelar visita'),
                          ),
                        Text(
                          Sesion.esFirebase
                              ? 'El respaldo incluye las notas. Indicar un responsable no le envía el caso.'
                              : 'En modo demo la agenda solo se guarda en este teléfono.',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Intervenciones y visitas',
                  style: tema.textTheme.titleLarge,
                ),
                if (ultima == null) const Text('Aún no hay movimientos.'),
                for (final m in _historial)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history),
                    title: Text(switch (m.accion) {
                      AccionVisita.programar => 'Visita programada',
                      AccionVisita.reprogramar => 'Visita reprogramada',
                      AccionVisita.intervenir => 'Intervención',
                      AccionVisita.completar => 'Visita realizada',
                      AccionVisita.cancelar => 'Visita cancelada',
                    }),
                    subtitle: Text(
                      [
                        '${Fechas.conHora(m.registrada)} · ${m.responsable}',
                        if (m.proxima != null)
                          'Cita: ${Fechas.conHora(m.proxima!)}',
                        if (m.nota.isNotEmpty) m.nota,
                      ].join('\n'),
                    ),
                  ),
                const Divider(),
                Text(
                  'Historial de remisiones',
                  style: tema.textTheme.titleLarge,
                ),
                const Text(
                  'Último estado guardado en este teléfono. Actualiza desde la ficha con conexión.',
                ),
                if (_envios.isEmpty) const Text('Sin remisiones emitidas.'),
                for (final r in _envios)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${r.receptorNombre ?? "Receptor"} · ${r.estado.etiqueta}',
                    ),
                    subtitle: Text(
                      [
                        'Evaluación: ${Fechas.conHora(r.fechaEvaluacion)}',
                        'Remisión: ${Fechas.conHora(r.creadaEn)}',
                        if (r.confirmadaEn != null)
                          'Acuse: ${Fechas.conHora(r.confirmadaEn!)}',
                        if (!r.sincronizada) 'Sin confirmar en la nube',
                      ].join('\n'),
                    ),
                  ),
              ],
            ),
    );
  }
}

typedef _Cambio = ({String persona, String nota, DateTime? fecha});

class _Formulario extends StatefulWidget {
  const _Formulario({required this.accion, required this.responsable});
  final AccionVisita accion;
  final String responsable;
  @override
  State<_Formulario> createState() => _FormularioState();
}

class _FormularioState extends State<_Formulario> {
  late String _persona = widget.responsable;
  String _nota = '';
  DateTime? _fecha;
  String? _error;
  bool get _programar =>
      widget.accion == AccionVisita.programar ||
      widget.accion == AccionVisita.reprogramar;
  Future<void> _elegir() async {
    final hoy = DateTime.now();
    final dia = await showDatePicker(
      context: context,
      initialDate: _fecha ?? hoy,
      firstDate: hoy,
      lastDate: DateTime(hoy.year + 5, 12, 31),
    );
    if (!mounted || dia == null) return;
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _fecha ?? hoy.add(const Duration(hours: 1)),
      ),
    );
    if (!mounted || hora == null) return;
    setState(() {
      _fecha = DateTime(dia.year, dia.month, dia.day, hora.hour, hora.minute);
      _error = null;
    });
  }

  void _guardar() {
    if (_programar && _fecha?.isAfter(DateTime.now()) != true) {
      setState(() => _error = 'Elige una fecha y hora futuras.');
      return;
    }
    if (_persona.trim().isEmpty || (!_programar && _nota.trim().isEmpty)) {
      setState(() => _error = 'Completa los campos obligatorios.');
      return;
    }
    Navigator.pop<_Cambio>(context, (
      persona: _persona,
      nota: _nota,
      fecha: _fecha,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.accion.titulo),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_programar)
          OutlinedButton.icon(
            onPressed: _elegir,
            icon: const Icon(Icons.schedule),
            label: Text(
              _fecha == null ? 'Elegir fecha y hora' : Fechas.conHora(_fecha!),
            ),
          ),
        const SizedBox(height: 12),
        TextFormField(
          initialValue: _persona,
          onChanged: (s) => _persona = s,
          maxLength: 80,
          decoration: const InputDecoration(
            labelText: 'Responsable del caso *',
          ),
        ),
        TextField(
          maxLines: 3,
          maxLength: 600,
          onChanged: (s) => _nota = s,
          decoration: InputDecoration(
            labelText: _programar
                ? 'Objetivo (opcional)'
                : widget.accion == AccionVisita.cancelar
                ? 'Motivo *'
                : 'Intervención realizada *',
          ),
        ),
        if (widget.accion == AccionVisita.intervenir)
          const Text('Registrar una nota mantiene la fecha de la visita.'),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Volver'),
      ),
      FilledButton(onPressed: _guardar, child: const Text('Guardar')),
    ],
  );
}
