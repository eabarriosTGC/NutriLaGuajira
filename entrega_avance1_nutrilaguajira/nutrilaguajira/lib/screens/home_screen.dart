import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/models/resumen_zona.dart';
import '../data/repositorio.dart';
import '../services/preferencias_app.dart';
import '../services/sync_manager.dart';
import '../widgets/componentes.dart';
import '../widgets/dashboard_promotor.dart';
import 'acerca_de_screen.dart';
import 'alertas_screen.dart';
import 'configuracion_screen.dart';
import 'historial_screen.dart';
import 'login_screen.dart';
import 'mapa_riesgo_screen.dart';
import 'reportes_screen.dart';
import 'zonas_riesgo_screen.dart';

/// Estado de sync que se muestra cuando `AppServices` aún no arrancó (pruebas).
///
/// Es una instancia única para no crear un `ValueNotifier` en cada `build`.
final ValueNotifier<EstadoSync> _syncSinServicio = ValueNotifier(
  const EstadoSync(),
);

/// Pantalla de inicio: dashboard visual del promotor (módulo 5, S5.1-S5.2).
///
/// La parte visual vive en `widgets/dashboard_promotor.dart`; esta pantalla
/// conserva las responsabilidades que ya tenía: ciclo de vida de
/// `AppServices.sync` (iniciar al entrar, pedir sincronización al volver a la
/// app), cierre de sesión y el menú de módulos.
///
/// Todos los agregados salen de SQLite en una sola tanda de consultas en
/// paralelo (`Future.wait`), porque el equipo objetivo es de gama baja (SC.3).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.repo, this.preferencias, this.estadoSync});

  /// Inyectable para pruebas; por defecto usa `AppServices.repo`.
  final Repositorio? repo;

  /// Inyectable para pruebas; por defecto usa `AppServices.preferencias`.
  final PreferenciasApp? preferencias;

  /// Inyectable para pruebas; por defecto el notifier de `AppServices.sync`.
  final ValueListenable<EstadoSync>? estadoSync;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late Future<CargaDashboard> _datos;

  /// Notifier estable: se resuelve una sola vez para poder quitar el listener.
  late final ValueListenable<EstadoSync> _estadoSync;

  /// Último valor de pendientes visto, para no recargar en cada notificación.
  int? _pendientesVisto;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _estadoSync =
        widget.estadoSync ??
        (AppServices.listo ? AppServices.sync.estado : _syncSinServicio);
    _pendientesVisto = _estadoSync.value.pendientes;
    _estadoSync.addListener(_alCambiarSync);
    _datos = _cargarDashboard();
    if (AppServices.listo) {
      unawaited(AppServices.sync.iniciar());
    }
  }

  @override
  void dispose() {
    _estadoSync.removeListener(_alCambiarSync);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver a la app (por ejemplo, tras caminar a un punto con señal) se
    // intenta sincronizar sin bloquear la interfaz.
    if (state == AppLifecycleState.resumed && AppServices.listo) {
      unawaited(AppServices.sync.solicitarSincronizacion());
    }
  }

  Repositorio? get _repo =>
      widget.repo ?? (AppServices.listo ? AppServices.repo : null);

  PreferenciasApp get _preferencias =>
      widget.preferencias ?? AppServices.preferencias;

  /// Momento de la última sincronización ya volcado a `SharedPreferences`.
  /// Evita reescribir la preferencia en cada notificación del `ValueNotifier`.
  DateTime? _ultimaSincronizacionPersistida;

  /// La tarjeta de sincronización se actualiza sola; los agregados se recargan
  /// cuando cambia el número de pendientes (por ejemplo al terminar una
  /// sincronización en segundo plano), sin polling manual.
  ///
  /// También persiste el momento de la última sincronización exitosa (S8.4):
  /// [EstadoSync] vive en memoria, así que sin esto la tarjeta volvería a decir
  /// "Nunca se sincronizó" en cada arranque.
  void _alCambiarSync() {
    _persistirUltimaSincronizacion();
    final pendientes = _estadoSync.value.pendientes;
    if (pendientes == _pendientesVisto) return;
    _pendientesVisto = pendientes;
    _recargar();
  }

  /// Vuelca la última sincronización exitosa a las preferencias.
  ///
  /// Best-effort: si `SharedPreferences` falla, el dashboard sigue funcionando
  /// y la tarjeta cae al valor en memoria de [EstadoSync].
  void _persistirUltimaSincronizacion() {
    final momento = _estadoSync.value.ultimaSincronizacion;
    if (momento == null || momento == _ultimaSincronizacionPersistida) return;
    _ultimaSincronizacionPersistida = momento;
    _preferencias
        .registrarSincronizacion(momento)
        .catchError(
          (Object error) => debugPrint(
            '[NutriLaGuajira] No se pudo guardar la última sincronización: '
            '$error',
          ),
        );
  }

  /// Carga los cinco agregados en paralelo (SC.3).
  ///
  /// Cualquier fallo de SQLite se reporta como [CargaDashboard.error] para que
  /// el dashboard muestre un aviso en lugar de una pantalla roja.
  Future<CargaDashboard> _cargarDashboard() async {
    final repo = _repo;
    if (repo == null) return const CargaDashboard(ResumenDashboard.vacio);

    // "Esta semana" = últimos 7 días desde hoy (ver [ResumenDashboard]).
    final desde = DateTime.now().subtract(const Duration(days: 7));
    try {
      final resultados = await Future.wait<Object?>([
        repo.contarEvaluacionesDesde(desde),
        repo.contarCasosRojos(),
        repo.contarPendientes(),
        repo.ultimaEvaluacionFecha(),
        repo.resumenPorRancheria(),
      ]);
      return CargaDashboard(
        ResumenDashboard(
          tamizajesSemana: resultados[0]! as int,
          casosRojos: resultados[1]! as int,
          pendientes: resultados[2]! as int,
          ultimoTamizaje: resultados[3] as DateTime?,
          zonas: (resultados[4]! as List<ResumenZona>),
        ),
      );
    } catch (error) {
      debugPrint('[NutriLaGuajira] No se pudo cargar el inicio: $error');
      return const CargaDashboard(ResumenDashboard.vacio, error: true);
    }
  }

  void _recargar() {
    if (!mounted) return;
    setState(() {
      _datos = _cargarDashboard();
    });
    if (AppServices.listo) unawaited(AppServices.sync.refrescar());
  }

  Future<void> _sincronizar() async {
    if (!AppServices.listo) return;
    await AppServices.sync.solicitarSincronizacion();
    _recargar();
  }

  Future<void> _salir() async {
    try {
      if (AppServices.listo) {
        await AppServices.sync.detener();
        await AppServices.auth.cerrarSesion();
      }
    } catch (_) {
      // Aunque falle la red o Firebase, la sesión local se cierra.
    }
    Sesion.cerrar();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    );
  }

  /// Abre [destino] y recarga los agregados al volver.
  Future<void> _abrir(Widget destino) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => destino));
    _recargar();
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('NutriLaGuajira'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: _salir,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => _recargar(),
          child: FutureBuilder<CargaDashboard>(
            future: _datos,
            builder: (context, snapshot) {
              final carga = snapshot.data;
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  DashboardPromotor(
                    nombrePromotor: Sesion.nombre,
                    estadoSync: _estadoSync,
                    preferencias: _preferencias,
                    resumen: carga?.resumen,
                    cargando:
                        snapshot.connectionState == ConnectionState.waiting,
                    error: carga?.error ?? false,
                    onSincronizar: AppServices.listo
                        ? () => unawaited(_sincronizar())
                        : null,
                    onRefrescar: _recargar,
                  ),
                  const SizedBox(height: 24),
                  // 6. Menú de módulos (S5.1). "Nuevo Tamizaje" no se repite:
                  // ya es el acceso rápido destacado de arriba (S5.2.3).
                  BotonMenu(
                    icono: Icons.history,
                    titulo: 'Historial',
                    descripcion: 'Evaluaciones guardadas en este dispositivo',
                    onTap: () => _abrir(const HistorialScreen()),
                  ),
                  const SizedBox(height: 14),
                  BotonMenu(
                    icono: Icons.description,
                    titulo: 'Reportes',
                    descripcion:
                        'Exportar CSV y PDF por fecha, ranchería y estado',
                    onTap: () => _abrir(const ReportesScreen()),
                  ),
                  const SizedBox(height: 14),
                  BotonMenu(
                    icono: Icons.sms,
                    titulo: 'Alertas SMS',
                    descripcion:
                        'Cola de alertas de desnutrición aguda para enviar',
                    onTap: () => _abrir(const AlertasScreen()),
                  ),
                  const SizedBox(height: 14),
                  BotonMenu(
                    icono: Icons.warning_amber,
                    titulo: 'Zonas en riesgo',
                    descripcion:
                        'Consolidado por ranchería, ordenado por criticidad',
                    onTap: () => _abrir(const ZonasRiesgoScreen()),
                  ),
                  const SizedBox(height: 14),
                  BotonMenu(
                    icono: Icons.map_outlined,
                    titulo: 'Mapa de riesgo',
                    descripcion:
                        'Rancherías geolocalizadas con semáforo de criticidad',
                    onTap: () => _abrir(const MapaRiesgoScreen()),
                  ),
                  const SizedBox(height: 14),
                  BotonMenu(
                    icono: Icons.contrast,
                    titulo: 'Configuración',
                    descripcion: 'Modo alto contraste para leer bajo el sol y preferencias',
                    onTap: () => _abrir(const ConfiguracionScreen()),
                  ),
                  const SizedBox(height: 14),
                  BotonMenu(
                    icono: Icons.info_outline,
                    titulo: 'Acerca de',
                    descripcion: 'Alcance, limitaciones y aviso académico',
                    onTap: () => _abrir(const AcercaDeScreen()),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(
                            Icons.offline_bolt_outlined,
                            color: esquema.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'SQLite es la fuente de verdad y funciona sin '
                              'internet. Al recuperar señal, los registros se '
                              'copian a Firebase solo si iniciaste sesión con '
                              'tu correo.',
                              style: TextStyle(
                                fontSize: 13,
                                color: esquema.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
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
}
