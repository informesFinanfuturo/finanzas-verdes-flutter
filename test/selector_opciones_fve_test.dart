import 'package:finanzas_verdes/views/asesor/client/fve/selectorOpcionesFve.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const opciones = {'a':'Primera','b':'Segunda','c':'Tercera','d':'Cuarta','e':'Quinta'};
  Widget pantalla(Map<String,String> lista, {String? valor, ValueChanged<String?>? cambio,
    GlobalKey<FormState>? formulario, FormFieldValidator<String>? validar}) =>
    MaterialApp(home:Scaffold(body:Form(key:formulario,child:SingleChildScrollView(
      child:SelectorOpcionesFve(valor:valor,opciones:lista,onChanged:cambio,
        validator:validar,decoration:const InputDecoration(labelText:'Selector'))))));

  for (final n in [1,2,3,4,5]) {
    testWidgets('$n opciones: tarjetas solo si son menos de cuatro', (tester) async {
      final lista = Map<String,String>.fromEntries(opciones.entries.take(n));
      await tester.pumpWidget(pantalla(lista,valor:'a',cambio:(_){}));
      if (n < 4) {
        expect(find.byType(DropdownButtonFormField<String>),findsNothing);
        expect(find.byIcon(Icons.radio_button_checked),findsOneWidget);
        expect(find.byIcon(Icons.radio_button_unchecked),findsNWidgets(n-1));
      } else {
        expect(find.byType(DropdownButtonFormField<String>),findsOneWidget);
        expect(find.byIcon(Icons.radio_button_checked),findsNothing);
      }
      expect(tester.takeException(),isNull);
    });
  }
  testWidgets('conserva claves, cambia selección y no ejecuta callback deshabilitado', (tester) async {
    String? valor='a';
    final recibidos=<String?>[];
    const lista={'a':'Primera','b':'Segunda','c':'Tercera'};
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(builder:(context,setState)=>
      SelectorOpcionesFve(valor:valor,opciones:lista,onChanged:(v){recibidos.add(v);setState(()=>valor=v);})))));
    await tester.tap(find.text('Segunda')); await tester.pumpAndSettle();
    expect(valor,'b');expect(recibidos,['b']);
    expect(find.byIcon(Icons.radio_button_checked),findsOneWidget);
    await tester.tap(find.text('Segunda'));await tester.pumpAndSettle();
    expect(recibidos,['b']);
    await tester.pumpWidget(pantalla(lista,valor:'b'));
    await tester.tap(find.text('Tercera'));await tester.pumpAndSettle();
    expect(recibidos,['b']);
    expect(tester.takeException(),isNull);
  });
  testWidgets('validador obligatorio y sincronización de opciones dinámicas', (tester) async {
    final formulario=GlobalKey<FormState>();
    String? valor;
    var lista=const {'a':'Primera','b':'Segunda','c':'Tercera'};
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(builder:(context,setState)=>Column(children:[
      Form(key:formulario,child:SelectorOpcionesFve(valor:valor,opciones:lista,
        onChanged:(v)=>setState(()=>valor=v),validator:(v)=>v==null?'Requerido':null)),
      TextButton(onPressed:()=>setState(()=>lista=opciones),child:const Text('Ampliar')),
      TextButton(onPressed:()=>setState(()=>lista=const {}),child:const Text('Vaciar')),
    ])))));
    expect(formulario.currentState!.validate(),isFalse);await tester.pumpAndSettle();
    expect(find.text('Requerido'),findsOneWidget);
    await tester.tap(find.text('Segunda'));await tester.pumpAndSettle();
    expect(valor,'b');expect(formulario.currentState!.validate(),isTrue);
    await tester.tap(find.text('Ampliar'));await tester.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>),findsOneWidget);
    expect(formulario.currentState!.validate(),isTrue);
    await tester.tap(find.text('Vaciar'));await tester.pumpAndSettle();
    expect(find.text('No hay opciones disponibles.'),findsOneWidget);
    expect(formulario.currentState!.validate(),isFalse);await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
  });
  testWidgets('tarjetas con textos largos en ancho reducido y tema oscuro', (tester) async {
    await tester.pumpWidget(MaterialApp(theme:ThemeData.dark(),home:Scaffold(body:Center(child:SizedBox(width:300,
      child:SingleChildScrollView(child:SelectorOpcionesFve(valor:'a',
        opciones:const {'a':'Activo verde de reemplazo con nombre largo y varias palabras','b':'Segundo equipo'},
        onChanged:(_){},descripciones:const {'a':'Detalle de selección','b':'Otro detalle'})))))));
    expect(find.byIcon(Icons.radio_button_checked),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
