import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const etiquetasTrayectoria = <String, String>{
  'experiencia': 'Experiencia del negocio (años)',
  'negocio': 'Antigüedad del negocio (años)',
  'ubicacion': 'Tiempo en la dirección actual (años)',
};

// Fecha civil interna de Colombia; no se solicita al asesor.
DateTime hoyTrayectoriaEmpresa() {
  final local = DateTime.now().toUtc().subtract(const Duration(hours: 5));
  return DateTime.utc(local.year, local.month, local.day);
}

String _iso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';

DateTime? _fechaIso(Object? valor) {
  if (valor is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(valor)) return null;
  final f = DateTime.tryParse(valor);
  if (f == null || f.year < 1 || _iso(f) != valor) return null;
  return DateTime.utc(f.year, f.month, f.day);
}

// Años completos: no se adelanta un aniversario por redondeo.
int _aniosCompletos(DateTime inicio, DateTime referencia) {
  final antesDelAniversario = referencia.month < inicio.month ||
      (referencia.month == inicio.month && referencia.day < inicio.day);
  return referencia.year - inicio.year - (antesDelAniversario ? 1 : 0);
}

// Compatibilidad de lectura. No modifica los datos originales de la BD.
int? aniosTrayectoriaEmpresa(Object? dato, {DateTime? hoy}) {
  if (dato is! Map) return null;
  final ahora = hoy ?? hoyTrayectoriaEmpresa();
  final referencia = DateTime.utc(ahora.year, ahora.month, ahora.day);
  switch (dato['modo']) {
    case 'fecha':
      final fecha = _fechaIso(dato['fecha']);
      if (fecha == null || fecha.isAfter(referencia)) return null;
      return _aniosCompletos(fecha, referencia);
    case 'anio':
      final anio = dato['anio'];
      if (anio is! int || anio < 1 || anio > referencia.year) return null;
      return referencia.year - anio;
    case 'aproximado':
      final valor = dato['anios'];
      if (valor is! num || !valor.isFinite || valor < 0 || valor > referencia.year) return null;
      final declaracion = _fechaIso(dato['fecha_declaracion']);
      if (declaracion == null || declaracion.isAfter(referencia)) return valor.floor();
      if (valor == valor.floor()) return valor.toInt() + _aniosCompletos(declaracion, referencia);
      // Declaraciones decimales históricas: años completos sin inventar precisión.
      return (valor + referencia.difference(declaracion).inDays / 365.2425).floor();
    default:
      return null;
  }
}

String resumenDatoTrayectoria(Object? dato, {DateTime? hoy}) {
  if (dato is! Map) return 'No registrado';
  if (dato['modo'] == 'no_sabe') return 'Pendiente de completar';
  if (dato['modo'] == 'no_aplica') return 'Pendiente de completar';
  final n = aniosTrayectoriaEmpresa(dato, hoy: hoy);
  return n == null ? 'Sin información válida' : '${dato['modo'] == 'fecha' ? '' : '≈ '}$n años';
}

String resumenTrayectoriaEmpresa(Object? perfil, String campo, {DateTime? hoy}) {
  if (perfil is! Map) return 'No registrado';
  return resumenDatoTrayectoria(perfil[campo], hoy: hoy);
}

class TrayectoriaEmpresaEditor extends StatefulWidget {
  final Map<String, dynamic>? inicial;
  final VoidCallback? onChanged;
  final bool habilitado;
  const TrayectoriaEmpresaEditor({super.key, this.inicial, this.onChanged, this.habilitado = true});

  @override
  State<TrayectoriaEmpresaEditor> createState() => TrayectoriaEmpresaEditorState();
}

class TrayectoriaEmpresaEditorState extends State<TrayectoriaEmpresaEditor> {
  final _datos = <String, TextEditingController>{};
  late final DateTime _hoy;

  @override
  void initState() {
    super.initState();
    _hoy = hoyTrayectoriaEmpresa();
    for (final campo in etiquetasTrayectoria.keys) {
      final n = aniosTrayectoriaEmpresa(widget.inicial?[campo], hoy: _hoy);
      _datos[campo] = TextEditingController(text: n == null ? '' : n.toString());
    }
  }

  @override
  void dispose() {
    for (final control in _datos.values) { control.dispose(); }
    super.dispose();
  }

  void _cambio() {
    setState(() {});
    widget.onChanged?.call();
  }

  int? _numero(String campo) {
    final s = _datos[campo]!.text;
    if (RegExp(r'^[0-9]+$').stringMatch(s) != s) return null;
    final n = int.tryParse(s);
    return n == null || n < 0 || n > _hoy.year ? null : n;
  }

  String? _error(String campo) => _numero(campo) == null ? 'Ingresa una cantidad entera de años' : null;
  Map<String, dynamic> _capturaCampo(String campo) => {'modo':'aproximado', 'anios':_numero(campo)};

  // Raw text is a draft, not a validated trajectory or an official answer.
  Map<String, dynamic> valoresBorrador() => {
    for (final e in _datos.entries) e.key: e.value.text,
  };
  void restaurarBorrador(Map<String, dynamic> valores) {
    for (final campo in _datos.keys) {
      final valor = valores[campo];
      if (valor is String && RegExp(r'^[0-9]*$').hasMatch(valor)) {
        _datos[campo]!.text = valor;
      }
    }
    _cambio();
  }

  /// Solo se utiliza después de validar el Form que contiene este editor.
  Map<String, dynamic> captura() => {
    'version': 4,
    'revision_esperada': widget.inicial?['revision'] ?? 0,
    'experiencia': _capturaCampo('experiencia'),
    'negocio': _capturaCampo('negocio'),
    'ubicacion': _capturaCampo('ubicacion'),
  };

  static const _anchoControl = 238.0;
  static const _separacion = 14.0;

  TextStyle _estiloEtiqueta(BuildContext context) =>
      DefaultTextStyle.of(context).style.copyWith(fontWeight: FontWeight.w600);

  // Mide las etiquetas reales (incluidas las personalizadas) para alinear
  // los controles de cada fila incluso si una etiqueta ocupa varias lineas.
  double _altoEtiquetas(BuildContext context, List<String> campos, double ancho) {
    var alto = 0.0;
    for (final campo in campos) {
      final medida = TextPainter(
        text: TextSpan(text: '${etiquetasTrayectoria[campo]!} *', style: _estiloEtiqueta(context)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: ancho);
      if (medida.height > alto) alto = medida.height;
      medida.dispose();
    }
    return alto.ceilToDouble();
  }

  Widget _campo(String campo, {double altoEtiqueta = 0}) => Column(
    key: ValueKey('trayectoria-$campo'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ConstrainedBox(
        constraints: BoxConstraints(minHeight: altoEtiqueta),
        child: Text('${etiquetasTrayectoria[campo]!} *', style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      const SizedBox(height: 6),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _anchoControl),
        child: TextFormField(
          key: ValueKey('valor-$campo-anios'),
          controller: _datos[campo],
          enabled: widget.habilitado,
          keyboardType: TextInputType.number,
          inputFormatters: [
            TextInputFormatter.withFunction((anterior, nuevo) =>
                RegExp(r'^[0-9]*$').stringMatch(nuevo.text) == nuevo.text
                    ? nuevo : anterior),
          ],
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: '—',
            suffixText: 'años',
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            errorMaxLines: 3,
          ),
          validator: (_) => _error(campo),
          onChanged: (_) => _cambio(),
        ),
      ),
    ],
  );

  Widget _camposResponsivos(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final escala = MediaQuery.textScalerOf(context).scale(14) / 14;
      final ancho = constraints.maxWidth;
      final columnas = ancho >= 650 * escala ? 3 : ancho >= 460 * escala ? 2 : 1;
      final anchoCampo = ((ancho - _separacion * (columnas - 1)) / columnas).floorToDouble();
      const campos = ['experiencia', 'negocio', 'ubicacion'];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var inicio = 0; inicio < campos.length; inicio += columnas) ...[
            if (inicio > 0) const SizedBox(height: 14),
            Builder(builder: (context) {
              final fila = campos.skip(inicio).take(columnas).toList();
              final alto = _altoEtiquetas(context, fila, anchoCampo);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < fila.length; i++) ...[
                    if (i > 0) const SizedBox(width: _separacion),
                    SizedBox(width: anchoCampo, child: _campo(fila[i], altoEtiqueta: alto)),
                  ],
                ],
              );
            }),
          ],
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Container(
          key: const ValueKey('trayectoria-panel'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8,),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Trayectoria empresarial', style: tema.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              const Text('Registra los años completos transcurridos. Si es menos de un año, registra 0.'),
              const SizedBox(height: 16),
              _camposResponsivos(context),
            ],
          ),
        ),
      ),
    );
  }
}
