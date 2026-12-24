import 'package:flutter/material.dart';

import '../services/decision_campo.dart';
import '../widgets/aviso_campo.dart';

import '../data/models/control_nutricional.dart';

import '../app_services.dart';
import '../data/models/evaluacion.dart';
import '../data/repositorio.dart';
import '../services/fechas.dart';
import '../services/nutricion_service.dart';
import '../services/remision_service.dart';
import '../theme/semaforo.dart';
import '../widgets/componentes.dart';
import '../widgets/remisiones_widgets.dart';
import '../widgets/semaforo_pictograma.dart';
import 'nino_detalle_screen.dart';
import '../services/formato_z.dart';

/// Detalle de una evaluación guardada (abierta desde el historial).
class DetalleEvaluacionScreen extends StatelessWidget {
  const DetalleEvaluacionScreen({
    super.key,
    required this.evaluacion,
    this.repo,
    this.remisiones,
  });

  final Evaluacion evaluacion;

  /// Inyectable para pruebas; por defecto usa el repositorio de la app.
  final Repositorio? repo;

  /// Inyectable para pruebas; por defecto usa el servicio de la app.
  final RemisionService? remisiones;

  /// Abre la ficha del niño dueño de esta evaluación.
  ///
  /// La fuente de verdad es SQLite: si el infante no está en el dispositivo se
  /// avisa con un `SnackBar` y no se navega.
  Future<void> _abrirFicha(BuildContext context) async {
    final repositorio = repo ?? (AppServices.listo ? AppServices.repo : null);
    if (repositorio == null) {
      _avisar(context, 'La base local todavía no está disponible.');
      return;
    }

    final nino = await repositorio.ninoPorId(evaluacion.ninoId);
    if (!context.mounted) return;
    if (nino == null) {
      _avisar(context, 'No se encontró la ficha del niño en este dispositivo.');
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NinoDetalleScreen(nino: nino, repo: repositorio),
      ),
    );
  }

  void _avisar(BuildContext context, String mensaje) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(mensaje)));
  }

  @override
  Widget build(BuildContext context) {
    final decision = DecisionCampo.de(evaluacion);
    final esquema = Theme.of(context).colorScheme;
    final clasificacion = ClasificacionNutricional.desdeClave(evaluacion.color);
    final recomendacion = NutricionService.recomendacionPara(
      clasificacion,
      edema: evaluacion.edema,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Detalle del tamizaje')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (decision.visible) AvisoCampo(decision),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                DecisionCampo.lectura(evaluacion),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const Text('Semáforo de déficit · P/T, perímetro braquial y edema'),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Semaforo.fondoDesdeClave(evaluacion.color),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  // S7.1-S7.2: pictograma grande + frase clara en el detalle.
                  SemaforoNutricional(
                    compacto: true,
                    claveColor: evaluacion.color,
                    etiqueta: evaluacion.clasificacion,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          evaluacion.clasificacion,
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                            color: Semaforo.textoDesdeClave(evaluacion.color),
                          ),
                        ),
                        Text(
                          'Z Peso/Talla ${formatearPt(evaluacion.zPesoTalla)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Semaforo.textoDesdeClave(evaluacion.color),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      evaluacion.ninoNombre ?? 'Infante',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    FilaDato(
                      etiqueta: 'Fecha y hora',
                      valor: Fechas.conHora(evaluacion.fecha),
                      icono: Icons.schedule,
                    ),
                    FilaDato(
                      etiqueta: 'Edad',
                      valor: '${evaluacion.edadMeses} meses',
                      icono: Icons.child_care,
                    ),
                    FilaDato(
                      etiqueta: 'Z Talla/Edad',
                      valor: formatearZOpcional(evaluacion.zTallaEdad),
                      icono: Icons.height,
                    ),
                    FilaDato(
                      etiqueta: 'Z Peso/Edad',
                      valor: formatearZOpcional(evaluacion.zPesoEdad),
                      icono: Icons.monitor_weight_outlined,
                    ),
                    FilaDato(
                      etiqueta: 'Peso',
                      valor: '${evaluacion.pesoKg.toStringAsFixed(2)} kg',
                      icono: Icons.monitor_weight_outlined,
                    ),
                    FilaDato(
                      etiqueta: 'Talla',
                      valor: '${evaluacion.tallaCm.toStringAsFixed(1)} cm',
                      icono: Icons.straighten,
                    ),
                    FilaDato(
                      etiqueta: 'MUAC',
                      valor: '${evaluacion.muacCm.toStringAsFixed(1)} cm',
                      icono: Icons.accessibility_new,
                    ),
                    FilaDato(
                      etiqueta: 'Edema bilateral',
                      valor: evaluacion.edema ? 'Sí' : 'No',
                      icono: Icons.water_drop_outlined,
                    ),
                    FilaDato(
                      etiqueta: 'Comunidad',
                      valor: evaluacion.comunidad ?? '—',
                      icono: Icons.location_on_outlined,
                    ),
                    FilaDato(
                      etiqueta: 'Ubicación',
                      valor: evaluacion.ubicacionTexto ?? 'No capturada',
                      icono: Icons.my_location,
                    ),
                    FilaDato(
                      etiqueta: 'Sincronizado',
                      valor: evaluacion.sincronizado
                          ? 'Sí'
                          : 'No (pendiente de sincronizar)',
                      icono: evaluacion.sincronizado
                          ? Icons.cloud_done
                          : Icons.cloud_off,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (evaluacion.control case final control?)
              Card(
                child: ExpansionTile(
                  title: Text(control.datos['modalidad']!),
                  subtitle: const Text(
                    'Control privado · No se incluye en la remisión',
                  ),
                  children: [
                    for (final e in control.datos.entries)
                      if (e.key != 'modalidad')
                        ListTile(
                          title: Text(ControlNutricional.etiquetas[e.key]!),
                          subtitle: Text(e.value),
                        ),
                  ],
                ),
              ),
            RemisionEvaluacionCard(
              evaluacion: evaluacion,
              repo: repo,
              servicio: remisiones,
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.rule_outlined, color: esquema.primary),
                        const SizedBox(width: 8),
                        const Text(
                          'Criterios aplicados',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final criterio in evaluacion.observacion.split(' | '))
                      if (criterio.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            '· $criterio',
                            style: const TextStyle(height: 1.35),
                          ),
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.medical_information_outlined,
                          color: esquema.primary,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Recomendación',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      decision.orientar(evaluacion, recomendacion),
                      style: const TextStyle(fontSize: 15, height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => _abrirFicha(context),
              icon: const Icon(Icons.assignment_ind),
              label: const Text('Ficha del niño'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Volver al historial'),
            ),
          ],
        ),
      ),
    );
  }
}
