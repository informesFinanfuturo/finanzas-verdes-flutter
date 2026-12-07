import 'package:finanzas_verdes/views/asesor/client/diagnostico/ViewDiagnosticoAsesor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  test('activo historico sin identificador no consulta una clave nula', () {
    final alternativas = <int, Map<String, dynamic>>{
      1: {'evaluacion_v3': {'estado': 'elegible'}},
    }.obs;
    expect(alternativaDiagnosticoPorActivo(alternativas, null), isNull);
    expect(alternativas.keys, [1]);
  });

  test('activo identificado sin producto conserva ausencia de alternativa', () {
    final alternativas = <int, Map<String, dynamic>>{}.obs;
    expect(alternativaDiagnosticoPorActivo(alternativas, 42), isNull);
    expect(alternativas, isEmpty);
  });

  test('alternativa historica conserva sus referencias sin evaluar V3', () {
    final previa = <String, dynamic>{
      'id_item': 13,
      'consumo_referencia_ia': {'valor': 60},
    };
    final alternativas = <int, Map<String, dynamic>>{2: previa}.obs;
    final alternativa = alternativaDiagnosticoPorActivo(alternativas, 2);
    expect(identical(alternativa, previa), isTrue);
    expect(alternativa?['evaluacion_v3'], isNull);
    expect(alternativa?['consumo_referencia_ia'], {'valor': 60});
  });

  test('alternativa V3 conserva exactamente evaluacion y estado', () {
    final previa = <String, dynamic>{
      'id_item': 14,
      'evaluacion_v3': {'estado': 'no_elegible'},
    };
    final alternativas = <int, Map<String, dynamic>>{3: previa}.obs;
    final alternativa = alternativaDiagnosticoPorActivo(alternativas, 3);
    expect(identical(alternativa, previa), isTrue);
    expect(alternativa?['evaluacion_v3'], {'estado': 'no_elegible'});
    expect(alternativas.keys, [3]);
  });
}
