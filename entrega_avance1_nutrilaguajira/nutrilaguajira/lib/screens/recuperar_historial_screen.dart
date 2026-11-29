import 'package:flutter/material.dart';

import '../app_services.dart';
import '../services/recuperacion_historial_service.dart';

/// Recupera explícitamente el historial propio desde Firestore hacia SQLite.
///
/// Solo opera con una cuenta Firebase. La cuenta demo sigue siendo local.
/// Si la sesión cambia durante la lectura, el resultado no se muestra en la
/// cuenta nueva.
class RecuperarHistorialScreen extends StatefulWidget {
  const RecuperarHistorialScreen({super.key, this.servicio});

  /// Inyectable para pruebas; por defecto usa `AppServices.recuperacion`.
  final RecuperacionHistorialService? servicio;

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
        return;
      }
      setState(() {
        _recuperando = false;
        _resultado = resultado;
      });
      if (AppServices.listo) {
        await AppServices.sync.refrescar();
      }
    } catch (error) {
      if (!mounted || Sesion.uid != uid) return;
      setState(() {
        _recuperando = false;
        _error = 'No se pudo recuperar el historial: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final resultado = _resultado;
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
                      'Recupera las fichas y evaluaciones ya sincronizadas de '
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
                        etiqueta: 'Lectura',
                        valor: resultado.desdeServidor
                            ? 'Confirmada por el servidor'
                            : 'No confirmada (caché o parcial)',
                      ),
                      if (resultado.conflictos.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${resultado.conflictos.length} cambio(s) local(es) '
                          'pendiente(s) se conservaron:',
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
