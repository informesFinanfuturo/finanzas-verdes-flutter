import 'package:finanzas_verdes/views/shared/catalog_product_photo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('identificador de producto valido y limites', () {
    expect(catalogProductId(12), 12);
    expect(catalogProductId('12'), 12);
    for (final value in [null, 0, -1, 1.2, 'foo', '2147483648']) {
      expect(catalogProductId(value), isNull);
    }
  });
  test('enlaces de origen HTTPS permitidos, sin destinos externos', () {
    expect(catalogPhotoSource('https://lapipa.com/images/a.jpg'), isNotNull);
    expect(catalogPhotoSource('https://www.comercialcaldas.com/producto/a/'), isNotNull);
    for (final value in ['http://lapipa.com/a.jpg', 'https://evil.invalid/a.jpg',
      'https://lapipa.com:444/a.jpg','https://user@lapipa.com/a.jpg','javascript:alert(1)']) {
      expect(catalogPhotoSource(value), isNull);
    }
  });
  test('URL de referencia limitada a imagenes publicas HTTPS de Comercial Caldas', () {
    expect(catalogReferenceUrl('https://comercialcaldas.com/wp-content/uploads/2024/02/nevera.jpg'), isNotNull);
    for (final value in ['https://lapipa.com/images/nevera.jpg','https://comercialcaldas.com/producto/a/',
      'https://comercialcaldas.com/wp-content/uploads/logo.png','https://comercialcaldas.com/wp-content/uploads/a.svg',
      'https://evil.invalid/a.jpg','http://comercialcaldas.com/a.jpg','https://user@comercialcaldas.com/a.jpg']) {
      expect(catalogReferenceUrl(value), isNull);
    }
  });
  for (final dark in [false, true]) {
    testWidgets('sin imagen en tema oscuro=$dark', (tester) async {
      await tester.pumpWidget(MaterialApp(theme:dark?ThemeData.dark():ThemeData.light(),
        home:const Scaffold(body:Center(child:SizedBox(width:160,height:120,child:CatalogPhotoFrame())))));
      expect(find.text('Sin imagen'), findsOneWidget);
      expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('miniatura compacta sin desbordamiento', (tester) async {
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Center(child:SizedBox(
      width:54,height:54,child:CatalogPhotoFrame(compact:true))))));
    expect(find.byIcon(Icons.image_not_supported_outlined),findsOneWidget);
    expect(find.text('Sin imagen'),findsNothing);
    expect(tester.takeException(),isNull);
  });
  testWidgets('estado de carga tiene dimensiones acotadas', (tester) async {
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Center(child:SizedBox(
      width:130,height:90,child:CatalogPhotoFrame(loading:true))))));
    expect(find.byType(CircularProgressIndicator),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
