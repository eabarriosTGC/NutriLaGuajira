import 'package:flutter/material.dart';

import '../app_services.dart';
import '../services/avisos_visitas.dart';
import '../services/recuperacion_historial_service.dart';

/// Mensaje del resultado de la recuperación que ve el promotor al volver (S6).
///
/// Distingue tres hechos que antes se veían iguales (S7): lectura confirmada
/// con registros recuperados, lectura confirmada sin nada nuevo e intento que
/// no se confirmó. Los números salen de [ResultadoRecuperacionHistorial]:
/// nunca se anuncia un conteo que el resultado no respalde, así que cuando no
/// hubo visitas nuevas se informa el número de fichas que sí cambió.
String mensajeRecuperacion(ResultadoRecuperacionHistorial resultado) {
  final visitas =
      resultado.evaluacionesInsertadas + resultado.evaluacionesActualizadas;
  final fichas = resultado.ninosInsertados + resultado.ninosActualizados;
  // Una recuperación interrumpida conserva lo que sí guardó, y lo advierte.
  final prefijo = resultado.parcial ? 'Recuperación parcial: ' : '';
  if (resultado.hayAdvertencias && resultado.exito) {
    return 'Hay registros que requieren revisión. Consulta el detalle de la recuperación.';
  }
  if (resultado.movimientosInsertados > 0) {
    final cantidad = resultado.movimientosInsertados;
    return '${prefijo}Agenda · $cantidad ${cantidad == 1 ? "movimiento nuevo" : "movimientos nuevos"}';
  }
  if (visitas > 0) {
    return visitas == 1
        ? '${prefijo}1 visita recuperada en este teléfono'
        : '$prefijo$visitas visitas recuperadas en este teléfono';
  }
  if (fichas > 0) {
    return fichas == 1
        ? '${prefijo}1 ficha recuperada en este teléfono'
        : '$prefijo$fichas fichas recuperadas en este teléfono';
  }
  if (!resultado.exito || !resultado.desdeServidor) {
    return 'No se confirmó la lectura del servidor: revisa la conexión y '
        'reintenta.';
  }
  // Vacío confirmado por el servidor: no es un fallo de red (S7).
  return 'El servidor respondió y no hay registros nuevos para esta cuenta';
}

/// Publica la lectura en el panel; en producción es
/// `SyncManager.registrarLecturaRemota`.
typedef RegistroLecturaRemota = void Function({
  required String autorUid,
  required bool confirmada,
  String? mensaje,
});

/// Recupera explícitamente el historial propio desde Firestore hacia SQLite.
///
/// Solo opera con una cuenta Firebase. La cuenta demo sigue siendo local.
/// Si la sesión cambia durante la lectura, el resultado no se muestra en la
/// cuenta nueva.
class RecuperarHistorialScreen extends StatefulWidget {
  const RecuperarHistorialScreen({
    super.key,
    this.servicio,
    this.registrarLectura,
  });

  /// Inyectable para pruebas; por defecto usa `AppServices.recuperacion`.
  final RecuperacionHistorialService? servicio;

  /// Inyectable para pruebas; por defecto publica en `AppServices.sync`.
  final RegistroLecturaRemota? registrarLectura;

  @override
  State<RecuperarHistorialScreen> createState() =>
      _RecuperarHistorialScreenState();
}

class _RecuperarHistorialScreenState extends State<RecuperarHistorialScreen> {
  bool _recuperando = false;
  ResultadoRecuperacionHistorial? _resultado;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Sesion.esFirebase) _recuperar();
    });
  }

  RecuperacionHistorialService? get _servicio =>
      widget.servicio ?? (AppServices.listo ? AppServices.recuperacion : null);

  Future<void> _recuperar() async {
    final servicio = _servicio;
    final uid = Sesion.uid;
    if (servicio == null || uid == null || !Sesion.esFirebase) {
      setState(() {
        _error =
            'Inicia sesión con una cuenta Firebase para recuperar el historial. '
            'La cuenta demo permanece solo en este teléfono.';
      });
      return;
    }
    setState(() {
      _recuperando = true;
      _error = null;
      _resultado = null;
    });
    try {
      final resultado = await servicio.recuperar(autorUid: uid);
      if (resultado.movimientosInsertados > 0 &&
          AppServices.listo &&
          Sesion.uid == uid) {
        await AvisosVisitas.actualizar(AppServices.repo);
      }
      if (!mounted) return;
      if (Sesion.uid != uid) {
        // No mostrar ni los conteos ni el mensaje de la cuenta anterior.
        setState(() {
          _recuperando = false;
          _resultado = null;
          _error = 'La sesión cambió durante la recuperación.';
        });
        return;
      }
      if (resultado.omitido || !resultado.exito) {
        setState(() {
          _recuperando = false;
          _resultado = resultado;
          _error = resultado.detalle;
        });
        _publicar(resultado, uid);
        return;
      }
      setState(() {
        _recuperando = false;
        _resultado = resultado;
      });
      if (AppServices.listo) {
        await AppServices.sync.refrescar();
      }
      _publicar(resultado, uid);
    } catch (error) {
      if (!mounted || Sesion.uid != uid) return;
      setState(() {
        _recuperando = false;
        _error = 'No se pudo recuperar el historial: $error';
      });
    }
  }

  /// Publica el resultado en el panel de la cuenta activa.
  ///
  /// Esta pantalla es el único punto de paso de Inicio, Configuración y Mi
  /// jornada, así que aquí se informa lo mismo desde las tres puertas (S6). La
  /// lectura y su mensaje viajan juntos a `SyncManager`, que descarta el
  /// resultado de una cuenta que ya no es la activa (S8). Un resultado omitido
  /// no leyó nada: no se publica.
  void _publicar(ResultadoRecuperacionHistorial resultado, String uid) {
    if (resultado.omitido) return;
    final RegistroLecturaRemota? registrar =
        widget.registrarLectura ??
        (AppServices.listo ? AppServices.sync.registrarLecturaRemota : null);
    if (registrar == null) return;
    registrar(
      autorUid: resultado.autorUid ?? uid,
      confirmada: resultado.exito && resultado.desdeServidor,
      mensaje: mensajeRecuperacion(resultado),
    );
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final resultado = _resultado;
    // Un resultado omitido no leyó nada: no se resume ni se publica.
    final resumen = resultado == null || resultado.omitido
        ? null
        : mensajeRecuperacion(resultado);
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar mi historial')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.cloud_download, color: esquema.primary),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Historial en la nube',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Recupera fichas, evaluaciones y agenda sincronizadas de '
                      'esta cuenta. No envía alertas, no sube registros y no '
                      'cambia la última subida confirmada.',
                      style: TextStyle(color: esquema.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (!Sesion.esFirebase)
              Card(
                color: esquema.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'La cuenta demo es local. Inicia sesión con tu correo '
                    'Firebase para recuperar el historial.',
                    style: TextStyle(color: esquema.onSecondaryContainer),
                  ),
                ),
              )
            else if (_recuperando)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text('Recuperando historial…'),
                    ],
                  ),
                ),
              )
            else if (_error != null)
              Card(
                key: const Key('recuperacion-error'),
                color: esquema.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: esquema.onErrorContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No se completó la recuperación',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: esquema.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (resumen != null) ...[
                        Text(
                          resumen,
                          key: const Key('recuperacion-resumen'),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: esquema.onErrorContainer,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        _error!,
                        style: TextStyle(color: esquema.onErrorContainer),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('recuperacion-reintentar'),
                        onPressed: _recuperar,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              )
            else if (resultado != null)
              Card(
                key: const Key('recuperacion-resultado'),
                color: esquema.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            color: esquema.onPrimaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Recuperación completada',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: esquema.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (resumen != null) ...[
                        Text(
                          resumen,
                          key: const Key('recuperacion-resumen'),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: esquema.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      _Linea(
                        etiqueta: 'Fichas nuevas',
                        valor: '${resultado.ninosInsertados}',
                      ),
                      _Linea(
                        etiqueta: 'Fichas actualizadas',
                        valor: '${resultado.ninosActualizados}',
                      ),
                      _Linea(
                        etiqueta: 'Evaluaciones nuevas',
                        valor: '${resultado.evaluacionesInsertadas}',
                      ),
                      _Linea(
                        etiqueta: 'Evaluaciones actualizadas',
                        valor: '${resultado.evaluacionesActualizadas}',
                      ),
                      _Linea(
                        etiqueta: 'Movimientos de agenda nuevos',
                        valor: '${resultado.movimientosInsertados}',
                      ),
                      _Linea(
                        etiqueta: 'Lectura',
                        valor: resultado.desdeServidor
                            ? 'Confirmada por el servidor'
                            : 'No confirmada por el servidor',
                      ),
                      if (resultado.conflictos.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${resultado.conflictos.length} conflictos. Se conservaron los datos locales.',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        for (final conflicto in resultado.conflictos.take(5))
                          Text('• $conflicto'),
                      ],
                      if (resultado.requierenRevision.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${resultado.requierenRevision.length} documento(s) '
                          'requieren revisión:',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        for (final revision in resultado.requierenRevision.take(
                          5,
                        ))
                          Text('• $revision'),
                      ],
                    ],
                  ),
                ),
              ),
            if (Sesion.esFirebase && !_recuperando) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('recuperacion-ahora'),
                onPressed: _recuperar,
                icon: const Icon(Icons.cloud_download),
                label: Text(
                  resultado == null ? 'Recuperar ahora' : 'Recuperar de nuevo',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Linea extends StatelessWidget {
  const _Linea({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(etiqueta)),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
