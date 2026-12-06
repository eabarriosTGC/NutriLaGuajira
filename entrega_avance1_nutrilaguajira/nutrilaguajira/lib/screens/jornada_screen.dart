import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/repositorio.dart';
import '../services/fechas.dart';
import 'recuperar_historial_screen.dart';
import 'reportes_screen.dart';
import 'seleccion_nino_screen.dart';

class JornadaScreen extends StatefulWidget {
  const JornadaScreen({super.key});

  @override
  State<JornadaScreen> createState() => _JornadaScreenState();
}

class _JornadaScreenState extends State<JornadaScreen> {
  DateTime _dia = DateTime.now();
  late Future<ResumenJornada> _datos = AppServices.repo.resumenJornada(_dia);

  void _actualizar() {
    setState(() {
      _dia = DateTime.now();
      _datos = AppServices.repo.resumenJornada(_dia);
    });
  }

  Future<void> _abrir(Widget pantalla) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => pantalla));
    if (mounted) _actualizar();
  }

  @override
  Widget build(BuildContext context) {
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
