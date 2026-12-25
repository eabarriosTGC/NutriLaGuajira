import 'resguardo_screen.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/repositorio.dart';
import '../services/fechas.dart';

String _tiempo(Gestion g) {
  final minutos = DateTime.now().difference(g.inicio).inMinutes;
  return minutos < 0
      ? 'Revisar reloj'
      : minutos < 60
      ? '$minutos min'
      : '${minutos ~/ 60} h ${minutos % 60} min';
}

class ColaGestion extends StatefulWidget {
  const ColaGestion(this.repo, this.uid, {super.key});
  final Repositorio repo;
  final String uid;
  @override
  State<ColaGestion> createState() => _ColaGestionState();
}

class _ColaGestionState extends State<ColaGestion> {
  late Future<List<Gestion>> datos;
  late final Timer reloj;
  void cargar() => datos = widget.repo.gestiones(widget.uid);
  @override
  void initState() {
    super.initState();
    cargar();
    reloj = Timer.periodic(const Duration(minutes: 1), (_) => setState(cargar));
  }

  @override
  void didUpdateWidget(ColaGestion old) {
    super.didUpdateWidget(old);
    cargar();
  }

  @override
  void dispose() {
    reloj.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Gestion>>(
    future: datos,
    builder: (context, s) {
      if (widget.uid != widget.repo.autorActual) return const SizedBox.shrink();
      final activas = (s.data ?? []).where((g) => g.activa).toList();
      final pendientes = activas.where((g) => g.sinGestion).toList()
        ..sort((a, b) => a.inicio.compareTo(b.inicio));
      final resumen = pendientes.isEmpty
          ? 'Gestión local e historial'
          : '${pendientes.length} sin gestión · más antigua hace ${_tiempo(pendientes.first)}';
      return Card(
        child: ListTile(
          leading: Icon(
            activas.isEmpty
                ? Icons.assignment_outlined
                : Icons.notification_important_outlined,
          ),
          title: Text(
            s.hasError
                ? 'No se pudo leer la cola'
                : s.hasData
                ? 'Alertas por gestionar · ${activas.length}'
                : 'Consultando alertas…',
          ),
          subtitle: Text(
            '${activas.where((g) => g.vencida(DateTime.now())).length} con plazo alcanzado · $resumen',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => GestionScreen(widget.repo, widget.uid),
              ),
            );
            if (mounted) setState(cargar);
          },
        ),
      );
    },
  );
}

class GestionScreen extends StatefulWidget {
  const GestionScreen(this.repo, this.uid, {super.key});
  final Repositorio repo;
  final String uid;
  @override
  State<GestionScreen> createState() => _GestionScreenState();
}

class _GestionScreenState extends State<GestionScreen> {
  late Future<List<Gestion>> datos = widget.repo.gestiones(widget.uid);
  bool escaladas = false;
  bool auditoria = false;
  bool historial = false;
  bool ocupado = false;
  late final Timer reloj;
  @override
  void initState() {
    super.initState();
    reloj = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    reloj.cancel();
    super.dispose();
  }

  void aviso(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> abrirResguardo() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ResguardoScreen(widget.repo, widget.uid),
      ),
    );
    if (mounted && widget.repo.autorActual == widget.uid) {
      setState(() {
        datos = widget.repo.gestiones(widget.uid);
        historial = false;
        auditoria = false;
        escaladas = false;
      });
    }
  }

  Future<void> revisar(Gestion g) async {
    if (ocupado || widget.repo.autorActual != widget.uid) return;
    String respuesta = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(g.solicitud!),
        content: Column(
          children: [
            const Text(
              'Si se agrega un evento antes de aplicar la firma, solicita una nueva revisión. El supervisor debe comprobar el historial y firmar este reto en su equipo. Nunca introduzcas la clave privada.',
            ),
            SelectableText(g.reto),
            TextField(
              onChanged: (v) => respuesta = v.trim(),
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Respuesta firmada'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Verificar y aplicar'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true || ocupado) return;
    setState(() => ocupado = true);
    try {
      await widget.repo.revisarSolicitud(g, respuesta);
      aviso('Decisión registrada en el historial.');
    } catch (_) {
      aviso(
        'Firma no aplicada. Si cambió el historial o el perfil, el reto caducó. Solicita una nueva revisión.',
      );
    } finally {
      if (mounted) {
        setState(() {
          ocupado = false;
          datos = widget.repo.gestiones(widget.uid);
        });
      }
    }
  }

  Future<void> registrar(Gestion g, String accion) async {
    if (ocupado || widget.repo.autorActual != widget.uid) return;
    setState(() => ocupado = true);
    try {
      if (accion == 'SMS preparado') {
        final uri = g.sms;
        if (uri == null) {
          aviso('Falta una ruta institucional. Usa el canal acordado.');
          return;
        }
        await widget.repo.actuar(
          g,
          accion,
          'Borrador local. Envío y recepción sin verificar.',
        );
        if (!mounted || widget.repo.autorActual != widget.uid) return;
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        aviso(
          ok
              ? 'Verifica el destinatario. Registra el intento por separado.'
              : 'No se abrió la aplicación de mensajes.',
        );
        return;
      }
      String nota = '';
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(accion),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                accion == 'Solicitar cierre administrativo'
                    ? 'Solicitud pendiente de revisión. Indica evidencia de atención y quién la verificó. No equivale a alta clínica.'
                    : accion == 'Solicitar no aplica'
                    ? 'Explica el error de captura o la razón de exclusión. La alerta seguirá activa hasta la revisión.'
                    : 'Registra solo lo ocurrido. Una remisión no acredita atención.',
              ),
              TextField(
                maxLength: 400,
                maxLines: 3,
                onChanged: (v) => nota = v,
                decoration: const InputDecoration(
                  labelText: 'Acción, motivo o evidencia',
                  helperText: 'Sin nombres ni documentos',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Registrar'),
            ),
          ],
        ),
      );
      if (confirmar != true || !mounted) return;
      if (nota.trim().isEmpty) {
        aviso('Falta el motivo o evidencia. La alerta sigue activa.');
        return;
      }
      await widget.repo.actuar(g, accion, nota);
    } catch (_) {
      aviso(
        'No se pudo completar la acción. Revisa el historial antes de reintentar.',
      );
    } finally {
      if (mounted) {
        setState(() {
          ocupado = false;
          datos = widget.repo.gestiones(widget.uid);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Gestión de alertas'),
      actions: [
        if (!widget.uid.startsWith('local:'))
          IconButton(
            tooltip: 'Resguardo cifrado',
            icon: const Icon(Icons.lock_outline),
            onPressed: abrirResguardo,
          ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<List<Gestion>>(
        future: datos,
        builder: (context, s) {
          if (widget.repo.autorActual != widget.uid) {
            return const Text('Sesión modificada');
          }
          if (s.hasError) {
            return TextButton(
              onPressed: () =>
                  setState(() => datos = widget.repo.gestiones(widget.uid)),
              child: const Text('Error de lectura · Reintentar'),
            );
          }
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final pendientes = s.data!
              .where((g) => g.escalar(DateTime.now()))
              .toList();
          final lista = escaladas
              ? pendientes
              : s.data!
                    .where((g) => auditoria ? g.revisar : g.activa != historial)
                    .toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Solo en este teléfono. El registro es manual. Preparar un SMS no garantiza su envío.',
              ),
              SwitchListTile(
                title: Text('Escalar a coordinación · ${pendientes.length}'),
                subtitle: const Text(
                  'Revisión vencida o sin ruta. Contacta al responsable y registra el intento. No hay envío automático.',
                ),
                value: escaladas,
                onChanged: (v) => setState(() {
                  escaladas = v;
                  auditoria = false;
                  historial = false;
                }),
              ),
              if (!escaladas)
                SwitchListTile(
                  title: const Text('Solicitudes e historial por revisar'),
                  value: auditoria,
                  onChanged: (v) => setState(() {
                    auditoria = v;
                    historial = false;
                  }),
                ),
              if (!auditoria && !escaladas)
                SwitchListTile(
                  title: const Text(
                    'Ver cierres administrativos y exclusiones anteriores',
                  ),
                  value: historial,
                  onChanged: (v) => setState(() => historial = v),
                ),
              if (!widget.uid.startsWith('local:') && s.data!.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Antes de salir y al terminar la jornada'),
                  subtitle: const Text(
                    'Guarda una copia fuera del teléfono y la clave por separado. Comprueba que abra.',
                  ),
                  onTap: abrirResguardo,
                ),
              if (lista.isEmpty) const Text('No hay alertas en esta vista.'),
              for (final g in lista)
                Card(
                  child: ExpansionTile(
                    key: ValueKey('${g.id}-${g.revision}'),
                    title: Text('${g.nombre} · ${g.motivo}'),
                    subtitle: Text(
                      [
                        if (g.escalar(DateTime.now()))
                          'Escalar · ${g.encargado}',
                        if (g.recuperada)
                          'Recuperada · verificar evidencia con coordinación'
                        else if (g.evaluacion == null)
                          'Borrador sin evaluación',
                        g.descripcion,
                        g.codigo,
                        if (g.activa && g.destino == null) 'Sin destinatario · contacta a coordinación por el canal acordado',
                        if (g.revisar)
                          g.supervisor == null || g.solicitud == null
                              ? 'Sin revisor disponible'
                              : 'Revisión independiente pendiente',
                        if (g.revisar && g.revisionHasta == null)
                          'Sin plazo de revisión',
                        if (g.revisar && g.revisionHasta != null)
                          DateTime.now().isBefore(g.revisionHasta!)
                              ? 'Revisar antes de ${Fechas.conHora(g.revisionHasta!)}'
                              : 'Revisión vencida',
                        if (g.fueraTabla)
                          'Sin clasificación válida · fuera de tabla',
                        if (g.regla.endsWith('.v1')) 'Preliminar · ${g.nivel}',
                        if (g.activa && g.sinGestion) 'Sin gestión',
                        if (g.accion != null && g.accion != g.fase) g.accion!,
                        if (g.vencida(DateTime.now()))
                          'Plazo de actuación alcanzado',
                        if (g.activa) _tiempo(g),
                      ].join(' · '),
                    ),
                    childrenPadding: const EdgeInsets.all(12),
                    children: [
                      Text('Detección · ${Fechas.conHora(g.inicio)}'),
                      if (g.activa &&
                          g.revisar &&
                          g.solicitud != null &&
                          g.supervisor != null)
                        OutlinedButton(
                          onPressed: ocupado ? null : () => revisar(g),
                          child: const Text(
                            'Revisión con firma del supervisor',
                          ),
                        ),
                      Text('Regla · ${g.regla}'),
                      if (g.activa && g.destino == null)
                        const Text(
                          'Sin ruta institucional configurada. Usa el canal acordado.',
                        ),
                      if (g.destino != null)
                        Text(
                          '${g.institucion} · ${g.territorio} · ${g.destino}',
                        ),
                      if (g.proximo != null)
                        Text(
                          '${g.meta} · ${Fechas.conHora(g.proximo!)} · Meta administrativa. Actúa sin esperar el plazo.',
                        ),
                      if (g.limite != null)
                        Text('Primera acción · ${Fechas.conHora(g.limite!)}'),
                      if (g.activa) ...[
                        FilledButton.icon(
                          onPressed: ocupado || g.sms == null
                              ? null
                              : () => registrar(g, 'SMS preparado'),
                          icon: const Icon(Icons.sms_outlined),
                          label: const Text('Preparar SMS'),
                        ),
                        Wrap(
                          children: [
                            for (final a in g.opciones)
                              TextButton(
                                onPressed: ocupado
                                    ? null
                                    : () => registrar(g, a),
                                child: Text(a),
                              ),
                          ],
                        ),
                      ],
                      FutureBuilder<List<Map<String, Object?>>>(
                        future: widget.repo.eventosGestion(g),
                        builder: (ctx, h) {
                          if (h.hasError) {
                            return const Text('No se pudo leer el historial');
                          }
                          return Column(
                            children: [
                              for (final e
                                  in h.data ?? <Map<String, Object?>>[])
                                ListTile(
                                  title: Text(
                                    '${e["accion"]} · ${Fechas.conHora(DateTime.fromMillisecondsSinceEpoch(e["instante"] as int))}',
                                  ),
                                  subtitle: Text(
                                    '${e["evidencia"]}\nResponsable · ${e["responsable"] ?? e["autor"]}',
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
