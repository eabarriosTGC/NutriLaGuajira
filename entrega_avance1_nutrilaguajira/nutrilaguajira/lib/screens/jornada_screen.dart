import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/repositorio.dart';
import '../services/fechas.dart';
import 'recuperar_historial_screen.dart';
import 'reportes_screen.dart';
import 'seleccion_nino_screen.dart';

class JornadaScreen extends StatefulWidget {
  const JornadaScreen({super.key, this.repo});

  /// Inyectable para pruebas; por defecto usa el repositorio de la app.
  final Repositorio? repo;

  @override
  State<JornadaScreen> createState() => _JornadaScreenState();
}

class _JornadaScreenState extends State<JornadaScreen> {
  Repositorio get _repo => widget.repo ?? AppServices.repo;

  /// Día mostrado, normalizado a medianoche. Se recalcula en cada carga para
  /// que "hoy" no quede congelado si la pantalla vive más allá de la
  /// medianoche.
  DateTime _dia = _hoy();

  late Future<ResumenJornada> _datos = _repo.resumenJornada(_dia);

  static DateTime _hoy() {
    final ahora = DateTime.now();
    return DateTime(ahora.year, ahora.month, ahora.day);
  }

  static bool _esElMismoDia(DateTime uno, DateTime otro) =>
      uno.year == otro.year && uno.month == otro.month && uno.day == otro.day;

  void _actualizar() {
    setState(() {
      _dia = _hoy();
      _datos = _repo.resumenJornada(_dia);
    });
  }

  /// Recarga en cuanto la fecha del teléfono deja de coincidir con la que se
  /// está mostrando, sin esperar a que alguien toque "Actualizar".
  void _revisarCambioDeDia() {
    if (_esElMismoDia(_dia, _hoy())) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _actualizar();
    });
  }

  Future<void> _abrir(Widget pantalla) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => pantalla));
    if (mounted) _actualizar();
  }

  @override
  Widget build(BuildContext context) {
    _revisarCambioDeDia();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi jornada'),
        actions: [
          IconButton(
            onPressed: _actualizar,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: FutureBuilder<ResumenJornada>(
        future: _datos,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: _actualizar,
                child: const Text('No se pudo leer la jornada. Reintentar'),
              ),
            );
          }
          final r = snapshot.requireData;
          final titulo = Theme.of(context).textTheme.titleLarge;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('Preparar el teléfono', style: titulo),
              Text('Cuenta: ${Sesion.nombre}'),
              ListTile(
                title: const Text('Fichas disponibles en este teléfono'),
                trailing: Text('${r.fichas}'),
              ),
              ListTile(
                title: Text(
                  Sesion.esFirebase
                      ? 'Evaluaciones pendientes de subir'
                      : 'Evaluaciones solo locales (demo)',
                ),
                trailing: Text('${r.pendientes}'),
              ),
              OutlinedButton(
                onPressed: () =>
                    _abrir(const SeleccionNinoScreen(consultarFichas: true)),
                child: const Text('Consultar fichas locales'),
              ),
              if (Sesion.esFirebase)
                TextButton(
                  onPressed: () => _abrir(const RecuperarHistorialScreen()),
                  child: const Text('Recuperar mi historial con conexión'),
                ),
              const Divider(height: 32),
              Text('Resumen de hoy', style: titulo),
              Text(Fechas.corta(_dia)),
              ListTile(
                title: const Text('Niños distintos visitados'),
                trailing: Text('${r.ninos}'),
              ),
              ListTile(
                title: const Text('Evaluaciones registradas'),
                trailing: Text('${r.mediciones}'),
              ),
              const Text(
                'Remisiones creadas hoy · último estado disponible en este teléfono',
              ),
              ListTile(
                title: const Text('Pendientes de envío'),
                trailing: Text('${r.porEnviar}'),
              ),
              ListTile(
                title: const Text('Enviadas, sin acuse todavía'),
                trailing: Text('${r.sinConfirmar}'),
              ),
              ListTile(
                title: const Text('Con recepción confirmada'),
                trailing: Text('${r.recibidas}'),
              ),
              OutlinedButton(
                onPressed: () => _abrir(
                  ReportesScreen(
                    fechaInicioInicial: _dia,
                    fechaFinInicial: _dia,
                  ),
                ),
                child: const Text('Exportar evaluaciones de hoy'),
              ),
            ],
          );
        },
      ),
    );
  }
}
