import 'dart:async';

import 'package:flutter/material.dart';

import '../data/repositorio.dart';
import '../app_services.dart';
import '../data/models/nino.dart';
import '../services/avisos_visitas.dart';
import '../services/fechas.dart';
import 'seguimiento_screen.dart';

enum _Filtro { pendientes, hoy, vencidas, dia }

class AgendaScreen extends StatefulWidget {
  const AgendaScreen({super.key, required this.repo});
  final Repositorio repo;
  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen>
    with WidgetsBindingObserver {
  List<Seguimiento>? _visitas;
  bool _error = false, _avisos = false;
  DateTime _dia = DateTime.now();
  _Filtro _filtro = _Filtro.pendientes;
  late final Timer _reloj;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reloj = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
    _cargar();
  }

  @override
  void dispose() {
    _reloj.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _cargar();
  }

  Future<void> _cargar({bool pedir = false}) async {
    try {
      final visitas = await widget.repo.visitasPendientes();
      final avisos = await AvisosVisitas.actualizar(widget.repo, pedir: pedir);
      if (mounted) {
        setState(() {
          _visitas = visitas;
          _avisos = avisos;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _abrir([int? id]) async {
    final repo = widget.repo;
    final uid = repo.autorActual;
    if (uid == null) return;
    try {
      Nino? ficha;
      if (id != null) {
        ficha = await repo.ninoPorId(id);
      } else {
        final fichas = await repo.listarNinos();
        if (!mounted || repo.autorActual != uid) return;
        var texto = '';
        ficha = await showModalBottomSheet<Nino>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (ctx) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: FractionallySizedBox(
              heightFactor: .82,
              child: StatefulBuilder(
                builder: (ctx, cambiar) {
                  final lista = fichas
                      .where(
                        (n) => '${n.nombreCompleto} ${n.comunidad}'
                            .toLowerCase()
                            .contains(texto),
                      )
                      .toList();
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: TextField(
                          decoration: const InputDecoration(
                            labelText: 'Buscar por nombre o ranchería',
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (v) =>
                              cambiar(() => texto = v.trim().toLowerCase()),
                        ),
                      ),
                      if (lista.isEmpty)
                        Text(
                          fichas.isEmpty
                              ? 'Primero registra una ficha en Nuevo tamizaje.'
                              : 'Sin coincidencias',
                        ),
                      Expanded(
                        child: ListView.builder(
                          itemCount: lista.length,
                          itemBuilder: (_, i) => ListTile(
                            title: Text(lista[i].nombreCompleto),
                            subtitle: Text(
                              '${lista[i].comunidad} · Nació el ${Fechas.corta(lista[i].fechaNacimiento)}',
                            ),
                            onTap: () => Navigator.pop(ctx, lista[i]),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      }
      final n = ficha;
      if (!mounted ||
          n == null ||
          repo.autorActual != uid ||
          n.autorUid != uid) {
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => SeguimientoScreen(nino: n, repo: repo),
        ),
      );
      if (mounted) await _cargar();
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ahora = DateTime.now();
    final visitas = _visitas ?? [];
    final hoy = visitas
        .where((v) => DateUtils.isSameDay(v.proxima, ahora))
        .toList();
    final vencidas = visitas.where((v) => v.vencida(ahora)).toList();
    final lista = switch (_filtro) {
      _Filtro.pendientes => visitas,
      _Filtro.hoy => hoy,
      _Filtro.vencidas => vencidas,
      _Filtro.dia =>
        visitas.where((v) => DateUtils.isSameDay(v.proxima, _dia)).toList(),
    };
    final tema = Theme.of(context);
    final mes = DateTime(_dia.year, _dia.month);
    final offset = mes.weekday - 1;
    return Scaffold(
      appBar: AppBar(title: const Text('Agenda de visitas')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: () => _abrir(),
            icon: const Icon(Icons.person_search_outlined),
            label: const Text('Buscar niño y programar'),
          ),
        ),
      ),
      body: _error
          ? Center(
              child: TextButton(
                onPressed: _cargar,
                child: const Text('No se pudo leer la agenda. Reintentar'),
              ),
            )
          : _visitas == null
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: 1 + (lista.isEmpty ? 1 : lista.length),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Seguimiento en este teléfono',
                        style: tema.textTheme.titleLarge,
                      ),
                      Text(
                        Sesion.esFirebase
                            ? 'Se guarda en el teléfono y se respalda al sincronizar. Para traer visitas de otro equipo, usa Recuperar mi historial.'
                            : 'En modo demo las visitas se guardan solo en este teléfono.',
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          _avisos
                              ? Icons.notifications_active_outlined
                              : Icons.notifications_off_outlined,
                        ),
                        title: Text(
                          _avisos
                              ? 'Avisos sin conexión activos'
                              : 'Activar avisos sin conexión',
                        ),
                        subtitle: Text(
                          _avisos
                              ? 'A la hora de la visita. Android puede retrasarlos.'
                              : 'Si ya denegaste el permiso, revisa los ajustes de Android.',
                        ),
                        onTap: _avisos ? null : () => _cargar(pedir: true),
                      ),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  for (final delta in [-1, 0, 1])
                                    if (delta == 0)
                                      Expanded(
                                        child: Text(
                                          MaterialLocalizations.of(context)
                                              .formatMonthYear(mes),
                                          textAlign: TextAlign.center,
                                          style: tema.textTheme.titleMedium,
                                        ),
                                      )
                                    else
                                      IconButton(
                                        tooltip: delta < 0
                                            ? 'Mes anterior'
                                            : 'Mes siguiente',
                                        onPressed: () => setState(() {
                                          _dia = DateTime(
                                            mes.year,
                                            mes.month + delta,
                                          );
                                          _filtro = _Filtro.dia;
                                        }),
                                        icon: Icon(
                                          delta < 0
                                              ? Icons.chevron_left
                                              : Icons.chevron_right,
                                        ),
                                      ),
                                ],
                              ),
                              Row(
                                children: [
                                  for (final d in 'LMXJVSD'.split(''))
                                    Expanded(child: Center(child: Text(d))),
                                ],
                              ),
                              for (
                                var i = 1 - offset;
                                i <=
                                    DateUtils.getDaysInMonth(
                                      mes.year,
                                      mes.month,
                                    );
                                i += 7
                              )
                                Row(
                                  children: [
                                    for (var j = i; j < i + 7; j++)
                                      Expanded(
                                        child: _celda(
                                          DateTime(mes.year, mes.month, j),
                                          visitas,
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final par in {
                            _Filtro.pendientes:
                                'Pendientes · ${visitas.length}',
                            _Filtro.hoy: 'Hoy · ${hoy.length}',
                            _Filtro.vencidas: 'Vencidas · ${vencidas.length}',
                          }.entries)
                            ChoiceChip(
                              label: Text(par.value),
                              selected: _filtro == par.key,
                              onSelected: (_) => setState(() {
                                _filtro = par.key;
                                if (_filtro == _Filtro.hoy) _dia = ahora;
                              }),
                            ),
                        ],
                      ),
                      if (_filtro == _Filtro.dia)
                        Text(
                          'Visitas del ${Fechas.corta(_dia)}',
                          style: tema.textTheme.titleMedium,
                        ),
                    ],
                  );
                }
                if (lista.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Sin visitas pendientes en esta selección.'),
                  );
                }
                final v = lista[index - 1];
                final tarde = v.vencida(ahora);
                return Card(
                  child: ListTile(
                    onTap: () => _abrir(v.ninoId),
                    title: Text(v.nombre),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${tarde ? "Vencida" : "Programada"} · ${Fechas.conHora(v.proxima!)}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: tarde
                                ? tema.colorScheme.error
                                : tema.colorScheme.primary,
                          ),
                        ),
                        Text('${v.comunidad}\nResponsable: ${v.responsable}'),
                      ],
                    ),
                    trailing: const Icon(Icons.chevron_right),
                  ),
                );
              },
            ),
    );
  }

  Widget _celda(DateTime fecha, List<Seguimiento> visitas) {
    if (fecha.month != _dia.month) return const SizedBox.shrink();
    final total = visitas
        .where((v) => DateUtils.isSameDay(v.proxima, fecha))
        .length;
    final colores = Theme.of(context).colorScheme;
    final seleccionada =
        (_filtro == _Filtro.dia || _filtro == _Filtro.hoy) &&
        DateUtils.isSameDay(_dia, fecha);
    return Semantics(
      button: true,
      selected: seleccionada,
      label: '${Fechas.corta(fecha)}, $total pendientes',
      child: InkWell(
        onTap: () => setState(() {
          _dia = fecha;
          _filtro = _Filtro.dia;
        }),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            color: seleccionada
                ? colores.primary
                : total > 0
                ? colores.primaryContainer
                : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${fecha.day}',
                style: TextStyle(
                  color: seleccionada
                      ? colores.onPrimary
                      : total > 0
                      ? colores.onPrimaryContainer
                      : null,
                  fontWeight: total > 0 ? FontWeight.bold : null,
                ),
              ),
              if (total > 0)
                Icon(
                  Icons.circle,
                  size: 7,
                  color: seleccionada
                      ? colores.onPrimary
                      : colores.onPrimaryContainer,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
