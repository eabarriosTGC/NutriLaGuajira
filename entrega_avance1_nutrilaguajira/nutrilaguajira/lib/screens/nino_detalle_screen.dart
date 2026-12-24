import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/models/alerta_pendiente.dart';
import '../data/models/evaluacion.dart';
import '../data/models/nino.dart';
import '../data/models/remision.dart';
import '../data/repositorio.dart';
import '../services/remision_service.dart';
import '../services/decision_campo.dart';
import '../widgets/aviso_campo.dart';
import '../widgets/componentes.dart';
import '../widgets/linea_tiempo_nino.dart';
import '../widgets/progreso_nutricional.dart';
import '../widgets/remisiones_widgets.dart';
import 'evaluacion_form_screen.dart';
import 'seguimiento_screen.dart';
import 'evolucion_nino_screen.dart';
import '../services/fechas.dart';

/// Ficha del niño: cabecera con los datos básicos y los tres bloques que
/// alimentan los módulos 1 (evolución), 2 (progreso) y 3 (línea de tiempo).
///
/// Toda la información sale de SQLite (SC.2): `historial(ninoId:)`,
/// `alertasPorInfante` y `ninoPorId` para refrescar la cabecera.
class NinoDetalleScreen extends StatefulWidget {
  const NinoDetalleScreen({
    super.key,
    required this.nino,
    this.repo,
    this.remisiones,
  });

  final Nino nino;

  /// Inyectable para pruebas; por defecto usa el repositorio de la app.
  final Repositorio? repo;

  /// Inyectable para pruebas; por defecto usa el servicio de la app.
  final RemisionService? remisiones;

  @override
  State<NinoDetalleScreen> createState() => _NinoDetalleScreenState();
}

class _NinoDetalleScreenState extends State<NinoDetalleScreen> {
  late final Repositorio _repo = widget.repo ?? AppServices.repo;
  late Future<_DatosFicha> _futuro;

  RemisionService? get _servicio =>
      widget.remisiones ?? (AppServices.listo ? AppServices.remisiones : null);

  @override
  void initState() {
    super.initState();
    _futuro = _cargar();
  }

  Future<_DatosFicha> _cargar() async {
    final id = widget.nino.id;
    if (id == null) {
      throw StateError('El infante todavía no tiene id local');
    }
    final evaluaciones = await _repo.historial(ninoId: id);
    final alertas = await _repo.alertasPorInfante(id);
    final actualizado = await _repo.ninoPorId(id);
    final nino = actualizado ?? widget.nino;
    final remisiones = (nino.autorUid != null && nino.uuid != null)
        ? await _repo.remisionesPorNino(nino.uuid!, emisorUid: nino.autorUid)
        : const <Remision>[];
    return _DatosFicha(
      nino: nino,
      evaluaciones: evaluaciones,
      alertas: alertas,
      remisiones: remisiones,
    );
  }

  Future<void> _actualizarRemisiones() async {
    final nino = widget.nino;
    final servicio = _servicio;
    final uid = Sesion.uid;
    if (servicio != null && uid != null && nino.autorUid == uid) {
      final resultado = await servicio.actualizarEmitidas(uid);
      if (mounted && resultado.detalle.isNotEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(resultado.detalle)));
      }
    }
    if (!mounted) return;
    // Cuerpo con bloque, no flecha: `setState(() => _futuro = _cargar())`
    // devuelve el Future de la asignación y Flutter aborta con
    // "Instead of performing asynchronous work inside a call to setState()",
    // dejando la pantalla con los datos viejos.
    setState(() {
      _futuro = _cargar();
    });
  }

  Future<void> _nuevaMedicion(Nino nino) async {
    final guardada = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => EvaluacionFormScreen(nino: nino, volverAFicha: true),
      ),
    );
    if (!mounted || guardada != true) return;
    setState(() {
      _futuro = _cargar();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Visita guardada en este teléfono')),
    );
  }

  void _abrirEvolucion(Nino nino) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EvolucionNinoScreen(nino: nino)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ficha del niño')),
      body: SafeArea(
        child: FutureBuilder<_DatosFicha>(
          future: _futuro,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return PanelVacio(
                icono: Icons.error_outline,
                titulo: 'No se pudo leer la ficha del niño',
                mensaje: '${snapshot.error}',
              );
            }

            final datos = snapshot.data!;
            final evaluaciones = datos.evaluaciones;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _CabeceraNino(
                  nino: datos.nino,
                  ultimaEvaluacion: evaluaciones.isEmpty
                      ? null
                      : evaluaciones.first,
                ),
                if (evaluaciones.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('Datos del último tamizaje'),
                  Text(DecisionCampo.lectura(evaluaciones.first)),
                  AvisoCampo(DecisionCampo.de(evaluaciones.first)),
                ],
                const SizedBox(height: 8),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => _nuevaMedicion(datos.nino),
                  icon: const Icon(Icons.add),
                  label: const Text('Nueva medición'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          SeguimientoScreen(repo: _repo, nino: datos.nino),
                    ),
                  ),
                  icon: const Icon(Icons.event_note_outlined),
                  label: const Text('Visitas e intervenciones'),
                ),
                if (datos.remisiones.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  RemisionesDelNinoCard(
                    remisiones: datos.remisiones,
                    onActualizar: _actualizarRemisiones,
                  ),
                ],
                const SizedBox(height: 16),
                if (evaluaciones.isEmpty)
                  PanelVacio(
                    icono: Icons.assignment_outlined,
                    titulo: 'Sin tamizajes todavía',
                    mensaje:
                        'Cuando registre un tamizaje aparecerán aquí el '
                        'progreso, la evolución y la línea de tiempo.',
                  )
                else ...[
                  TarjetaProgresoNutricional(evaluaciones: evaluaciones),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => _abrirEvolucion(datos.nino),
                    icon: const Icon(Icons.show_chart),
                    label: const Text('Ver evolución'),
                  ),
                  const SizedBox(height: 24),
                  LineaTiempoNino(
                    evaluaciones: evaluaciones,
                    alertas: datos.alertas,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Datos que necesita la ficha, resueltos en una sola carga.
class _DatosFicha {
  const _DatosFicha({
    required this.nino,
    required this.evaluaciones,
    required this.alertas,
    required this.remisiones,
  });

  final Nino nino;
  final List<Evaluacion> evaluaciones;
  final List<AlertaPendiente> alertas;
  final List<Remision> remisiones;
}

/// Cabecera con nombre, edad, comunidad, sexo y el último estado del semáforo.
class _CabeceraNino extends StatelessWidget {
  const _CabeceraNino({required this.nino, this.ultimaEvaluacion});

  final Nino nino;
  final Evaluacion? ultimaEvaluacion;

  @override
  Widget build(BuildContext context) {
    final ultima = ultimaEvaluacion;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    nino.nombreCompleto,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (ultima != null) ...[
                  const SizedBox(width: 8),
                  ChipSemaforo(
                    claveColor: ultima.color,
                    etiqueta: ultima.clasificacion,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            if (ultima != null)
              FilaDato(
                etiqueta: 'Última visita',
                valor: Fechas.conHora(ultima.fecha.toLocal()),
                icono: Icons.event,
              ),
            FilaDato(
              etiqueta: 'Edad',
              valor: '${nino.edadMeses} meses',
              icono: Icons.child_care,
            ),
            FilaDato(
              etiqueta: 'Comunidad',
              valor: nino.comunidad,
              icono: Icons.location_on_outlined,
            ),
            FilaDato(
              etiqueta: 'Sexo',
              valor: nino.sexoEtiqueta,
              icono: Icons.person_outline,
            ),
          ],
        ),
      ),
    );
  }
}
