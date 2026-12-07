import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:flutter_test/flutter_test.dart';
void main() {
  test('selector contiene exactamente las 16 categorias oficiales', () {
    expect(Global.tiposActivo, const ['Neveras y refrigeración','Aires acondicionados','Luminarias','Hornos eléctricos','Lavadoras','Secadoras','Calentadores de agua','Televisores','Microondas y vitrinas calientes','Extractores','Ventiladores','Batidoras y molinos','Sanitarios','Grifería','Reductores de caudal','Lavavajillas industrial']);
  });
  test('alias historicos mantienen identificacion y no duplican opciones', () {
    expect(Global.categoriaActivo('Neveras','Nevera'), 'Neveras y refrigeración');
    expect(Global.categoriaActivo('Climatización','Ventilador'), 'Ventiladores');
    expect(Global.categoriaActivo('Vitrinas','Vitrina'), isNull);
    expect(Global.categoriaActivo('Otro','Panel solar'), isNull);
    final opciones = Global.opcionesEdicionActivo('Neveras','Nevera');
    expect(opciones.first,'Neveras');
    expect(opciones.length,16);
    expect(opciones.map((x) => Global.etiquetaTipoActivo(x,'Nevera')).toSet().length,16);
  });
}
