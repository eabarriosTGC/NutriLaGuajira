import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'gestion_screen.dart';

import '../app_services.dart';
import '../data/models/resumen_zona.dart';
import '../data/repositorio.dart';
import '../services/sync_manager.dart';
import '../widgets/componentes.dart';
import '../widgets/dashboard_promotor.dart';
import 'acerca_de_screen.dart';
import 'alertas_screen.dart';
import 'configuracion_screen.dart';
import 'historial_screen.dart';
import 'login_screen.dart';
import 'jornada_screen.dart';
import 'agenda_screen.dart';
import 'asignaciones_screen.dart';
import '../services/avisos_visitas.dart';
import 'mapa_riesgo_screen.dart';
import 'recuperar_historial_screen.dart';
import 'remisiones_screen.dart';
import 'reportes_screen.dart';
import 'zonas_riesgo_screen.dart';

/// Etiqueta literal de la entrada de recuperación en el inicio (S1).
const String etiquetaRecuperarHistorial =
    'Recuperar mis fichas de otro teléfono';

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
  const HomeScreen({super.key, this.repo, this.estadoSync});

  /// Inyectable para pruebas; por defecto usa `AppServices.repo`.
  final Repositorio? repo;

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
      unawaited(AvisosVisitas.actualizar(AppServices.repo));
      unawaited(AppServices.sync.iniciar(autorUid: Sesion.uid));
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

  /// La tarjeta de sincronización se actualiza sola; los agregados se recargan
  /// cuando cambia el número de pendientes (por ejemplo al terminar una
  /// sincronización en segundo plano), sin polling manual.
  void _alCambiarSync() {
    final pendientes = _estadoSync.value.pendientes;
    if (pendientes == _pendientesVisto) return;
    _pendientesVisto = pendientes;
    _recargar();
  }

  /// Carga los cinco agregados en paralelo (SC.3), más el conteo de fichas
  /// locales que decide si el inicio ofrece recuperar el historial (S1).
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
        repo.contarPendientes(autorUid: Sesion.uid),
        repo.ultimaEvaluacionFecha(),
        repo.resumenPorRancheria(),
        repo.contarNinos(),
      ]);
      return CargaDashboard(
        ResumenDashboard(
          tamizajesSemana: resultados[0]! as int,
          casosRojos: resultados[1]! as int,
          pendientes: resultados[2]! as int,
          ultimoTamizaje: resultados[3] as DateTime?,
          zonas: (resultados[4]! as List<ResumenZona>),
          fichasLocales: resultados[5]! as int,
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
    await AvisosVisitas.actualizar(null);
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
                  if (AppServices.listo && _repo?.autorActual != null)
                    ColaGestion(
                      _repo!,
                      _repo!.autorActual!,
                      key: ValueKey(_repo!.autorActual),
                    ),
                  DashboardPromotor(
                    nombrePromotor: Sesion.nombre,
                    estadoSync: _estadoSync,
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
                  // Recuperación en un teléfono nuevo (S1): solo con cuenta
                  // Firebase y cero fichas locales. Es el primer acceso porque
                  // es lo que necesita quien acaba de entrar en otro teléfono.
                  // Abre la pantalla de recuperación directamente: ella es el
                  // único punto de paso que publica el resultado (S6).
                  if (Sesion.esFirebase &&
                      carga != null &&
                      !carga.error &&
                      carga.resumen.fichasLocales == 0) ...[
                    BotonMenu(
                      key: const Key('recuperar-fichas-otro-telefono'),
                      icono: Icons.cloud_download,
                      titulo: etiquetaRecuperarHistorial,
                      descripcion:
                          'Trae desde la nube las fichas y visitas que ya '
                          'sincronizaste con esta cuenta',
                      onTap: () =>
                          unawaited(_abrir(const RecuperarHistorialScreen())),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_repo != null) ...[
                    BotonMenu(
                      icono: Icons.event_available_outlined,
                      titulo: 'Agenda de visitas',
                      descripcion:
                          'Seguimientos pendientes, vencidos e intervenciones',
                      onTap: () => _abrir(AgendaScreen(repo: _repo!)),
                    ),
                    const SizedBox(height: 14),
                  ],
                  // 6. Menú de módulos (S5.1). "Nuevo Tamizaje" no se repite:
                  // ya es el acceso rápido destacado de arriba (S5.2.3).
                  BotonMenu(
                    icono: Icons.today_outlined,
                    titulo: 'Mi jornada',
                    descripcion:
                        'Preparar la salida y revisar las visitas de hoy',
                    onTap: () => _abrir(const JornadaScreen()),
                  ),
                  const SizedBox(height: 14),
                  BotonMenu(
                    icono: Icons.history,
                    titulo: 'Historial',
                    descripcion:
                        'Consultar las visitas guardadas en este teléfono',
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
                    icono: Icons.inbox_outlined,
                    titulo: 'Bandeja de remisiones',
                    descripcion:
                        'Remisiones recibidas y emitidas entre cuentas',
                    onTap: () => _abrir(const RemisionesScreen()),
                  ),
                  const SizedBox(height: 14),
                  if (Sesion.esFirebase) ...[
                    BotonMenu(
                      icono: Icons.groups_outlined,
                      titulo: 'Asignaciones de brigada',
                      descripcion: 'Consultar y confirmar casos con conexión',
                      onTap: () => _abrir(const AsignacionesScreen()),
                    ),
                    const SizedBox(height: 14),
                  ],
                  BotonMenu(
                    icono: Icons.warning_amber,
                    titulo: 'Zonas en riesgo',
                    descripcion: 'Consultar las rancherías por nivel de riesgo',
                    onTap: () => _abrir(const ZonasRiesgoScreen()),
                  ),
                  const SizedBox(height: 14),
                  BotonMenu(
                    icono: Icons.map_outlined,
                    titulo: 'Mapa de riesgo',
                    descripcion:
                        'Ubicar las rancherías con visitas registradas',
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
