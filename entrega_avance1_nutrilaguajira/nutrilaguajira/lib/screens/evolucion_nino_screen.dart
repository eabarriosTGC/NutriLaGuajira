import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/models/curva_referencia.dart';
import '../data/models/evaluacion.dart';
import '../data/models/nino.dart';
import '../data/repositorio.dart';
import '../theme/semaforo.dart';
import '../services/fechas.dart';
import '../widgets/componentes.dart';

/// Gráfico de evolución del niño con curvas de referencia (módulo 1, S1.2-S1.6).
///
/// Contrato fijo para el módulo 1: `fl_chart` dibuja peso/talla por edad
/// superpuesto a las curvas OMS de `who_curvas_referencia` (SQLite), con los
/// puntos coloreados según el semáforo de cada evaluación.
///
/// Procedencia de las curvas (S1.4): la tabla local se siembra desde
/// `DbNutriLaGuajira.curvasReferenciaOms`, derivada de los CSV oficiales
/// `assets/who_referencia_edad.csv` y `assets/who_referencia_pt.csv`
/// (WHO Child Growth Standards 2006, percentiles P3/P50/P97 por LMS). Se
/// regeneran con `tool/generar_referencias_who.py`; la pantalla solo lee
/// SQLite (SC.2), nunca Firestore.
class EvolucionNinoScreen extends StatelessWidget {
  const EvolucionNinoScreen({super.key, required this.nino, this.repo});

  final Nino nino;

  /// Inyectable para pruebas; por defecto usa el repositorio de la app.
  final Repositorio? repo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Evolución del niño')),
      body: SafeArea(
        child: _ContenidoEvolucion(nino: nino, repo: repo),
      ),
    );
  }
}

/// Indicadores que ofrece el selector (S1.2).
///
/// Solo `talla_edad` y `peso_edad` existen en `who_curvas_referencia`; para
/// Peso/Talla se dibujan únicamente los puntos del niño.
enum _Indicador {
  tallaEdad('talla_edad', 'Talla/Edad', 'Edad (meses)', 'Talla (cm)'),
  pesoEdad('peso_edad', 'Peso/Edad', 'Edad (meses)', 'Peso (kg)'),
  pesoTalla('peso_talla', 'Peso/Talla', 'Talla (cm)', 'Peso (kg)');

  const _Indicador(this.clave, this.etiqueta, this.ejeX, this.ejeY);

  /// Clave de `CurvaReferencia.indice` (`peso_talla` no tiene curvas).
  final String clave;
  final String etiqueta;
  final String ejeX;
  final String ejeY;

  bool get tieneCurvas => this != _Indicador.pesoTalla;
}

/// Aviso explícito: la tabla local no tiene curvas Peso/Talla (S1.2).
const String _avisoSinCurvasPesoTalla =
    'Sin curvas de referencia para Peso/Talla: la tabla local solo contiene '
    'Talla/Edad y Peso/Edad.';

/// Procedencia real de las curvas (S1.4).
const String _procedenciaCurvas =
    'Curvas P3/P50/P97 oficiales OMS 2006 desde la tabla local '
    'who_curvas_referencia; se regeneran con '
    'tool/generar_referencias_who.py.';

/// Colores de las curvas de referencia: distinguibles entre sí y del semáforo.
const Color _colorP3 = Color(0xFF6A1B9A);
const Color _colorP50 = Color(0xFF0D47A1);
const Color _colorP97 = Color(0xFF455A64);

/// Línea que une las evaluaciones del niño (los puntos usan el semáforo).
const Color _colorNino = Color(0xFF37474F);

class _ContenidoEvolucion extends StatefulWidget {
  const _ContenidoEvolucion({required this.nino, this.repo});

  final Nino nino;
  final Repositorio? repo;

  @override
  State<_ContenidoEvolucion> createState() => _ContenidoEvolucionState();
}

class _ContenidoEvolucionState extends State<_ContenidoEvolucion> {
  late final Repositorio _repo = widget.repo ?? AppServices.repo;

  _Indicador _indicador = _Indicador.tallaEdad;

  /// El historial no depende del indicador: se consulta una sola vez.
  late final Future<List<Evaluacion>> _historialFuturo = _cargarHistorial();

  late Future<_DatosEvolucion> _futuro = _cargar();

  Future<List<Evaluacion>> _cargarHistorial() {
    final id = widget.nino.id;
    if (id == null) {
      return Future<List<Evaluacion>>.error(
        StateError('El infante todavía no tiene id local'),
      );
    }
    return _repo.historial(ninoId: id);
  }

  Future<_DatosEvolucion> _cargar() async {
    final evaluaciones = await _historialFuturo;
    final curvas = _indicador.tieneCurvas
        ? await _repo.curvasReferencia(
            indice: _indicador.clave,
            sexo: widget.nino.sexo,
          )
        : const <CurvaReferencia>[];
    return _DatosEvolucion(evaluaciones: evaluaciones, curvas: curvas);
  }

  void _cambiarIndicador(_Indicador indicador) {
    if (indicador == _indicador) return;
    setState(() {
      _indicador = indicador;
      _futuro = _cargar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return FutureBuilder<_DatosEvolucion>(
      future: _futuro,
      builder: (context, snapshot) {
        final Widget cuerpo;
        if (snapshot.connectionState == ConnectionState.waiting) {
          cuerpo = const SizedBox(
            height: 280,
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasError) {
          cuerpo = PanelVacio(
            icono: Icons.error_outline,
            titulo: 'No se pudo cargar la evolución',
            mensaje: '${snapshot.error}',
          );
        } else {
          cuerpo = _cuerpo(snapshot.data!);
        }

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              widget.nino.nombreCompleto,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.nino.edadMeses} meses · ${widget.nino.sexoEtiqueta}',
              style: TextStyle(color: esquema.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            _SelectorIndicador(
              seleccionado: _indicador,
              onCambiar: _cambiarIndicador,
            ),
            const SizedBox(height: 16),
            cuerpo,
          ],
        );
      },
    );
  }

  Widget _cuerpo(_DatosEvolucion datos) {
    if (datos.evaluaciones.isEmpty) {
      return PanelVacio(
        icono: Icons.show_chart,
        titulo: 'Sin tamizajes para graficar',
        mensaje:
            'Registre un tamizaje y aquí aparecerá la evolución del niño frente '
            'a las curvas de referencia.',
      );
    }

    final grafico = _DatosGrafico.desde(
      indicador: _indicador,
      evaluaciones: datos.evaluaciones,
      curvas: datos.curvas,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_indicador.tieneCurvas) ...[
          _Aviso(texto: _avisoSinCurvasPesoTalla),
          const SizedBox(height: 12),
        ],
        _TarjetaGrafico(grafico: grafico, indicador: _indicador),
        ExpansionTile(
          title: const Text('Ver mediciones por fecha'),
          children: [
            for (final visita in datos.evaluaciones)
              ListTile(
                title: Text(Fechas.conHora(visita.fecha.toLocal())),
                subtitle: Text(
                  '${visita.edadMeses} meses · ${visita.pesoKg} kg · ${visita.tallaCm} cm\n${visita.clasificacion}',
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          _indicador.tieneCurvas
              ? _procedenciaCurvas
              : 'Los puntos son los tamizajes guardados en este teléfono '
                    '(SQLite).',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Selector de indicador: Talla/Edad, Peso/Edad o Peso/Talla (S1.2).
class _SelectorIndicador extends StatelessWidget {
  const _SelectorIndicador({
    required this.seleccionado,
    required this.onCambiar,
  });

  final _Indicador seleccionado;
  final ValueChanged<_Indicador> onCambiar;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<_Indicador>(
      showSelectedIcon: false,
      segments: [
        for (final indicador in _Indicador.values)
          ButtonSegment<_Indicador>(
            value: indicador,
            label: Text(indicador.etiqueta),
          ),
      ],
      selected: <_Indicador>{seleccionado},
      onSelectionChanged: (seleccion) => onCambiar(seleccion.first),
    );
  }
}

/// Nota visible e informativa (usada para el modo sin curvas).
class _Aviso extends StatelessWidget {
  const _Aviso({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      color: esquema.surfaceContainerHighest,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, color: esquema.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                texto,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta con el `LineChart` y la leyenda de series (S1.3, S1.5, S1.6).
class _TarjetaGrafico extends StatelessWidget {
  const _TarjetaGrafico({required this.grafico, required this.indicador});

  final _DatosGrafico grafico;
  final _Indicador indicador;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final barras = <LineChartBarData>[];
    final etiquetasSerie = <String>[];

    if (grafico.curvas.isNotEmpty) {
      barras
        ..add(_serieCurva(grafico.curvas, (c) => c.p3, _colorP3, dashed: true))
        ..add(_serieCurva(grafico.curvas, (c) => c.p50, _colorP50))
        ..add(
          _serieCurva(grafico.curvas, (c) => c.p97, _colorP97, dashed: true),
        );
      etiquetasSerie.addAll(const <String>['P3', 'P50', 'P97']);
    }
    barras.add(_serieNino(grafico.puntos));
    etiquetasSerie.add('Tamizajes');

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 18, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 300,
              child: LineChart(
                _datosGrafico(
                  barras: barras,
                  etiquetas: etiquetasSerie,
                  esquema: esquema,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                if (grafico.curvas.isNotEmpty) ...[
                  const _Leyenda(color: _colorP3, etiqueta: 'P3'),
                  const _Leyenda(color: _colorP50, etiqueta: 'P50'),
                  const _Leyenda(color: _colorP97, etiqueta: 'P97'),
                ],
                const _Leyenda(
                  color: _colorNino,
                  etiqueta: 'Tamizajes',
                  puntosSemaforo: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  LineChartData _datosGrafico({
    required List<LineChartBarData> barras,
    required List<String> etiquetas,
    required ColorScheme esquema,
  }) {
    final estiloEje = TextStyle(fontSize: 12, color: esquema.onSurfaceVariant);
    return LineChartData(
      lineBarsData: barras,
      minX: grafico.minX,
      maxX: grafico.maxX,
      minY: grafico.minY,
      maxY: grafico.maxY,
      clipData: const FlClipData.all(),
      borderData: FlBorderData(show: false),
      gridData: FlGridData(
        drawVerticalLine: false,
        horizontalInterval: grafico.pasoY,
        getDrawingHorizontalLine: (valor) =>
            FlLine(color: esquema.outlineVariant, strokeWidth: 1),
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        leftTitles: AxisTitles(
          axisNameWidget: Text(indicador.ejeY, style: estiloEje),
          axisNameSize: 22,
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 46,
            interval: grafico.pasoY,
            getTitlesWidget: (valor, meta) => SideTitleWidget(
              meta: meta,
              child: Text(_etiquetaValor(valor), style: estiloEje),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          axisNameWidget: Text(indicador.ejeX, style: estiloEje),
          axisNameSize: 24,
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 30,
            interval: grafico.pasoX,
            getTitlesWidget: (valor, meta) => SideTitleWidget(
              meta: meta,
              child: Text(_etiquetaValor(valor), style: estiloEje),
            ),
          ),
        ),
      ),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          fitInsideHorizontally: true,
          fitInsideVertically: true,
          getTooltipItems: (tocados) => [
            for (final tocado in tocados)
              LineTooltipItem(
                _textoTooltip(tocado, etiquetas),
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Texto del globo al tocar un punto: quién es y su valor legible.
  String _textoTooltip(LineBarSpot tocado, List<String> etiquetas) {
    final serie = tocado.barIndex < etiquetas.length
        ? etiquetas[tocado.barIndex]
        : 'Serie';
    if (tocado.barIndex == etiquetas.length - 1) {
      final visita = grafico.puntos[tocado.spotIndex].visita;
      return '${Fechas.conHora(visita.fecha.toLocal())} · ${visita.clasificacion}\n'
          '${visita.edadMeses} meses · ${visita.pesoKg} kg · ${visita.tallaCm} cm';
    }
    switch (indicador) {
      case _Indicador.tallaEdad:
        return '$serie · ${_meses(tocado.x)} · ${_decimal(tocado.y)} cm';
      case _Indicador.pesoEdad:
        return '$serie · ${_meses(tocado.x)} · ${_decimal(tocado.y)} kg';
      case _Indicador.pesoTalla:
        return 'Talla ${_decimal(tocado.x)} cm · Peso ${_decimal(tocado.y)} kg';
    }
  }

  static String _meses(double meses) => '${meses.round()} meses';

  static String _decimal(double valor) => valor.toStringAsFixed(1);

  LineChartBarData _serieCurva(
    List<CurvaReferencia> curvas,
    double Function(CurvaReferencia) percentil,
    Color color, {
    bool dashed = false,
  }) => LineChartBarData(
    spots: [
      for (final curva in curvas)
        FlSpot(curva.edadMeses.toDouble(), percentil(curva)),
    ],
    isCurved: true,
    preventCurveOverShooting: true,
    curveSmoothness: 0.2,
    color: color,
    barWidth: dashed ? 2 : 3,
    dashArray: dashed ? const <int>[6, 4] : null,
    dotData: const FlDotData(show: false),
  );

  /// Serie del niño: línea neutra y puntos con el color de su semáforo (S1.6).
  LineChartBarData _serieNino(List<_PuntoNino> puntos) => LineChartBarData(
    spots: [for (final punto in puntos) FlSpot(punto.x, punto.y)],
    color: indicador == _Indicador.pesoTalla ? Colors.transparent : _colorNino,
    // En Peso/Talla el eje X es talla; unir por talla sugeriría un orden temporal.
    barWidth: indicador == _Indicador.pesoTalla ? 0 : 2,
    isStrokeCapRound: true,
    dotData: FlDotData(
      show: true,
      getDotPainter: (spot, porcentaje, barra, indice) {
        final punto = puntos[indice];
        return FlDotCirclePainter(
          radius: 6,
          color: Semaforo.fondoDesdeClave(punto.visita.color),
          strokeWidth: 2,
          strokeColor: Colors.white,
        );
      },
    ),
  );
}

/// Item de leyenda: marcador de color + etiqueta.
class _Leyenda extends StatelessWidget {
  const _Leyenda({
    required this.color,
    required this.etiqueta,
    this.puntosSemaforo = false,
  });

  final Color color;
  final String etiqueta;

  /// true para la serie del niño, cuyos puntos usan los colores del semáforo.
  final bool puntosSemaforo;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (puntosSemaforo)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final clave in const <String>['rojo', 'amarillo', 'verde'])
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: Icon(
                    Icons.circle,
                    size: 10,
                    color: Semaforo.fondoDesdeClave(clave),
                  ),
                ),
            ],
          )
        else
          Container(
            width: 14,
            height: 3,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        const SizedBox(width: 6),
        Text(etiqueta, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// Datos ya resueltos de la pantalla: evaluaciones del niño y curvas.
class _DatosEvolucion {
  const _DatosEvolucion({required this.evaluaciones, required this.curvas});

  final List<Evaluacion> evaluaciones;
  final List<CurvaReferencia> curvas;
}

/// Un tamizaje ubicado en los ejes del indicador activo.
class _PuntoNino {
  const _PuntoNino({required this.x, required this.y, required this.visita});

  final double x;
  final double y;

  /// Visita original para identificar el punto después de ordenar el eje X.
  final Evaluacion visita;
}

/// Puntos del niño, curvas y escalas calculadas con margen (S1.3).
class _DatosGrafico {
  const _DatosGrafico({
    required this.puntos,
    required this.curvas,
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
    required this.pasoX,
    required this.pasoY,
  });

  final List<_PuntoNino> puntos;
  final List<CurvaReferencia> curvas;
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;
  final double pasoX;
  final double pasoY;

  factory _DatosGrafico.desde({
    required _Indicador indicador,
    required List<Evaluacion> evaluaciones,
    required List<CurvaReferencia> curvas,
  }) {
    final puntos = <_PuntoNino>[
      for (final evaluacion in evaluaciones)
        _PuntoNino(
          x: indicador == _Indicador.pesoTalla
              ? evaluacion.tallaCm
              : evaluacion.edadMeses.toDouble(),
          y: indicador == _Indicador.tallaEdad
              ? evaluacion.tallaCm
              : evaluacion.pesoKg,
          visita: evaluacion,
        ),
    ]..sort((a, b) => a.x.compareTo(b.x));

    final valoresX = <double>[
      for (final curva in curvas) curva.edadMeses.toDouble(),
      for (final punto in puntos) punto.x,
    ];
    final valoresY = <double>[
      for (final curva in curvas) ...[curva.p3, curva.p50, curva.p97],
      for (final punto in puntos) punto.y,
    ];

    final margenX = _margen(
      valoresX.reduce(math.min),
      valoresX.reduce(math.max),
    );
    final margenY = _margen(
      valoresY.reduce(math.min),
      valoresY.reduce(math.max),
    );

    // Se ajustan los límites al paso para que las marcas del eje sean enteras.
    final pasoX = _pasoEje(
      valoresX.reduce(math.max) - valoresX.reduce(math.min) + 2 * margenX,
    );
    final pasoY = _pasoEje(
      valoresY.reduce(math.max) - valoresY.reduce(math.min) + 2 * margenY,
    );
    final limiteMinX = math.max(0, valoresX.reduce(math.min) - margenX);
    final limiteMinY = math.max(0, valoresY.reduce(math.min) - margenY);
    final limiteMaxX = valoresX.reduce(math.max) + margenX;
    final limiteMaxY = valoresY.reduce(math.max) + margenY;

    return _DatosGrafico(
      puntos: puntos,
      curvas: curvas,
      minX: (limiteMinX / pasoX).floorToDouble() * pasoX,
      maxX: (limiteMaxX / pasoX).ceilToDouble() * pasoX,
      minY: (limiteMinY / pasoY).floorToDouble() * pasoY,
      maxY: (limiteMaxY / pasoY).ceilToDouble() * pasoY,
      pasoX: pasoX,
      pasoY: pasoY,
    );
  }

  /// Margen del 8 % del rango, con un mínimo de una unidad.
  static double _margen(double minimo, double maximo) {
    final rango = maximo - minimo;
    return rango <= 0 ? 1 : math.max(rango * 0.08, 0.5);
  }

  /// Paso "redondo" para las marcas de un eje con ~5 divisiones.
  static double _pasoEje(double rango) {
    if (rango <= 0) return 1;
    final objetivo = rango / 5;
    const candidatos = <double>[0.5, 1, 2, 2.5, 3, 5, 10, 12, 15, 20, 25, 50];
    for (final paso in candidatos) {
      if (paso >= objetivo) return paso;
    }
    return 100;
  }
}

/// Etiqueta numérica de un eje sin decimales innecesarios.
String _etiquetaValor(double valor) {
  final entero = valor.roundToDouble();
  return (valor - entero).abs() < 0.001
      ? entero.toStringAsFixed(0)
      : valor.toStringAsFixed(1);
}
