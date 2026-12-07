import 'package:flutter/material.dart';

class PerfilUsoActivo extends StatefulWidget {
  final String tipo;
  final String nombre;
  final String categoria;
  final Map<String, dynamic>? inicial;
  final dynamic horarioEmpresa;
  final dynamic historialUso;
  final ValueChanged<Map<String, dynamic>?> onChanged;

  const PerfilUsoActivo({super.key, required this.tipo, required this.nombre,
    required this.categoria, this.inicial, this.horarioEmpresa, this.historialUso,
    required this.onChanged});

  static const sinPreguntaV3 = <String>{
    'NEVERAS_REFRIGERACION', 'CALENTADORES_AGUA', 'SANITARIOS',
    'GRIFERIA', 'REDUCTORES_CAUDAL',
  };

  @override
  State<PerfilUsoActivo> createState() => _PerfilUsoActivoState();
}

class _PerfilUsoActivoState extends State<PerfilUsoActivo> {
  String? _modo;
  Map<String, dynamic>? _perfilActual;
  int _revision = 0;
  bool get _capturaV3 => widget.categoria.isNotEmpty &&
      widget.categoria != 'OTRO' &&
      !PerfilUsoActivo.sinPreguntaV3.contains(widget.categoria);

  Map<String, dynamic>? get _perfilReal {
    final p = _perfilActual;
    if (p == null) return null;
    if (p['metodologia'] == 'SV_V3') {
      final real = p['uso_real'];
      return real is Map ? Map<String, dynamic>.from(real) : null;
    }
    return p;
  }

  // Se ofrece recuperar el último perfil compatible, pero nunca se aplica solo.
  Map<String, dynamic>? get _historicoReal {
    if (_perfilReal != null || widget.historialUso is! List) return null;
    for (final registro in (widget.historialUso as List).reversed) {
      if (registro is! Map || registro['perfil'] is! Map) continue;
      final p = registro['perfil'] as Map;
      final real = p['metodologia'] == 'SV_V3' ? p['uso_real'] : p;
      if (real is Map && real['version'] == 1 &&
          real['tipo_activo'] == widget.tipo && real['fuente'] == 'declarado_empresa' &&
          const ['apagado','continuo','espera','parcial','sin_uso','uso_fuera','desconocido'].contains(real['modo']) &&
          real['mediciones'] is Map) return Map<String, dynamic>.from(real);
    }
    return null;
  }

  void _publicar(Map<String, dynamic> perfil) {
    _perfilActual = perfil;
    widget.onChanged(perfil);
  }

  void _guardarUsoReal(Map<String, dynamic> real) {
    final actual = _perfilActual;
    // No sustituir el perfil metodológico con una declaración de funcionamiento.
    if (actual != null && actual['metodologia'] == 'SV_V3') {
      _publicar({...actual, 'uso_real': real});
    } else {
      _publicar(real);
    }
  }
  String _valor = '';
  bool get _vitrina => widget.categoria == 'MICROONDAS_VITRINAS' &&
      (['vitrinas calientes','vitrinas'].contains(widget.tipo.toLowerCase()) ||
       widget.nombre.toLowerCase().contains('vitrina'));
  bool get _automatico => widget.categoria == 'LUMINARIAS' || _vitrina;
  bool get _porSemana => ['LAVADORAS', 'SECADORAS'].contains(widget.categoria);
  bool get _porDia => widget.categoria == 'LAVAVAJILLAS_INDUSTRIAL';
  bool get _ciclos => _porSemana || _porDia;
  bool get _permiteJornada => ['AIRES_ACONDICIONADOS', 'TELEVISORES',
    'EXTRACTORES', 'VENTILADORES'].contains(widget.categoria);
  String get _clave => _porSemana ? 'ciclos_semana' : _porDia ? 'ciclos_dia' : 'horas_uso_dia';
  double get _maximo => _ciclos ? 10000 : 24;

  // Solo se utiliza un horario confirmado en la ficha de la empresa.
  // Un cierre igual o anterior a la apertura corresponde a un turno nocturno.
  Map<String, double>? _jornada() {
    final h = widget.horarioEmpresa;
    if (h is! Map || h['confirmado'] != true || h['dias'] is! Map) return null;
    final dias = h['dias'] as Map;
    if (dias.isEmpty || dias.length > 7) return null;
    int? minutos(dynamic v) {
      if (v is! String || !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v)) return null;
      final p = v.split(':');
      return int.parse(p[0]) * 60 + int.parse(p[1]);
    }
    const nombres = ['lunes','martes','miercoles','jueves','viernes','sabado','domingo'];
    final ocupados = <int>{};
    var total = 0;
    for (final e in dias.entries) {
      final indice = nombres.indexOf(e.key.toString());
      final t = e.value;
      if (indice < 0 || t is! Map) return null;
      final a = minutos(t['inicio']);
      final b = minutos(t['fin']);
      if (a == null || b == null) return null;
      final duracion = b <= a ? b + 1440 - a : b - a;
      for (var i = 0; i < duracion; i++) {
        if (!ocupados.add((indice * 1440 + a + i) % 10080)) return null;
      }
      total += duracion;
    }
    return {'horas_uso_dia': total / 60 / dias.length,
      'horas_uso_semana': total / 60, 'dias_uso_semana': dias.length.toDouble()};
  }

  String _formato(double n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2).replaceAll('.', ',');
  String get _pregunta {
    if (widget.categoria == 'LAVADORAS') return '¿Cuántas lavadas realiza por semana?';
    if (widget.categoria == 'SECADORAS') return '¿Cuántas secadas realiza por semana?';
    if (_porDia) return '¿Cuántas lavadas realiza al día?';
    if (widget.categoria == 'TELEVISORES') return '¿Cuántas horas al día está encendido el televisor?';
    return '¿Cuántas horas al día utiliza el equipo?';
  }
  String get _unidad => _porSemana ? 'ciclos/semana' : _porDia ? 'ciclos/día' : 'h/día';

  @override
  void initState() { super.initState(); _cargar(); }

  @override
  void didUpdateWidget(covariant PerfilUsoActivo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tipo != widget.tipo || oldWidget.categoria != widget.categoria ||
        (!identical(oldWidget.inicial, widget.inicial) &&
         !identical(_perfilActual, widget.inicial))) {
      _cargar();
      _revision++;
    }
  }

  void _cargar() {
    _modo = null;
    _valor = '';
    final p = widget.inicial;
    _perfilActual = p != null && p['tipo_activo'] == widget.tipo ? p : null;
    if (p == null || p['tipo_activo'] != widget.tipo || _automatico ||
        p['metodologia'] != 'SV_V3') return;
    if (p['modo'] == 'desconocido') { _modo = 'desconocido'; return; }
    final m = p['mediciones'];
    if (m is! Map) return;
    final v = m[_clave];
    if (v is num && v.isFinite && v >= 0 && v <= _maximo && (!_ciclos || v == v.roundToDouble())) {
      _valor = v.toString();
      _modo = !_ciclos && p['modo'] == 'jornada' && _permiteJornada && _jornada() != null
        ? 'jornada' : (_ciclos ? 'ciclos' : 'horas');
    }
  }

  double? _numero() {
    final n = double.tryParse(_valor.trim().replaceAll(',', '.'));
    if (n == null || !n.isFinite || n < 0 || n > _maximo || (_ciclos && n != n.roundToDouble())) return null;
    return n;
  }

  void _emitir() {
    final modo = _modo;
    if (modo == null) return;
    Map<String, double> datos = {};
    if (modo == 'jornada') {
      final jornada = _jornada();
      if (jornada == null) return;
      datos = jornada;
    } else if (modo != 'desconocido') {
      final n = _numero();
      if (n == null) return;
      datos = {_clave: n};
    }
    final real = _perfilReal;
    _publicar({'version': 1, 'metodologia': 'SV_V3',
      'tipo_activo': widget.tipo, 'modo': modo, 'mediciones': datos,
      'fuente': 'declarado_empresa',
      if (real != null) 'uso_real': real,
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tipo.trim().isEmpty) return const SizedBox.shrink();
    final tema = Theme.of(context);
    final jornada = _jornada();
    final puedeJornada = _permiteJornada && jornada != null;
    final modo = _modo == 'jornada' && !puedeJornada ? 'horas' : _modo;
    final opciones = <String, String>{
      if (puedeJornada) 'jornada': 'Durante toda la jornada (${_formato(jornada!['horas_uso_semana']!)} h/semana)',
      _ciclos ? 'ciclos' : 'horas': _ciclos ? 'Registrar cantidad' : (puedeJornada ? 'Una cantidad de horas diferente' : 'Registrar horas'),
      'desconocido': 'No se conoce',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: tema.colorScheme.primary.withOpacity(0.045),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.colorScheme.primary.withOpacity(0.17))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(Icons.schedule_outlined, size: 20, color: tema.colorScheme.primary),
          const SizedBox(width: 9), Expanded(child: Text('Uso y funcionamiento del equipo',
            style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)))]),
        const SizedBox(height: 12),
        if (_capturaV3 && _automatico) ...[
          Text('Horario del establecimiento', style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(jornada == null ? 'Sin horario confirmado' : '${_formato(jornada['horas_uso_semana']!)} horas semanales', style: tema.textTheme.bodySmall),
        ] else if (_capturaV3) ...[
          Text(_pregunta, style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: ValueKey('modo-${widget.categoria}-$puedeJornada-$_revision'),
            initialValue: opciones.containsKey(modo) ? modo : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: 'Uso del equipo', filled: true,
              fillColor: tema.colorScheme.surface, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
            items: opciones.entries.map((e) => DropdownMenuItem(value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) {
              setState(() { if (_modo != v) _valor = ''; _modo = v; });
              _emitir();
            },
          ),
          if (modo == 'horas' || modo == 'ciclos') ...[
            const SizedBox(height: 12),
            TextFormField(
              key: ValueKey('${widget.categoria}-$modo-$_revision'), initialValue: _valor,
              keyboardType: TextInputType.numberWithOptions(decimal: !_ciclos),
              autovalidateMode: AutovalidateMode.onUserInteraction,
              decoration: InputDecoration(labelText: _ciclos ? 'Cantidad de ciclos' : 'Horas de funcionamiento',
                suffixText: _unidad, filled: true, fillColor: tema.colorScheme.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
              validator: (_) => _numero() == null ? 'Ingresa un valor válido o selecciona No se conoce.' : null,
              onChanged: (v) { _valor = v; if (_modo != modo) _modo = modo; _emitir(); },
            ),
          ],
        ],
        if (_capturaV3) ...[
          const SizedBox(height: 16),
          Divider(color: tema.dividerColor),
          const SizedBox(height: 10),
        ],
        if (_historicoReal != null) ...[
          OutlinedButton.icon(
            icon: const Icon(Icons.history, size: 18),
            label: const Text('Recuperar respuesta anterior'),
            onPressed: () {
              final previo = _historicoReal;
              if (previo == null) return;
              _guardarUsoReal(previo);
              setState(() { _revision++; });
            },
          ),
          const SizedBox(height: 8),
        ],
        UsoRealActivo(
          key: ValueKey('real-${widget.tipo}-${widget.categoria}-$_revision'),
          tipo: widget.tipo,
          categoria: widget.categoria,
          inicial: _perfilReal,
          horario: jornada,
          mostrarHorario: !_capturaV3,
          onChanged: (real) {
            _guardarUsoReal(real);
            setState(() {});
          },
        ),
      ]),
    );
  }
}


/// Captura declarada por la empresa. No sustituye los parámetros de Sentido Verde.
class UsoRealActivo extends StatefulWidget {
  final String tipo;
  final String categoria;
  final Map<String, dynamic>? inicial;
  final Map<String, double>? horario;
  final bool mostrarHorario;
  final ValueChanged<Map<String, dynamic>> onChanged;

  const UsoRealActivo({super.key, required this.tipo, required this.categoria,
    this.inicial, this.horario, this.mostrarHorario = true, required this.onChanged});

  @override
  State<UsoRealActivo> createState() => _UsoRealActivoState();
}

class _UsoRealActivoState extends State<UsoRealActivo> {
  String? _modo;
  Map<String, dynamic> _datos = {};
  final Map<String, String> _texto = {};

  bool get _nevera => widget.categoria == 'NEVERAS_REFRIGERACION';
  bool get _agua => ['SANITARIOS', 'GRIFERIA', 'REDUCTORES_CAUDAL'].contains(widget.categoria);
  bool get _lavado => ['LAVADORAS', 'SECADORAS', 'LAVAVAJILLAS_INDUSTRIAL'].contains(widget.categoria);
  bool get _otro => widget.categoria.isEmpty || widget.categoria == 'OTRO';

  String get _pregunta {
    if (_nevera) return '¿Qué sucede con el refrigerador al terminar la jornada?';
    if (_agua) return '¿Se utiliza este punto de agua fuera del horario de atención?';
    if (_lavado) return '¿Se utiliza este equipo fuera del horario de atención?';
    if (widget.categoria == 'LUMINARIAS') return '¿Qué sucede con la iluminación al cerrar el establecimiento?';
    if (widget.categoria == 'AIRES_ACONDICIONADOS') return '¿Qué sucede con la climatización al cerrar?';
    if (widget.categoria == 'CALENTADORES_AGUA') return '¿Qué sucede con el calentador de agua al cerrar?';
    if (widget.categoria == 'TELEVISORES') return '¿Qué sucede con el televisor al cerrar?';
    return '¿Qué sucede con este equipo al terminar la jornada?';
  }

  Map<String, String> get _opciones {
    if (_nevera) return {
      'apagado': 'Se apaga o desconecta completamente al cerrar',
      'continuo': 'Permanece conectado las 24 horas',
      'parcial': 'Funciona algunas horas después del cierre',
      'desconocido': 'No se conoce',
    };
    if (_agua || _lavado || _otro) return {
      'sin_uso': 'No se utiliza fuera de la jornada',
      'uso_fuera': 'También se utiliza fuera de la jornada',
      'desconocido': 'No se conoce',
    };
    if (widget.categoria == 'LUMINARIAS') return {
      'apagado': 'Se apaga completamente al cerrar',
      'continuo': 'Permanece encendida las 24 horas',
      'parcial': 'Parte de la iluminación queda encendida al cerrar',
      'desconocido': 'No se conoce',
    };
    return {
      'apagado': 'Se apaga o desconecta completamente al cerrar',
      'continuo': 'Permanece conectado o encendido',
      'espera': 'Permanece en modo de espera',
      'parcial': 'Funciona algunas horas después del cierre',
      'desconocido': 'No se conoce',
    };
  }

  static const _historicos = <String, String>{
    'apagado': 'Se apaga al cierre', 'continuo': 'Funcionamiento continuo',
    'espera': 'Modo de espera', 'parcial': 'Funcionamiento parcial',
    'sin_uso': 'Sin uso al cierre', 'uso_fuera': 'Uso fuera del horario',
    'desconocido': 'No se conoce',
  };

  @override
  void initState() {
    super.initState();
    final p = widget.inicial;
    if (p == null || p['tipo_activo'] != widget.tipo) return;
    final modo = p['modo'];
    if (modo is String && _historicos.containsKey(modo)) _modo = modo;
    final m = p['mediciones'];
    if (m is Map) {
      _datos = Map<String, dynamic>.from(m);
      for (final e in _datos.entries) {
        if (e.value is num) _texto[e.key] = e.value.toString();
      }
    }
  }

  Map<String, (String, String, double)> get _campos {
    if (_modo == null || _modo == 'desconocido') return {};
    if (_agua) {
      if (widget.categoria == 'SANITARIOS') return {'descargas_dia': ('Descargas al día, si se conoce', 'descargas/día', 10000)};
      return {'usos_dia': ('Usos al día, si se conoce', 'usos/día', 10000),
        'minutos_uso_dia': ('Minutos de uso al día, si se conoce', 'min/día', 1440)};
    }
    if (_modo == 'parcial') return {
      'horas_fuera_horario_dia': ('Horas adicionales después del cierre', 'h/día', 24),
      if (widget.categoria == 'LUMINARIAS')
        'porcentaje_encendido_fuera': ('Porcentaje de iluminación que queda encendida', '%', 100),
    };
    return {};
  }

  double? _numero(String valor, double maximo) {
    final n = double.tryParse(valor.trim().replaceAll(',', '.'));
    return n != null && n.isFinite && n >= 0 && n <= maximo ? n : null;
  }

  void _emitir() {
    if (_modo == null) return;
    final datos = Map<String, dynamic>.from(_datos);
    for (final e in _campos.entries) {
      final raw = (_texto[e.key] ?? '').trim();
      if (raw.isEmpty) {
        datos.remove(e.key);
      } else {
        final n = _numero(raw, e.value.$3);
        if (n == null) return;
        datos[e.key] = n;
      }
    }
    widget.onChanged({'version': 1, 'tipo_activo': widget.tipo,
      'modo': _modo, 'mediciones': datos, 'fuente': 'declarado_empresa'});
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final opciones = _opciones;
    if (_modo != null && !opciones.containsKey(_modo)) {
      opciones[_modo!] = _historicos[_modo!]!;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(_pregunta, style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
      if (widget.mostrarHorario && !_agua && widget.horario != null) ...[
        const SizedBox(height: 6),
        Text('Horario del establecimiento: ${widget.horario!['horas_uso_semana']!.toStringAsFixed(1)} h/semana',
          style: tema.textTheme.bodySmall),
      ],
      const SizedBox(height: 10),
      PopupMenuButton<String>(
        key: const ValueKey('uso-real-modo'),
        tooltip: 'Uso real del activo',
        initialValue: _modo,
        position: PopupMenuPosition.under,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 180, maxWidth: 420),
        itemBuilder: (_) => [
          for (final e in opciones.entries)
            PopupMenuItem<String>(
              key: ValueKey('uso-real-opcion-${e.key}'),
              value: e.key,
              child: Text(e.value, softWrap: true),
            ),
        ],
        onSelected: (v) {
          if (v == _modo) return;
          setState(() { _modo = v; _datos = {}; _texto.clear(); });
          _emitir();
        },
        child: InputDecorator(
          isEmpty: false,
          decoration: InputDecoration(
            labelText: 'Uso real del activo',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            filled: true,
            isDense: false,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            fillColor: tema.colorScheme.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Row(children: [
            Expanded(child: Text(
              opciones[_modo] ?? 'Selecciona una opción',
              key: const ValueKey('uso-real-modo-valor'),
              softWrap: true,
              style: tema.textTheme.bodyLarge,
            )),
            const SizedBox(width: 8),
            Icon(Icons.arrow_drop_down, color: tema.colorScheme.onSurfaceVariant),
          ]),
        ),
      ),
      for (final e in _campos.entries) ...[
        const SizedBox(height: 12),
        TextFormField(
          key: ValueKey('uso-real-$_modo-${e.key}'), initialValue: _texto[e.key] ?? '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(labelText: e.value.$1, suffixText: e.value.$2,
            filled: true, fillColor: tema.colorScheme.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
          validator: (v) => (v ?? '').trim().isEmpty || _numero(v!, e.value.$3) != null
              ? null : 'Ingresa un valor entre 0 y ${e.value.$3.toInt()}.',
          onChanged: (v) { _texto[e.key] = v; _emitir(); },
        ),
      ],
    ]);
  }
}
