import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/models/alerta_pendiente.dart';
import '../data/models/evaluacion.dart';
import '../data/models/nino.dart';
import '../data/repositorio.dart';
import '../widgets/componentes.dart';
import '../widgets/linea_tiempo_nino.dart';
import '../widgets/progreso_nutricional.dart';
import 'evolucion_nino_screen.dart';

/// Ficha del niño: cabecera con los datos básicos y los tres bloques que
/// alimentan los módulos 1 (evolución), 2 (progreso) y 3 (línea de tiempo).
///
/// Toda la información sale de SQLite (SC.2): `historial(ninoId:)`,
/// `alertasPorInfante` y `ninoPorId` para refrescar la cabecera.
class NinoDetalleScreen extends StatefulWidget {
  const NinoDetalleScreen({super.key, required this.nino, this.repo});

  final Nino nino;

  /// Inyectable para pruebas; por defecto usa el repositorio de la app.
  final Repositorio? repo;

  @override
  State<NinoDetalleScreen> createState() => _NinoDetalleScreenState();
}

class _NinoDetalleScreenState extends State<NinoDetalleScreen> {
  late final Repositorio _repo = widget.repo ?? AppServices.repo;
  late Future<_DatosFicha> _futuro;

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
    return _DatosFicha(
      nino: actualizado ?? widget.nino,
      evaluaciones: evaluaciones,
      alertas: alertas,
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
                const SizedBox(height: 16),
                if (evaluaciones.isEmpty)
                  PanelVacio(
                    icono: Icons.assignment_outlined,
                    titulo: 'Sin tamizajes todavía',
                    mensaje:
                        'Cuando registre un tamizaje aparecerán aquí el '
                        'progreso, la evolución y la línea de tiempo.',
                    accion: FilledButton.icon(
                      onPressed: () => _abrirEvolucion(datos.nino),
                      icon: const Icon(Icons.show_chart),
                      label: const Text('Ver evolución'),
                    ),
                  )
                else ...[
                  TarjetaProgresoNutricional(evaluaciones: evaluaciones),
                  const SizedBox(height: 16),
                  FilledButton.icon(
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
  });

  final Nino nino;
  final List<Evaluacion> evaluaciones;
  final List<AlertaPendiente> alertas;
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
