import 'dart:async';

import 'package:flutter/material.dart';

import '../services/decision_campo.dart';
import '../widgets/aviso_campo.dart';

import '../data/models/control_nutricional.dart';
import '../widgets/formulario_control.dart';

import 'package:flutter/services.dart';

import '../app_services.dart';
import '../data/models/evaluacion.dart';
import '../data/models/nino.dart';
import '../services/edad.dart';
import '../services/fechas.dart';
import '../services/localizacion_service.dart';
import '../services/validadores.dart';
import 'resultado_screen.dart';
import '../data/repositorio.dart';
import '../services/uuid_local.dart';
import 'gestion_screen.dart';
import '../services/calidad_medida.dart';

/// Formulario de evaluación antropométrica.
///
/// No pide la fecha: usa la fecha y hora del dispositivo en el momento de
/// guardar (requisito del Avance 1: registro offline con hora local).
class EvaluacionFormScreen extends StatefulWidget {
  const EvaluacionFormScreen({
    super.key,
    required this.nino,
    this.ahora,
    this.repoGestion,
    this.volverAFicha = false,
  });

  final Nino nino;
  final Repositorio? repoGestion;
  final bool volverAFicha;

  /// Inyectable para pruebas; por defecto usa DateTime.now().
  final DateTime? ahora;

  @override
  State<EvaluacionFormScreen> createState() => _EvaluacionFormScreenState();
}

class _EvaluacionFormScreenState extends State<EvaluacionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _peso = TextEditingController();
  final _talla = TextEditingController();
  final _muac = TextEditingController();

  ControlNutricional? _control;
  Map<String, String> _respuestas = const {};
  String? _postura;
  String get _esperada => _edadMeses < 24 ? 'Acostado' : 'De pie';
  final _segunda = TextEditingController(),
      _tercera = TextEditingController(),
      _sensibilidad = TextEditingController();
  CalidadMedida get _calidad => CalidadMedida(
    Validadores.parseNumero(_peso.text) ?? 0,
    Validadores.parseNumero(_segunda.text),
    Validadores.parseNumero(_tercera.text),
    Validadores.parseNumero(_sensibilidad.text),
  );
  Widget _repeticion(TextEditingController c, String label) => TextFormField(
    controller: c,
    decoration: InputDecoration(labelText: label),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
    onChanged: (_) => setState(() {}),
    validator: (v) {
      if (v == null || v.isEmpty) return null;
      if (c == _sensibilidad) {
        final g = int.tryParse(v);
        return g == null || g <= 0 ? 'Indica gramos enteros positivos' : null;
      }
      return Validadores.peso(v);
    },
  );

  final _borrador = generarUuidLocal('captura');
  final _pendientes = <String, DateTime>{};
  final _registrados = <String>{};
  Future<void> _escritura = Future.value();
  bool _fallo = false;
  bool _edema = false;

  Repositorio? get _repoGestion =>
      widget.repoGestion ?? (AppServices.listo ? AppServices.repo : null);

  void _detectar([DecisionCampo? finalizada, bool amarillo = false]) {
    final repo = _repoGestion;
    if (repo == null) return;
    final d =
        finalizada ?? DecisionCampo(edema: _edema, respuestas: _respuestas);
    final uid = widget.nino.autorUid;
    final id = widget.nino.id;
    for (final motivo in [
      ...d.motivos,
      ...d.apoyos,
      if (amarillo) 'Tamizaje amarillo',
    ]) {
      if (_registrados.contains(motivo) || _pendientes.containsKey(motivo)) {
        continue;
      }
      _pendientes[motivo] = DateTime.now();
    }
    if (_pendientes.isEmpty) return;
    final alertas = Map.of(_pendientes);
    _escritura = _escritura.then((_) async {
      for (final a in alertas.entries) {
        if (_registrados.contains(a.key)) continue;
        try {
          if (uid == null || id == null) {
            throw StateError('Falta identidad de captura');
          }
          const minutos = int.fromEnvironment('SLA_APOYO_MINUTOS');
          final clave = DecisionCampo.regla(a.key);
          final nivel = DecisionCampo.nivel(clave);
          await repo.detectar(
            uid: uid,
            nino: id,
            borrador: _borrador,
            motivo: a.key,
            ahora: a.value,
            regla: '$clave.v1',
            nivel: nivel,
            plazo: clave == 'tamizajeAmarillo'
                ? null
                : nivel == 'apoyo'
                ? (minutos > 0 ? const Duration(minutes: minutos) : null)
                : Duration.zero,
          );
          _registrados.add(a.key);
          _pendientes.remove(a.key);
        } catch (_) {
          _fallo = true;
        }
      }
      if (_pendientes.isEmpty) _fallo = false;
      if (mounted) setState(() {});
    });
  }

  Future<void> _abrirGestion() async {
    await _escritura;
    if (!mounted || _fallo) return;
    final repo = _repoGestion;
    if (repo == null) return;
    final uid = widget.nino.autorUid;
    if (uid == null || uid != repo.autorActual) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => GestionScreen(repo, uid)),
    );
  }

  bool _guardando = false;
  bool _obteniendoGps = false;
  Coordenada? _coordenada;

  DateTime get _ahora => widget.ahora ?? DateTime.now();

  @override
  void dispose() {
    _segunda.dispose();
    _tercera.dispose();
    _sensibilidad.dispose();
    _peso.dispose();
    _talla.dispose();
    _muac.dispose();
    super.dispose();
  }

  int get _edadMeses => Edad.enMeses(widget.nino.fechaNacimiento, _ahora);

  bool get _edadValida =>
      Validadores.edadMeses(
        _edadMeses,
        nacimiento: widget.nino.fechaNacimiento,
      ) ==
      null;

  /// Intenta leer la coordenada actual. De mejor esfuerzo: si no hay señal o
  /// el permiso está denegado, devuelve null sin lanzar excepciones.
  Future<Coordenada?> _leerUbicacion() =>
      AppServices.localizacion.obtenerCoordenada();

  Future<void> _obtenerUbicacion() async {
    setState(() => _obteniendoGps = true);
    try {
      final coordenada = await _leerUbicacion();
      if (!mounted) return;
      setState(() => _coordenada = coordenada);
      if (coordenada == null) {
        _avisar(
          'No se pudo obtener la ubicación. El tamizaje se guardará sin '
          'coordenadas.',
        );
      }
    } finally {
      if (mounted) setState(() => _obteniendoGps = false);
    }
  }

  Future<void> _guardar() async {
    final invalidos = _formKey.currentState!.validateGranularly();
    if (invalidos.isNotEmpty) {
      FocusScope.of(context).unfocus();
      final medida = Validadores.parseNumero(_talla.text);
      final uid = widget.nino.autorUid;
      final repo = _repoGestion;
      if (medida != null &&
          _edadValida &&
          !CategoriaPt.enTabla(_edadMeses, medida) &&
          repo != null &&
          uid != null) {
        await _escritura;
        try {
          await repo.marcarFueraTabla(uid, _borrador);
        } catch (_) {
          if (mounted) {
            _avisar(
              'No se pudo marcar la medición fuera de referencia. Reintenta.',
            );
          }
        }
        if (!mounted) return;
      }
      final campo = invalidos.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && campo.mounted) {
          Scrollable.ensureVisible(campo.context, alignment: 0.15);
        }
      });
      return;
    }

    if (!_edadValida) {
      _avisar(
        'Edad fuera de rango para el tamizaje: '
        '${Edad.etiqueta(_edadMeses)} (se exige 0 a 59 meses)',
      );
      return;
    }

    final peso = Validadores.parseNumero(_peso.text)!;
    final talla = Validadores.parseNumero(_talla.text)!;
    final muac = Validadores.parseNumero(_muac.text)!;

    setState(() => _guardando = true);
    try {
      // La ubicación se captura de forma explícita con el botón "Obtener
      // ubicación". Aquí solo se adjunta la ya capturada (o nada, si no hay).
      final coordenada = _coordenada;

      final resultado = AppServices.nutricion.evaluar(
        sexo: widget.nino.sexo,
        edadMeses: _edadMeses,
        pesoKg: peso,
        tallaCm: talla,
        muacCm: muac,
        edema: _edema,
      );

      final evaluacion = Evaluacion(
        ninoId: widget.nino.id!,
        fecha: _ahora,
        edadMeses: _edadMeses,
        pesoKg: peso,
        tallaCm: talla,
        muacCm: muac,
        edema: _edema,
        zPesoTalla: resultado.zPesoTalla,
        zTallaEdad: resultado.zTallaEdad,
        zPesoEdad: resultado.zPesoEdad,
        clasificacion: resultado.clasificacion.etiqueta,
        color: resultado.clasificacion.clave,
        control: _calidad.adjuntar(_control, _postura!),
        observacion: resultado.observacion,
        // Datos de contexto para la pantalla de resultado (normalmente vienen
        // del JOIN con `ninos`; aqui el registro es nuevo, no pasó por SQL).
        ninoNombre: widget.nino.nombreCompleto,
        comunidad: widget.nino.comunidad,
        lat: coordenada?.lat,
        lng: coordenada?.lng,
        autorUid: widget.nino.autorUid,
      );

      _detectar(
        DecisionCampo.de(evaluacion),
        evaluacion.color.toLowerCase() == 'amarillo',
      );
      await _escritura;
      if (_fallo) throw StateError('No se guardaron las alertas. Reintenta.');
      final id = await AppServices.repo.insertarEvaluacion(
        evaluacion,
        borrador: _borrador,
      );

      // Best-effort (RF-10): si la evaluación es ROJA, encolar una alerta.
      // Es una inserción local, no un envío; si falla, el dato clínico ya
      // quedó guardado y no se interrumpe el flujo.
      try {
        await AppServices.alertas.encolarDesdeEvaluacion(
          idInfante: widget.nino.id!,
          idEvaluacion: id,
          clasificacionNutricional: evaluacion.clasificacion,
          nombresCompletos: widget.nino.nombreCompleto,
          rancheria: widget.nino.comunidad,
          fechaEvaluacion: evaluacion.fecha,
          latitud: evaluacion.lat,
          longitud: evaluacion.lng,
          autorUid: evaluacion.autorUid,
        );
      } catch (_) {
        // La alerta es best-effort; el tamizaje ya está persistido.
      }

      // Best-effort: el registro ya quedó `sincronizado = 0` en SQLite.
      // Se intenta subir a Firestore sin bloquear ni interrumpir el flujo.
      if (AppServices.listo) {
        unawaited(AppServices.sync.solicitarSincronizacion());
      }

      if (!mounted) return;

      if (widget.volverAFicha) {
        Navigator.of(context).pop(true);
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ResultadoScreen(
            evaluacion: evaluacion.copyWithId(id),
            resultado: resultado,
          ),
        ),
      );
    } catch (error) {
      _avisar('No se pudo guardar la evaluación: $error');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _avisar(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final nino = widget.nino;

    return PopScope(
      canPop: _pendientes.isEmpty && !_guardando,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Evaluación antropométrica'),
          actions: [
            if (_registrados.isNotEmpty)
              IconButton(
                tooltip: 'Gestionar alertas',
                onPressed: _abrirGestion,
                icon: const Icon(Icons.notifications_active_outlined),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .26,
            ),
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_fallo)
                    TextButton(
                      onPressed: () => _detectar(),
                      child: const Text('Error al guardar alerta · Reintentar'),
                    ),
                  AvisoCampo(
                    DecisionCampo(edema: _edema, respuestas: _respuestas),
                  ),
                  if (_pendientes.isNotEmpty && !_fallo)
                    const Text('Guardando alerta en el teléfono…'),
                  if (_registrados.isNotEmpty)
                    TextButton(
                      onPressed: _abrirGestion,
                      child: const Text(
                        'Ver gestión · Quitar una marca no borra la alerta',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        body: AbsorbPointer(
          absorbing: _guardando,
          child: SafeArea(
            child: Form(
              key: _formKey,
              // Mantener las mediciones montadas incluso al final de un control largo.
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nino.nombreCompleto,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${Edad.etiqueta(_edadMeses)} · ${nino.sexoEtiqueta} · '
                              '${nino.comunidad}',
                              style: TextStyle(color: esquema.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!_edadValida) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: esquema.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.block, color: esquema.onErrorContainer),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Este infante tiene ${Edad.etiqueta(_edadMeses)}: '
                                'el tamizaje de este avance aplica solo de 0 a 59 '
                                'meses.',
                                style: TextStyle(
                                  color: esquema.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      'Medidas',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('campo-peso'),
                      controller: _peso,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Peso (kg) *',
                        helperText: 'Entre 0.5 y 30 kg · use coma o punto',
                        suffixText: 'kg',
                      ),
                      validator: Validadores.peso,
                    ),
                    const SizedBox(height: 14),
                    ExpansionTile(
                      title: Text('Peso · ${_calidad.estado}'),
                      maintainState: true,
                      children: [
                        const Text(
                          'Repetición opcional. Se calcula con el primer peso. Si hay discrepancia, revisa la medición antes de continuar.',
                        ),
                        _repeticion(
                          _sensibilidad,
                          'Sensibilidad de la báscula (g)',
                        ),
                        _repeticion(_segunda, 'Segundo peso (kg)'),
                        if (_calidad.diferencia != null)
                          Text('Diferencia · ${_calidad.diferencia} g'),
                        if (_calidad.repetir)
                          const Text(
                            'La diferencia supera la sensibilidad. Registra un tercer peso.',
                          ),
                        _repeticion(_tercera, 'Tercer peso (kg)'),
                      ],
                    ),
                    DropdownButtonFormField<String>(
                      key: const Key('postura-observada'),
                      decoration: const InputDecoration(
                        labelText: 'Postura observada *',
                        errorMaxLines: 3,
                      ),
                      items: [
                        for (final v in ['Acostado', 'De pie'])
                          DropdownMenuItem(value: v, child: Text(v)),
                      ],
                      onChanged: (v) => _postura = v,
                      validator: (v) => v == null
                          ? 'Confirma la postura observada'
                          : v != _esperada
                          ? 'Verifica la edad y repite la medida en la postura indicada para esta tabla.'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('campo-talla'),
                      controller: _talla,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]')),
                      ],
                      decoration: InputDecoration(
                        labelText: 'Talla (cm) *',
                        helperText: _edadMeses < 24
                            ? 'Longitud acostado · 45 a 110 cm'
                            : 'Talla de pie · 65 a 120 cm',
                        suffixText: 'cm',
                      ),
                      validator: (v) {
                        final error = Validadores.talla(v);
                        if (error != null) return error;
                        if (!CategoriaPt.enTabla(
                          _edadMeses,
                          Validadores.parseNumero(v!)!,
                        )) {
                          return 'Fuera de tabla OMS. Verifica edad y medida.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('campo-muac'),
                      controller: _muac,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Perímetro braquial MUAC (cm) *',
                        helperText: 'Entre 5 y 25 cm · no aplica si es menor de 6 meses',
                        suffixText: 'cm',
                      ),
                      validator: Validadores.muac,
                    ),
                    const SizedBox(height: 18),
                    Card(
                      child: SwitchListTile(
                        value: _edema,
                        onChanged: (valor) {
                          setState(() => _edema = valor);
                          _detectar();
                        },
                        title: const Text('Edema bilateral'),
                        subtitle: const Text(
                          'Hinchazón en ambos pies. Si está presente, el resultado '
                          'siempre es ROJO.',
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Icon(Icons.schedule, color: esquema.primary),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Se registrará con la fecha y hora actual: '
                                '${Fechas.conHora(_ahora)}',
                                style: TextStyle(
                                  color: esquema.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.my_location, color: esquema.primary),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'Ubicación de la ranchería',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _coordenada == null
                                  ? 'Sin coordenadas. Pulse el botón para capturar '
                                        'con GPS.'
                                  : 'Latitud ${_coordenada!.lat.toStringAsFixed(5)} · '
                                        'Longitud ${_coordenada!.lng.toStringAsFixed(5)}',
                              style: TextStyle(color: esquema.onSurfaceVariant),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              key: const Key('boton-gps'),
                              onPressed: (_obteniendoGps || _guardando)
                                  ? null
                                  : _obtenerUbicacion,
                              icon: _obteniendoGps
                                  ? const SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.gps_fixed),
                              label: Text(
                                _obteniendoGps
                                    ? 'Obteniendo ubicación...'
                                    : _coordenada == null
                                    ? 'Obtener ubicación'
                                    : 'Actualizar ubicación',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FormularioControl(
                      edad: _edadMeses,
                      inicial: _control,
                      onChanged: (v) => _control = v,
                      onRespuestas: (v) {
                        setState(() => _respuestas = v);
                        _detectar();
                      },
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      key: const Key('boton-calcular'),
                      onPressed: (_guardando || !_edadValida) ? null : _guardar,
                      icon: _guardando
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.calculate_outlined),
                      label: Text(
                        _guardando
                            ? 'Calculando...'
                            : 'Calcular semáforo y guardar',
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: _guardando
                          ? null
                          : () => Navigator.of(context).maybePop(),
                      child: const Text('Cancelar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
