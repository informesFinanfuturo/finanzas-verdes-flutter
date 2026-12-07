import 'package:finanzas_verdes/views/asesor/client/mipyme/trayectoriaEmpresa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> fecha(String valor) => {'modo': 'fecha', 'fecha': valor};
Map<String, dynamic> anos(num valor) => {'modo':'aproximado','anios':valor};
Map<String, dynamic> get perfil => {
  'version':1,'revision':3,'id_empresario':1,
  'experiencia':fecha('2011-12-01'),'negocio':{'modo':'anio','anio':2021},
  'ubicacion':anos(2),'preexistente':'si','establecimiento':fecha('2016-12-01'),
};

void main() {
  final hoy=DateTime.utc(2026,12,1);
  test('lectura de históricos muestra solo años, sin fechas de captura', () {
    expect(resumenDatoTrayectoria(fecha('2011-12-01'),hoy:hoy),'15 años');
    expect(resumenDatoTrayectoria({'modo':'anio','anio':2021},hoy:hoy),'≈ 5 años');
    expect(resumenDatoTrayectoria({...anos(2),'fecha_declaracion':'2024-12-01'},hoy:hoy),'≈ 4 años');
    expect(resumenDatoTrayectoria(anos(2.5),hoy:hoy),'≈ 2 años');
  });
  test('cero, no registrado y no aplica son distintos', () {
    expect(resumenDatoTrayectoria(null,hoy:hoy),'No registrado');
    expect(resumenDatoTrayectoria({'modo':'no_sabe'},hoy:hoy),'Pendiente de completar');
    expect(resumenDatoTrayectoria({'modo':'no_aplica'},hoy:hoy),'Pendiente de completar');
    expect(resumenDatoTrayectoria(anos(0),hoy:hoy),'≈ 0 años');
  });
  test('datos históricos inválidos no se convierten en cero', () {
    expect(aniosTrayectoriaEmpresa(fecha('2026-02-29'),hoy:hoy),isNull);
    expect(aniosTrayectoriaEmpresa(fecha('2026-12-02'),hoy:hoy),isNull);
    expect(aniosTrayectoriaEmpresa({'modo':'anio','anio':2027},hoy:hoy),isNull);
    expect(aniosTrayectoriaEmpresa(anos(-1),hoy:hoy),isNull);
  });
  late GlobalKey<FormState> form;
  late GlobalKey<TrayectoriaEmpresaEditorState> editor;
  setUp(() {form=GlobalKey<FormState>();editor=GlobalKey<TrayectoriaEmpresaEditorState>();});
  Future<void> render(WidgetTester tester, Map<String,dynamic>? datos) async {
    tester.view.physicalSize=const Size(1200,1500);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:Form(key:form,child:TrayectoriaEmpresaEditor(key:editor,inicial:datos))))));
    await tester.pumpAndSettle();
  }
  Finder valor(String campo)=>find.byKey(ValueKey('valor-$campo-anios'));
  testWidgets('históricos conocidos se precargan en años, sin selector de fechas', (tester) async {
    await render(tester,perfil);
    expect(form.currentState!.validate(),isTrue);
    final d=editor.currentState!.captura();
    expect(d['version'],4);expect(d['revision_esperada'],3);
    for(final campo in ['experiencia','negocio','ubicacion']) {
      expect(d[campo],anos(aniosTrayectoriaEmpresa(perfil[campo])!));
      expect(valor(campo),findsOneWidget);
    }
    expect(find.byType(DropdownButtonFormField<String>),findsNothing);
    expect(find.byIcon(Icons.calendar_today_outlined),findsNothing);
    expect(find.text('Fecha exacta'),findsNothing);
    expect(valor('establecimiento'),findsNothing);
    expect(d.containsKey('preexistente'),isFalse);
    expect(d.containsKey('establecimiento'),isFalse);
    expect(etiquetasTrayectoria.keys.toList(),['experiencia','negocio','ubicacion']);
  });
  testWidgets('nueva empresa requiere solo tres duraciones, acepta cero y enteros', (tester) async {
    await render(tester,null);expect(form.currentState!.validate(),isFalse);
    await tester.enterText(valor('experiencia'),'15');
    await tester.enterText(valor('negocio'),'0');
    expect(form.currentState!.validate(),isFalse);
    await tester.enterText(valor('ubicacion'),'0');
    expect(form.currentState!.validate(),isTrue);
    final d=editor.currentState!.captura();
    expect(d['negocio'],anos(0));expect(d['ubicacion'],anos(0));
    expect(d.keys.toSet(),{'version','revision_esperada','experiencia','negocio','ubicacion'});
  });
  testWidgets('no sabe histórico queda vacío y se debe completar', (tester) async {
    await render(tester,{...perfil,'experiencia':{'modo':'no_sabe'}});
    expect(form.currentState!.validate(),isFalse);
    expect(tester.widget<TextFormField>(valor('experiencia')).controller!.text,isEmpty);
    await tester.enterText(valor('experiencia'),'15');expect(form.currentState!.validate(),isTrue);
  });
  testWidgets('ninguna historia previa requiere preguntas adicionales', (tester) async {
    for (final previo in ['si','no','no_sabe','no_aplica']) {
      await tester.pumpWidget(const SizedBox());
      await render(tester,{...perfil,'preexistente':previo,'referencia_establecimiento':fecha('2016-12-01')});
      expect(form.currentState!.validate(),isTrue);
      expect(find.byKey(const ValueKey('trayectoria-preexistente')),findsNothing);
      expect(valor('establecimiento'),findsNothing);
      expect(find.textContaining('Dato anterior del establecimiento'),findsNothing);
      expect(editor.currentState!.captura().containsKey('preexistente'),isFalse);
    }
  });
  testWidgets('histórico sin ubicación queda pendiente y requiere completar', (tester) async {
    await render(tester,{...perfil,'version_captura':2,'ubicacion':{'modo':'no_aplica'},'preexistente':'no_aplica','establecimiento':{'modo':'no_aplica'}});
    expect(valor('ubicacion'),findsOneWidget);
    expect(tester.widget<TextFormField>(valor('ubicacion')).controller!.text,isEmpty);
    expect(form.currentState!.validate(),isFalse);
    await tester.enterText(valor('ubicacion'),'2');
    expect(form.currentState!.validate(),isTrue);
    expect(editor.currentState!.captura()['ubicacion'],anos(2));
  });
  testWidgets('todos los campos bloquean texto, decimales, signos, fechas y pegado inválido', (tester) async {
    await render(tester,perfil);
    for(final campo in ['experiencia','negocio','ubicacion']) {
      final f=valor(campo);
      await tester.enterText(f,'12');
      final c=tester.widget<TextFormField>(f).controller!;
      expect(c.text,'12');
      for(final s in ['abc','12abc','-1','+1','01/12/2024','No sabe','NaN','Infinity','1e2','1,2.3','1..2','1,234','12 3',' 12','12,34','0.5','0,5','2.75','1,','1.','.',',','12\n']) {
        await tester.enterText(f,s);
        expect(c.text,'12',reason:'$campo: $s');
      }
      await tester.enterText(f,'0');expect(c.text,'0');
      await tester.enterText(f,'');expect(c.text,isEmpty);
      expect(form.currentState!.validate(),isFalse);
      await tester.enterText(f,'9999');expect(form.currentState!.validate(),isFalse);
      await tester.enterText(f,'1');expect(form.currentState!.validate(),isTrue);
    }
  });
  test('años completos no se anticipan antes del aniversario', () {
    expect(aniosTrayectoriaEmpresa(fecha('2011-12-01'),hoy:DateTime.utc(2026,11,30)),14);
    expect(aniosTrayectoriaEmpresa({...anos(15),'fecha_declaracion':'2026-12-01'},hoy:DateTime.utc(2027,11,30)),15);
    expect(aniosTrayectoriaEmpresa({...anos(15),'fecha_declaracion':'2026-12-01'},hoy:DateTime.utc(2027,12,1)),16);
    expect(aniosTrayectoriaEmpresa(anos(0.75),hoy:hoy),0);
  });
  testWidgets('histórico decimal se precarga como años completos sin modificar el dato original', (tester) async {
    final datos={...perfil,'version_captura':2,'experiencia':anos(15.75),'ubicacion':anos(0.5)};
    await render(tester,datos);
    expect(tester.widget<TextFormField>(valor('experiencia')).controller!.text,'15');
    expect(tester.widget<TextFormField>(valor('ubicacion')).controller!.text,'0');
    expect(form.currentState!.validate(),isTrue);
    expect(editor.currentState!.captura()['experiencia'],anos(15));
    expect(datos['experiencia'],anos(15.75));
  });
}
