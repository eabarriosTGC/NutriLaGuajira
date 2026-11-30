import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app_services.dart';
import '../data/models/resumen_zona.dart';
import '../data/repositorio.dart';
import '../services/conectividad_service.dart';
import '../services/fechas.dart';
import '../widgets/componentes.dart';
import '../widgets/mapa_lienzo_respaldo.dart';

/// Mapa de riesgo por ranchería (módulo 4, S4.2-S4.7).
///
/// Contrato fijo para el módulo 4: `flutter_map` con teselas de OpenStreetMap y
/// respaldo de lienzo simplificado cuando no hay conexión (SC.4). Los datos
/// salen solo de SQLite (`Repositorio.resumenPorRancheria`), nunca de Firestore
/// (SC.2).
class MapaRiesgoScreen extends StatelessWidget {
  const MapaRiesgoScreen({super.key, this.repo});

  /// Inyectable para pruebas; por defecto usa el repositorio de la app.
  final Repositorio? repo;

  /// Estado de red inyectable en pruebas, con la misma convención que
  /// `AppServices.localizacion`. En producción habla con `connectivity_plus`.
  static Conectividad conectividad = ConectividadPlus();

  /// Identificador enviado a OpenStreetMap en el `User-Agent`, como exige su
  /// política de uso de teselas. Coincide con el `applicationId` de Android.
  static const String userAgentPackageName = 'co.edu.uniguajira.nutrilaguajira';

  /// Fábrica de teselas inyectable en pruebas: evita descargar teselas reales
  /// (y con ello depender de la red) al montar el mapa. En producción queda en
  /// `null` y `TileLayer` usa `NetworkTileProvider`.
  static TileProvider Function()? tileProviderParaPruebas;

  @override
  Widget build(BuildContext context) => _MapaRiesgoBody(
    repo: repo,
    conectividad: conectividad,
    tileProvider: tileProviderParaPruebas,
  );
}

/// Cuerpo con estado: carga el consolidado, escucha la red y decide entre el
/// mapa real y el lienzo de respaldo.
class _MapaRiesgoBody extends StatefulWidget {
  const _MapaRiesgoBody({
    required this.conectividad,
    this.repo,
    this.tileProvider,
  });

  final Repositorio? repo;
  final Conectividad conectividad;
  final TileProvider Function()? tileProvider;

  @override
  State<_MapaRiesgoBody> createState() => _MapaRiesgoBodyState();
}

class _MapaRiesgoBodyState extends State<_MapaRiesgoBody> {
  late final Repositorio _repo = widget.repo ?? AppServices.repo;

  StreamSubscription<bool>? _suscripcion;

  bool _cargando = true;
  Object? _error;
  List<ResumenZona> _zonas = const [];

  /// `false` mientras `connectivity_plus` no confirme radio de red.
  bool _hayRed = false;

  /// El `TileLayer` falló (por ejemplo: hay Wi-Fi pero no Internet).
  bool _teselasFallan = false;

  bool get _enRespaldo => !_hayRed || _teselasFallan;

  @override
  void initState() {
    super.initState();
    _escucharRed();
    _cargar();
  }

  @override
  void dispose() {
    _suscripcion?.cancel();
    super.dispose();
  }

  void _escucharRed() {
    try {
      _suscripcion = widget.conectividad.cambios().listen((hayRed) {
        if (!mounted || hayRed == _hayRed) return;
        setState(() => _hayRed = hayRed);
      }, onError: (Object _) {});
    } catch (_) {
      // Si el plugin no está disponible seguimos offline: SQLite tiene todo.
    }
  }

  Future<void> _cargar() async {
    try {
      final zonas = await _repo.resumenPorRancheria();
      final hayRed = await _leerRed();
      if (!mounted) return;
      setState(() {
        _zonas = zonas;
        _hayRed = hayRed;
        _cargando = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _cargando = false;
      });
    }
  }

  Future<bool> _leerRed() async {
    try {
      return await widget.conectividad.hayRed();
    } catch (_) {
      return false;
    }
  }

  /// Una tesela falló: pasamos al lienzo propio para no dejar el mapa en blanco.
  Future<void> _alFallarTesela() async {
    if (_teselasFallan) return;
    // El error puede llegar dentro del `build` del mapa; se difiere un
    // microtask para no llamar a `setState` durante la construcción.
    await Future<void>.value();
    if (!mounted || _teselasFallan) return;
    setState(() => _teselasFallan = true);
  }

  Future<void> _abrirResumen(ResumenZona zona) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => _ResumenRancheria(zona: zona),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mapa de riesgo')),
      body: SafeArea(child: _contenido(context)),
    );
  }

  Widget _contenido(BuildContext context) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    final error = _error;
    if (error != null) {
      return PanelVacio(
        icono: Icons.error_outline,
        titulo: 'No se pudo leer el mapa',
        mensaje:
            'No fue posible leer las rancherías guardadas en este teléfono. '
            'Detalle: $error',
      );
    }

    if (_zonas.isEmpty) {
      return const PanelVacio(
        icono: Icons.map_outlined,
        titulo: 'Sin rancherías registradas',
        mensaje:
            'Registra un tamizaje para ver en el mapa las rancherías con '
            'casos.',
      );
    }

    final conUbicacion = _zonas
        .where((z) => z.tieneUbicacionCritico)
        .toList(growable: false);
    final sinUbicacion = _zonas
        .where((z) => !z.tieneUbicacionCritico)
        .toList(growable: false);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Encabezado(zonas: _zonas),
        const SizedBox(height: 12),
        if (_enRespaldo) ...[
          const _AvisoSinConexion(),
          const SizedBox(height: 12),
        ],
        if (conUbicacion.isEmpty)
          const _AvisoSinCoordenadas()
        else
          _MarcoMapa(
            child: _enRespaldo
                ? MapaLienzoRespaldo(
                    zonas: conUbicacion,
                    alTocar: _abrirResumen,
                  )
                : _mapa(conUbicacion),
          ),
        if (conUbicacion.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _enRespaldo
                ? 'Lienzo de respaldo: toca un círculo para ver el resumen de '
                      'la comunidad.'
                : 'Toca un marcador para ver el resumen de la comunidad.',
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (sinUbicacion.isNotEmpty) ...[
          const SizedBox(height: 16),
          _SinUbicacion(zonas: sinUbicacion),
        ],
      ],
    );
  }

  Widget _mapa(List<ResumenZona> zonas) {
    final puntos = [
      for (final zona in zonas)
        LatLng(zona.latitudCritico!, zona.longitudCritico!),
    ];
    final centro = puntos.reduce(
      (a, b) => LatLng(
        (a.latitude + b.latitude) / 2,
        (a.longitude + b.longitude) / 2,
      ),
    );

    return FlutterMap(
      options: MapOptions(
        initialCenter: centro,
        initialZoom: 11,
        minZoom: 3,
        maxZoom: 18,
        initialCameraFit: puntos.length > 1
            ? CameraFit.coordinates(
                coordinates: puntos,
                padding: const EdgeInsets.all(48),
                maxZoom: 13,
              )
            : null,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: MapaRiesgoScreen.userAgentPackageName,
          maxNativeZoom: 19,
          tileProvider: widget.tileProvider?.call(),
          errorTileCallback: (_, _, _) => _alFallarTesela(),
        ),
        MarkerLayer(
          markers: [
            for (final zona in zonas)
              Marker(
                key: ValueKey('mapa-marcador-${zona.rancheria}'),
                point: LatLng(zona.latitudCritico!, zona.longitudCritico!),
                width: 44,
                height: 44,
                child: _MarcadorRancheria(
                  zona: zona,
                  alTocar: () => _abrirResumen(zona),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Marcador del mapa real: círculo del color de la criticidad, tocable (S4.6).
class _MarcadorRancheria extends StatelessWidget {
  const _MarcadorRancheria({required this.zona, required this.alTocar});

  final ResumenZona zona;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final clave = criticidadDe(zona);
    return Semantics(
      button: true,
      label: '${zona.rancheria}: ${etiquetaCriticidad(clave)}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: alTocar,
        child: Center(
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colorCriticidad(clave),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              '${zona.total}',
              style: TextStyle(
                color: textoCriticidad(clave),
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Resumen de la comunidad al tocar un marcador o un círculo (S4.7).
class _ResumenRancheria extends StatelessWidget {
  const _ResumenRancheria({required this.zona});

  final ResumenZona zona;

  @override
  Widget build(BuildContext context) {
    final clave = criticidadDe(zona);
    final texto = Theme.of(context).textTheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              zona.rancheria,
              style: texto.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            ChipSemaforo(
              claveColor: claveSemaforo(clave),
              etiqueta: etiquetaCriticidad(clave),
            ),
            const SizedBox(height: 12),
            FilaDato(
              icono: Icons.child_care,
              etiqueta: 'Niños evaluados',
              valor: '${zona.total}',
            ),
            FilaDato(
              icono: Icons.warning_rounded,
              etiqueta: 'Casos rojos',
              valor: '${zona.rojos}',
            ),
            FilaDato(
              icono: Icons.error_outline,
              etiqueta: 'En riesgo (amarillo)',
              valor: '${zona.amarillos}',
            ),
            FilaDato(
              icono: Icons.check_circle_outline,
              etiqueta: 'Sin riesgo (verde)',
              valor: '${zona.verdes}',
            ),
            FilaDato(
              icono: Icons.event_outlined,
              etiqueta: 'Última evaluación',
              valor: Fechas.corta(zona.ultimaFecha),
            ),
          ],
        ),
      ),
    );
  }
}

/// Encabezado con el consolidado local (SC.2: solo SQLite).
class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.zonas});

  final List<ResumenZona> zonas;

  @override
  Widget build(BuildContext context) {
    final rojos = zonas.fold<int>(0, (suma, zona) => suma + zona.rojos);
    final tamizajes = zonas.fold<int>(0, (suma, zona) => suma + zona.total);
    final conGps = zonas.where((z) => z.tieneUbicacionCritico).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Resumen del mapa',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            FilaDato(
              icono: Icons.place_outlined,
              etiqueta: 'Rancherías',
              valor: '${zonas.length}',
            ),
            FilaDato(
              icono: Icons.gps_fixed,
              etiqueta: 'Con GPS',
              valor: '$conGps',
            ),
            FilaDato(
              icono: Icons.warning_rounded,
              etiqueta: 'Casos rojos',
              valor: '$rojos',
            ),
            FilaDato(
              icono: Icons.child_care,
              etiqueta: 'Tamizajes',
              valor: '$tamizajes',
            ),
          ],
        ),
      ),
    );
  }
}

/// Aviso explícito del modo de respaldo (S4.4 / SC.4).
class _AvisoSinConexion extends StatelessWidget {
  const _AvisoSinConexion();

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: esquema.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: esquema.error),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cloud_off, color: esquema.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mapa no disponible sin conexión',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: esquema.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Se muestra un lienzo simplificado con las rancherías '
                  'guardadas en este teléfono.',
                  style: TextStyle(
                    fontSize: 13,
                    color: esquema.onErrorContainer,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Las rancherías sin GPS no se dibujan, pero tampoco desaparecen del reporte.
class _SinUbicacion extends StatelessWidget {
  const _SinUbicacion({required this.zonas});

  final List<ResumenZona> zonas;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.location_off_outlined, color: esquema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sin ubicación registrada',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Estas rancherías se reportan, pero no se dibujan en el mapa '
              'porque no tienen GPS capturado.',
              style: TextStyle(fontSize: 13, color: esquema.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            for (final zona in zonas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    ChipSemaforo(
                      claveColor: claveSemaforo(criticidadDe(zona)),
                      etiqueta: zona.rancheria,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${zona.total} evaluados · ${zona.rojos} rojos',
                        style: TextStyle(color: esquema.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Aviso cuando ninguna ranchería tiene coordenadas.
class _AvisoSinCoordenadas extends StatelessWidget {
  const _AvisoSinCoordenadas();

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: esquema.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: esquema.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.location_off_outlined, color: esquema.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Ninguna ranchería tiene coordenadas GPS registradas, así que '
              'no hay puntos que dibujar. El consolidado sigue abajo.',
              style: TextStyle(color: esquema.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

/// Marco redondeado que contiene el mapa real o el lienzo de respaldo.
class _MarcoMapa extends StatelessWidget {
  const _MarcoMapa({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 320,
        decoration: BoxDecoration(
          border: Border.all(color: esquema.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
        child: child,
      ),
    );
  }
}
