import '../services/conciliacion.dart';

import 'package:file_selector/file_selector.dart' as archivos;
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../data/repositorio.dart';
import '../services/fechas.dart';

class ResguardoScreen extends StatefulWidget {
  const ResguardoScreen(this.repo, this.uid, {super.key});
  final Repositorio repo;
  final String uid;
  @override
  State<ResguardoScreen> createState() => _ResguardoScreenState();
}

class _ResguardoScreenState extends State<ResguardoScreen> {
  List<int>? paquete;
  String? llave;
  bool ocupado = false;
  Future<void> configurar() async {
    if (!vigente || ocupado) return;
    setState(() => ocupado = true);
    try {
      final f = await archivos.openFile();
      if (f == null || !vigente) return;
      if (await f.length() > 262144) throw const FormatException();
      final version = await widget.repo.instalarPerfil(
        widget.uid,
        await f.readAsString(),
      );
      mensaje = 'Perfil verificado · $version';
    } catch (_) {
      mensaje = 'Perfil rechazado. Verifica la raíz institucional, firma, vigencia y versión.';
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  Future<void> incorporar(Gestion g) async {
    if (!vigente || ocupado || paquete == null || llave == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Continuar ${g.codigo}'),
        content: const Text(
          'Comprueba la procedencia con coordinación. El archivo contiene datos personales y no certifica atención. Se incorporarán solo los eventos compatibles. No se crea la ficha clínica.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continuar gestión'),
          ),
        ],
      ),
    );
    if (!vigente || ok != true) return;
    setState(() => ocupado = true);
    try {
      final cambio = await widget.repo.continuarAlerta(
        widget.uid,
        paquete!,
        llave!,
        g.id,
      );
      if (mounted && vigente) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(cambio ? 'Alerta incorporada' : 'Sin eventos nuevos'),
          ),
        );
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sin cambios. Verifica perfil, cuenta y conflictos con coordinación.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  String mensaje = '';
  Map<String, dynamic>? datos;
  final union = <String, List<Map<String, Object?>>>{};
  final comparacion = <String, String>{};

  Future<void> comparar(Map<String, dynamic> copia) async {
    final locales = {
      for (final g in await widget.repo.gestiones(widget.uid)) g.id: g,
    };
    final eventos = <String, List<Map<String, Object?>>>{};
    for (final r in copia['eventos'] as List) {
      final fila = Map<String, Object?>.from(r);
      eventos.putIfAbsent(fila['gestion'] as String, () => []).add(fila);
    }
    for (final r in copia['gestiones'] as List) {
      final g = Gestion(Map<String, Object?>.from(r));
      if (g.autor != widget.uid || union.containsKey(g.id)) {
        throw const FormatException();
      }
      final local = locales[g.id];
      final unidos = Conciliacion.unir(
        widget.uid,
        g.id,
        local == null ? [] : await widget.repo.eventosGestion(local),
        eventos[g.id] ?? [],
      );
      union[g.id] = unidos.eventos;
      final estado = unidos.conflicto ?? 'Fase derivada · ${unidos.fase}';
      comparacion[g.id] =
          '${local == null ? "Solo en archivo" : "Comparación local"} · ${unidos.eventos.length} eventos · $estado';
    }
  }

  bool get vigente => mounted && widget.repo.autorActual == widget.uid;
  Future<void> ejecutar(bool crear) async {
    if (!vigente || ocupado) return;
    setState(() {
      ocupado = true;
      mensaje = '';
      comparacion.clear();
      union.clear();
      datos = null;
      paquete = null;
      llave = null;
    });
    try {
      if (crear) {
        final copia = await widget.repo.resguardar(widget.uid);
        if (!mounted || !vigente) return;
        final listo = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: const Text('Guarda la clave por separado'),
            content: Column(
              children: [
                const Text(
                  'Esta clave es nueva y solo sirve para este archivo. Transcríbela en papel y entrégala en sobre sellado al custodio designado. Verifica la transcripción antes de salir. No podrás recuperarla. No la compartas con el archivo.',
                ),
                Text(copia.clave),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Guardé la clave'),
              ),
            ],
          ),
        );
        if (!vigente || listo != true) return;
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                copia.archivo,
                mimeType: 'application/octet-stream',
              ),
            ],
            fileNameOverrides: [
              'alertas-${DateTime.now().millisecondsSinceEpoch}.nlg',
            ],
          ),
        );
        mensaje = 'Verifica que la copia abra en otro equipo. Compartir no confirma el respaldo.';
      } else {
        final archivo = await archivos.openFile();
        if (!vigente || archivo == null) return;
        if (await archivo.length() > Resguardo.maxBytes) {
          throw const FormatException();
        }
        if (!mounted || !vigente) return;
        String codigo = '';
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: const Text('Abrir copia de alertas'),
            content: TextField(
              autocorrect: false,
              enableSuggestions: false,
              obscureText: true,
              onChanged: (v) => codigo = v.trim(),
              decoration: const InputDecoration(labelText: 'Clave del paquete'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Consultar'),
              ),
            ],
          ),
        );
        if (!vigente || ok != true) return;
        final bytes = await archivo.readAsBytes();
        final abierta = await widget.repo.consultarResguardo(
          widget.uid,
          bytes,
          codigo,
        );
        await comparar(abierta);
        if (vigente) {
          datos = abierta;
          paquete = bytes;
          llave = codigo;
        }
      }
    } catch (_) {
      mensaje = crear
          ? 'No se pudo compartir. Comprueba que haya alertas y espacio disponible.'
          : 'No se pudo abrir. Comprueba archivo, clave y cuenta original.';
    } finally {
      if (mounted) {
        setState(() {
          ocupado = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final copia = datos;
    return Scaffold(
      appBar: AppBar(title: const Text('Resguardo de alertas')),
      body: !vigente
          ? const Text('Sesión modificada')
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Necesitas la cuenta original y la clave de esta copia. Iniciar sesión no recupera la clave. Solo alertas y acciones de esta cuenta. Guarda el archivo cifrado fuera del teléfono por un canal autorizado. Contiene datos sensibles. Con otra cuenta la copia no abre. Importa primero el perfil firmado para reanudar alertas. No se restauran fichas.',
                ),
                OutlinedButton(
                  onPressed: ocupado ? null : configurar,
                  child: const Text('Importar perfil firmado'),
                ),
                FilledButton(
                  onPressed: ocupado ? null : () => ejecutar(true),
                  child: const Text('Crear archivo cifrado'),
                ),
                OutlinedButton(
                  onPressed: ocupado ? null : () => ejecutar(false),
                  child: const Text('Consultar archivo'),
                ),
                if (ocupado) const LinearProgressIndicator(),
                if (mensaje.isNotEmpty) Text(mensaje),
                if (copia != null) ...[
                  Text(
                    'Copia del ${Fechas.conHora(DateTime.parse(copia["fecha"]).toLocal())} · Vista previa',
                  ),
                  for (final r in copia['gestiones'] as List)
                    vista(Gestion(Map<String, Object?>.from(r))),
                ],
              ],
            ),
    );
  }

  Widget vista(Gestion g) => ExpansionTile(
    title: Text('${g.codigo} · ${g.nombre}'),
    subtitle: Text(
      '${g.motivo} · ${g.descripcion} · ${g.regla} · preliminar${g.revisar ? " · revisar" : ""}${g.fueraTabla ? " · sin clasificación válida" : ""}',
    ),
    children: [
      Text(comparacion[g.id] ?? 'Pendiente de comparación'),
      if (g.activa && !g.revisar)
        FilledButton(
          onPressed: ocupado ? null : () => incorporar(g),
          child: const Text('Reanudar en este teléfono'),
        ),
      Text('Detección · ${Fechas.conHora(g.inicio)}'),
      if (g.proximo != null) Text('${g.meta} · ${Fechas.conHora(g.proximo!)}'),
      const Text('Eventos combinados para revisión · sin guardar'),
      for (final e in union[g.id]!)
        ListTile(
          title: Text(
            '${e["accion"]} · ${Fechas.conHora(DateTime.fromMillisecondsSinceEpoch(e["instante"] as int))}',
          ),
          subtitle: Text(
            '${e["evidencia"]} · ${e["responsable"] ?? e["autor"]} · ${e["dispositivo"] ?? "Origen anterior"}',
          ),
        ),
    ],
  );
}
