import 'dart:async';
import 'dart:convert';
import 'package:finanzas_verdes/services/mfa_qr.dart';
import 'package:finanzas_verdes/services/session_manager.dart';
import 'package:finanzas_verdes/services/session_http.dart';
import 'package:finanzas_verdes/services/session_tabs.dart';
import 'package:finanzas_verdes/services/session_tabs_native.dart'
    if (dart.library.js_interop) 'package:finanzas_verdes/services/session_tabs_web.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:finanzas_verdes/services/draft_commit.dart';
import 'package:finanzas_verdes/services/empresa_revision.dart';
import 'package:finanzas_verdes/services/registro_revision.dart';
import 'package:finanzas_verdes/services/local_form_draft.dart' show draftFingerprint;
import 'package:finanzas_verdes/services/draft_storage_native.dart'
    if (dart.library.js_interop) 'package:finanzas_verdes/services/draft_storage_web.dart';
import 'package:get/get.dart' show GetMaterialApp;
import 'package:http/testing.dart';

class _RecordingTransport extends BaseClient {
  _RecordingTransport(this.record, this.status);
  final void Function(BaseRequest) record;
  final int status;
  @override
  Future<StreamedResponse> send(BaseRequest request) async {
    record(request);
    await request.finalize().drain<void>();
    return StreamedResponse(Stream<List<int>>.value(utf8.encode('{}')), status);
  }
}

class TestSession extends SessionManager {
  int renewals = 0;
  bool invalidated = false;
  bool valid = true;
  @override
  bool get active => valid;
  @override
  bool ownsToken(String token) => valid && (token == 'old' || token == 'new');
  @override
  Future<String> authorize(String requested, {bool serverRejected = false}) async {
    if (serverRejected) { renewals++; return 'new'; }
    return requested;
  }
  @override
  void invalidate() { invalidated = true; valid = false; generation++; }
  @override
  void lock() {}
}
class _MemoryTabs implements SessionTabs {
  String? marker;
  bool busy = false;
  @override bool get enabled => true;
  @override String? readMarker() => marker;
  @override void writeMarker(String value) { marker = value; }
  @override Future<T> exclusive<T>(Future<T> Function() operation) async {
    if (busy) throw const SessionTabsBusy();
    busy = true;
    try { return await operation(); } finally { busy = false; }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Registro: revision del editor no cambia al refrescar la galeria', () {
    final original = {'revision_registro': '42', 'nombre': 'Activo ficticio'};
    final revision = RegistroRevision()..capture(original['revision_registro']);
    original['revision_registro'] = '43';
    expect(revision.requiredValue, '42');
    revision.capture('44');
    expect(revision.requiredValue, '44');
  });
  test('Registro: revision ausente o invalida impide guardar', () {
    final revision = RegistroRevision();
    expect(() => revision.requiredValue, throwsStateError);
    for (final value in [null, 42, '0', '42\n', '4294967296']) {
      revision.capture(value);
      expect(() => revision.requiredValue, throwsStateError);
    }
  });
  test('Empresa: revision de fila valida sin coercion', () {
    for (final value in ['1', '42', '4294967295']) {
      expect(parseEmpresaRevision(value), value);
    }
    for (final value in [null, 42, 1.0, '', '0', '042', '-1', ' 42', '42\n', '4294967296', '1e2', 'abc']) {
      expect(parseEmpresaRevision(value), isNull);
    }
  });
  test('Empresa: metadato de revision no invalida borradores anteriores', () {
    final previous = <String, dynamic>{'id_mipyme': 33, 'nombre_mipyme': 'Prueba', 'trayectoria_empresarial': {'revision': 4}};
    final current = <String, dynamic>{...previous, 'revision_empresa': '42'};
    expect(draftFingerprint(empresaDraftBaseline(current)), draftFingerprint(previous));
    expect(current['revision_empresa'], '42');
    expect(draftFingerprint(empresaDraftBaseline({...current, 'nombre_mipyme': 'Otro'})), isNot(draftFingerprint(previous)));
  });
  final url = Uri.parse('http://localhost:4000/api/client/mipyme/1');
  Request mutation() => Request('PATCH', url)
    ..headers['Authorization']='Bearer old'
    ..headers['Content-Type']='application/json'
    ..body='{"cantidad_empleados":6,"revision_empresa":"42"}';
  test('El destino real exige mismo origen y admite las dos rutas de archivos', () {
    final base = Uri.parse('http://localhost:4000/api/');
    for (final target in ['http://localhost:4000/api/login/login',
      'http://localhost:4000/api/uploads/a.pdf', 'http://localhost:4000/uploads/a.jpg']) {
      expect(isSessionApiUri(Uri.parse(target), base), true);
    }
    for (final target in ['http://localhost:4001/api/login/login',
      'https://localhost:4000/api/login/login', 'http://other.invalid:4000/api/login/login',
      'http://localhost:4000/apix/a', 'http://localhost:4000/other',
      'http://user@localhost:4000/api/a', 'http://localhost:4000/api/a#fragment']) {
      expect(isSessionApiUri(Uri.parse(target), base), false);
    }
  });
  test('No se transmite autorización fuera de la API', () async {
    final s = TestSession();
    var sent = 0;
    final c = SessionHttpClient(session: s, isApi: (_) => false,
      transport: () => MockClient((_) async { sent++; return Response('{}',200); }));
    addTearDown(c.close);
    await expectLater(c.send(Request('GET', Uri.parse('https://externo.invalid/a'))
      ..headers['Authorization'] = 'Bearer old'), throwsA(isA<SessionFailure>()));
    expect(sent, 0);
  });
  test('Una autorización malformada no se transmite', () async {
    var sent = 0;
    final c = SessionHttpClient(session: TestSession(), isApi: (_) => true,
      transport: () => MockClient((_) async { sent++; return Response('{}',200); }));
    addTearDown(c.close);
    await expectLater(c.send(Request('GET',url)..headers['Authorization']='Basic fixture'),
      throwsA(isA<SessionFailure>()));
    expect(sent, 0);
  });
  test('Login sin token no permite redirección automática', () async {
    bool? follow;
    final c = SessionHttpClient(session: TestSession(), isApi: (_) => true,
      transport: () => _RecordingTransport((r) { follow = r.followRedirects; }, 307));
    addTearDown(c.close);
    final r = await c.send(Request('POST',url)..body='{}');
    expect(r.statusCode,307);
    expect(follow,false);
  });
  test('Petición pública sin autorización conserva transporte', () async {
    bool? follow;
    final c = SessionHttpClient(session: TestSession(), isApi: (_) => false,
      transport: () => _RecordingTransport((r) { follow = r.followRedirects; }, 200));
    addTearDown(c.close);
    expect((await c.send(Request('GET',Uri.parse('https://externo.invalid/publico')))).statusCode,200);
    expect(follow,true);
  });
  test('Vencimiento confirmado: un solo reintento con mismo contenido', () async {
    final s=TestSession(); final tokens=<String?>[]; final bodies=<String>[];
    final c=SessionHttpClient(session:s,isApi:(_)=>true,transport:()=>MockClient((r) async {
      tokens.add(r.headers['authorization']);bodies.add(r.body);
      return tokens.length==1 ? Response('{"code":"AUTH_TOKEN_EXPIRED"}',401) : Response('{}',200);
    }));
    final r=await c.send(mutation());
    expect(r.statusCode,200);expect(tokens,['Bearer old','Bearer new']);expect(bodies,['{"cantidad_empleados":6,"revision_empresa":"42"}','{"cantidad_empleados":6,"revision_empresa":"42"}']);expect(s.renewals,1);c.close();
  });
  test('Conflicto de empresa tras renovar no se reintenta ni reemplaza la revision', () async {
    final session = TestSession();
    final bodies = <String>[];
    final client = SessionHttpClient(session: session, isApi: (_) => true,
      transport: () => MockClient((request) async {
        bodies.add(request.body);
        return bodies.length == 1
          ? Response('{"code":"AUTH_TOKEN_EXPIRED"}', 401)
          : Response('{"code":"EMPRESA_REVISION_CONFLICTO"}', 409);
      }));
    addTearDown(client.close);
    expect((await client.send(mutation())).statusCode, 409);
    expect(session.renewals, 1);
    expect(bodies, List.filled(2, '{"cantidad_empleados":6,"revision_empresa":"42"}'));
  });
  test('Token reemplazado: un solo reintento con nuevo token', () async {
    final s=TestSession(); final tokens=<String?>[];
    final c=SessionHttpClient(session:s,isApi:(_)=>true,transport:()=>MockClient((r) async {
      tokens.add(r.headers['authorization']);
      return tokens.length==1 ? Response('{"code":"AUTH_TOKEN_REPLACED"}',401) : Response('{}',200);
    }));
    expect((await c.send(mutation())).statusCode,200);
    expect(tokens,['Bearer old','Bearer new']); expect(s.renewals,1); c.close();
  });
  test('Cierre directo usa la ruta y credencial propia, no el gate', () async {
    final urls=<String>[]; final headers=<String?>[];
    final session=SessionManager(loginUri:()=>Uri.parse('http://localhost:4000/api/login/login'),
      transport:()=>MockClient((r) async {
        urls.add(r.url.toString()); headers.add(r.headers['authorization']);
        return Response('',204);
      }));
    expect(await session.revokeOnServer('fixture'),true);
    expect(urls,['http://localhost:4000/api/login/logout']);
    expect(headers,['Bearer fixture']); session.dispose();
  });
  test('Cierre sin confirmacion no se presenta como revocado', () async {
    final session=SessionManager(loginUri:()=>Uri.parse('http://localhost:4000/api/login/login'),
      transport:()=>MockClient((_) async=>Response('{}',503)));
    expect(await session.revokeOnServer('fixture'),false); session.dispose();
  });
  test('401 sin codigo verificable no se reintenta', () async {
    final s=TestSession();var n=0;
    final c=SessionHttpClient(session:s,isApi:(_)=>true,transport:()=>MockClient((r) async {n++;return Response('{}',401);}));
    await expectLater(c.send(mutation()),throwsA(isA<SessionFailure>()));expect(n,1);expect(s.renewals,0);c.close();
  });
  test('Revocacion invalida sesion y no reintenta', () async {
    final s=TestSession();var n=0;
    final c=SessionHttpClient(session:s,isApi:(_)=>true,transport:()=>MockClient((r) async {n++;return Response('{"code":"AUTH_SESSION_REVOKED"}',401);}));
    await expectLater(c.send(mutation()),throwsA(isA<SessionFailure>()));expect(n,1);expect(s.invalidated,true);c.close();
  });
  test('403 y fallo de red no se reintentan', () async {
    final s=TestSession();var n=0;
    final c=SessionHttpClient(session:s,isApi:(_)=>true,transport:()=>MockClient((r) async {n++;return Response('{}',403);}));
    expect((await c.send(mutation())).statusCode,403);expect(n,1);c.close();
    final d=SessionHttpClient(session:s,isApi:(_)=>true,transport:()=>MockClient((r) async {n++;throw ClientException('offline');}));
    await expectLater(d.send(mutation()),throwsA(isA<ClientException>()));expect(n,2);expect(s.renewals,0);d.close();
  });
  test('JWT para temporizador local: mismo usuario, rol y version', () {
    final user={'id_usuario':1,'email':'test@example.invalid','rol':{'id_rol':2,'nombre_rol':'asesor'}};
    String token(int version) => 'a.${base64Url.encode(utf8.encode(jsonEncode({'id_usuario':1,'id_rol':2,'nombre_rol':'asesor','token_version':version,'iat':1000,'exp':1090})))}.b';
    final first=SessionIdentity.parse(token(1),user)!;
    expect(first.sameAccount(SessionIdentity.parse(token(1),user)!),true);
    expect(first.sameAccount(SessionIdentity.parse(token(2),user)!),false);
    expect(first.expiresAt.difference(first.issuedAt).inSeconds,90);
    expect(SessionIdentity.parse(token(1),{...user,'id_usuario':9}),isNull);
  });

  const realUser = {
    'id_usuario': 1,
    'email': 'test@example.invalid',
    'rol': {'id_rol': 2, 'nombre_rol': 'asesor'},
  };
  String signedFixture(DateTime issued, {int seconds = 90, int version = 1, String? sid, String? jti}) {
    final iat = issued.millisecondsSinceEpoch ~/ 1000;
    return 'a.${base64Url.encode(utf8.encode(jsonEncode({
      'id_usuario': 1, 'id_rol': 2, 'nombre_rol': 'asesor',
      'token_version': version, 'iat': iat, 'exp': iat + seconds,
      if (sid != null) 'sid': sid, if (jti != null) 'jti': jti,
    })))}.b';
  }

  final sidA = List.filled(64, 'a').join();
  final sidB = List.filled(64, 'b').join();
  final jtiA = List.filled(64, 'c').join();
  final jtiB = List.filled(64, 'd').join();
  final tabClock = DateTime.utc(2026, 1, 1);
  final oldTabToken = signedFixture(tabClock, sid: sidA, jti: jtiA);
  final renewedTabToken = signedFixture(tabClock.add(const Duration(seconds: 1)), sid: sidA, jti: jtiB);
  final differentTabToken = signedFixture(tabClock, sid: sidB, jti: jtiB);

  testWidgets('MFA: QR de configuracion se dibuja localmente', (tester) async {
    const uri = 'otpauth://totp/Finanzas%20Verdes:demo%40example.invalid?secret=JBSWY3DPEHPK3PXP&issuer=Finanzas%20Verdes&algorithm=SHA1&digits=6&period=30';
    await tester.pumpWidget(const MaterialApp(home: Center(child: SizedBox.square(dimension: 240,
      child: CustomPaint(painter: MfaQrPainter(uri))))));
    expect(tester.takeException(), isNull);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is MfaQrPainter), findsOneWidget);
  });
  test('MFA: renovacion solicita codigo y conserva el gate hasta validar ambos factores', () async {
    var calls = 0;
    final bodies = <Map<String, dynamic>>[];
    final user = {...realUser, 'mfa_enabled': true};
    final session = SessionManager(clock: () => tabClock, persistToken: (_) async {},
      loginUri: () => Uri.parse('http://localhost:4000/api/login/login'),
      transport: () => MockClient((r) async {
        bodies.add(Map<String, dynamic>.from(jsonDecode(r.body) as Map));
        calls++;
        if (calls == 1) return Response('{"code":"MFA_REQUIRED"}', 428);
        if (calls == 2) return Response('{"code":"MFA_INVALID"}', 401);
        return Response(jsonEncode({'user': user, 'token': renewedTabToken}), 200);
      }));
    session.start(user, oldTabToken);
    addTearDown(() { session.end(); session.dispose(); });
    session.lock();
    expect(session.mfaRequired, true);
    final pending = session.authorize(oldTabToken);
    expect(await session.reauthenticate('fixture'), false);
    expect(session.locked, true);
    expect(bodies[0].containsKey('mfa_code'), false);
    expect(await session.reauthenticate('fixture', mfaCode: '123456'), false);
    expect(session.locked, true);
    expect(session.token, oldTabToken);
    expect(await session.reauthenticate('fixture', mfaCode: '654321'), true);
    expect(await pending, renewedTabToken);
    expect(bodies[2]['mfa_code'], '654321');
    expect(session.locked, false);
  });
  test('MFA: operacion de seguridad vencida nunca se reenvia automaticamente', () async {
    final session = SessionManager(clock: () => tabClock);
    session.start(realUser, oldTabToken);
    addTearDown(() { session.end(); session.dispose(); });
    int sent = 0;
    final c = SessionHttpClient(session: session, isApi: (_) => true,
      transport: () => MockClient((_) async { sent++; return Response('{"code":"AUTH_TOKEN_EXPIRED"}', 401); }));
    addTearDown(c.close);
    final r = Request('POST', Uri.parse('http://localhost:4000/api/login/mfa/confirm'))
      ..headers['Authorization'] = 'Bearer $oldTabToken'..body = '{}';
    await expectLater(c.send(r), throwsA(isA<SessionFailure>()));
    expect(sent, 1);
    expect(session.locked, true);
  });
  test('MFA: indicador de segundo factor no altera identidad para recuperar borradores', () {
    final previous = SessionIdentity.parse(oldTabToken, realUser)!;
    final next = SessionIdentity.parse(renewedTabToken, {...realUser, 'mfa_enabled': true})!;
    expect(previous.mfaEnabled, false);
    expect(next.mfaEnabled, true);
    expect(previous.sameAccount(next), true);
  });

  test('Pestañas: marcador no autorizante distingue renovacion, otra sesion y cierre', () {
    final marker = sessionTabMarker(oldTabToken)!;
    expect(marker, '$sidA:$jtiA');
    expect(marker, isNot(oldTabToken));
    expect(sessionMarkerMatches(null, oldTabToken), true); // pre-patch session
    expect(sessionMarkerMatches(marker, oldTabToken), true);
    expect(sessionMarkerMatches(marker, renewedTabToken), false);
    expect(sessionMarkerMatches(marker, differentTabToken), false);
    expect(sessionMarkerMatches(closedSessionMarker, oldTabToken), false);
    expect(sessionMarkerMatches(closedSessionMarker, null), true);
    expect(sessionTabMarker('invalid'), isNull);
  });

  test('Pestañas: una sesion sustituida no envia, no revoca y no borra el marcador nuevo', () async {
    final tabs = _MemoryTabs();
    final session = SessionManager(tabs: tabs, clock: () => tabClock);
    int sent = 0, loggedOut = 0, staleExits = 0;
    session.onLogout = () => loggedOut++;
    session.onStaleExit = () => staleExits++;
    session.publishTabToken(oldTabToken);
    session.start(realUser, oldTabToken);
    addTearDown(() { session.end(); session.dispose(); });
    final client = SessionHttpClient(session: session, isApi: (_) => true,
      transport: () => MockClient((_) async { sent++; return Response('{}', 200); }));
    addTearDown(client.close);
    tabs.marker = sessionTabMarker(differentTabToken);
    await expectLater(client.send(Request('PATCH', url)..headers['Authorization'] = 'Bearer $oldTabToken'), throwsA(isA<SessionFailure>()));
    expect(sent, 0);
    expect(session.locked, true);
    expect(session.browserSessionChanged, true);
    expect(await session.reauthenticate('fixture'), false);
    session.invalidate();
    expect(loggedOut, 0);
    session.leaveStaleTab();
    expect(staleExits, 1);
    expect(tabs.marker, sessionTabMarker(differentTabToken));
  });

  test('Pestañas: cambio durante la espera cancela operaciones pendientes sin reintento', () async {
    final tabs = _MemoryTabs();
    final session = SessionManager(tabs: tabs, clock: () => tabClock);
    session.publishTabToken(oldTabToken);
    session.start(realUser, oldTabToken);
    addTearDown(() { session.end(); session.dispose(); });
    session.lock();
    final pending = expectLater(session.authorize(oldTabToken), throwsA(isA<SessionFailure>()));
    tabs.marker = sessionTabMarker(renewedTabToken);
    session.tick();
    await pending;
    expect(session.browserSessionChanged, true);
    expect(session.token, oldTabToken);
  });

  test('Pestañas: cookie sustituida bloquea sin invalidar otra sesion ni repetir la solicitud', () async {
    final session = SessionManager(clock: () => tabClock);
    session.start(realUser, oldTabToken);
    addTearDown(() { session.end(); session.dispose(); });
    int sent = 0, loggedOut = 0;
    session.onLogout = () => loggedOut++;
    final client = SessionHttpClient(session: session, isApi: (_) => true,
      transport: () => MockClient((_) async { sent++; return Response('{"code":"AUTH_WEB_SESSION_CHANGED"}', 401); }));
    addTearDown(client.close);
    await expectLater(client.send(Request('PATCH', url)..headers['Authorization'] = 'Bearer $oldTabToken'), throwsA(isA<SessionFailure>()));
    expect(sent, 1);
    expect(loggedOut, 0);
    expect(session.browserSessionChanged, true);
    expect(session.token, oldTabToken);
  });

  test('Pestañas: renovacion de misma sesion publica marcador y conserva el gate local', () async {
    final tabs = _MemoryTabs();
    final session = SessionManager(tabs: tabs, clock: () => tabClock,
      persistToken: (_) async {}, loginUri: () => Uri.parse('http://localhost:4000/api/login/login'),
      transport: () => MockClient((_) async => Response(jsonEncode({'user':realUser,'token':renewedTabToken}),200)));
    session.publishTabToken(oldTabToken);
    session.start(realUser, oldTabToken);
    addTearDown(() { session.end(); session.dispose(); });
    session.lock();
    final pending = session.authorize(oldTabToken);
    expect(await session.reauthenticate('fixture'), true);
    expect(await pending, renewedTabToken);
    expect(tabs.marker, sessionTabMarker(renewedTabToken));
    expect(session.browserSessionChanged, false);
  });

  test('Pestañas: renovacion no acepta otro SID aunque coincida la cuenta', () async {
    final session = SessionManager(clock: () => tabClock, persistToken: (_) async {},
      loginUri: () => Uri.parse('http://localhost:4000/api/login/login'),
      transport: () => MockClient((_) async => Response(jsonEncode({'user':realUser,'token':differentTabToken}),200)));
    session.start(realUser, oldTabToken);
    addTearDown(() { session.end(); session.dispose(); });
    session.lock();
    expect(await session.reauthenticate('fixture'), false);
    expect(session.active, false);
  });

  test('Pestañas: cambio de contraseña vencido no espera renovacion dentro del bloqueo', () async {
    var now = tabClock;
    final session = SessionManager(clock: () => now, tabs: _MemoryTabs());
    session.publishTabToken(oldTabToken);
    session.start(realUser, oldTabToken);
    addTearDown(() { session.end(); session.dispose(); });
    now = now.add(const Duration(seconds: 91));
    int sent = 0;
    final client = SessionHttpClient(session: session, isApi: (_) => true,
      transport: () => MockClient((_) async { sent++; return Response('{}', 200); }));
    addTearDown(client.close);
    await expectLater(session.authTransition(() => client.send(Request('PUT', Uri.parse('http://localhost:4000/api/user/me/password'))
      ..headers['Authorization'] = 'Bearer $oldTabToken')), throwsA(isA<SessionFailure>()));
    expect(sent, 0);
    expect(session.locked, true);
  });

  test('Pestañas: Web Locks mantiene exclusion durante la operacion asincrona', () async {
    final first = createSessionTabs(), second = createSessionTabs();
    if (!kIsWeb) { expect(first.enabled, false); return; }
    expect(first.enabled, true);
    final entered = Completer<void>(), release = Completer<void>();
    final pending = first.exclusive(() async { entered.complete(); await release.future; return 42; });
    await entered.future;
    try {
      await expectLater(second.exclusive(() async => 7), throwsA(isA<SessionTabsBusy>()));
    } finally { release.complete(); }
    expect(await pending, 42);
    expect(await second.exclusive(() async => 8), 8);
  });

  testWidgets('Pestañas: aviso de sesion sustituida conserva el formulario hasta salida expresa', (tester) async {
    final session = SessionManager(clock: () => tabClock, tabs: _MemoryTabs());
    session.publishTabToken(oldTabToken);
    session.start(realUser, oldTabToken);
    final field = TextEditingController();
    addTearDown(() { session.end(); session.dispose(); field.dispose(); });
    await tester.pumpWidget(GetMaterialApp(builder: (_,child) => SessionShield(session:session,child:child!),
      home: Scaffold(body: TextField(key: const ValueKey('pendingTab'),controller:field))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('pendingTab')), 'Dato ficticio pendiente');
    session.holdBrowserSession();
    await tester.pumpAndSettle();
    expect(find.text('La sesión de esta pestaña cambió'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Contraseña'), findsNothing);
    expect(field.text, 'Dato ficticio pendiente');
    await tester.tap(find.text('Salir de esta vista'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar salida de esta vista'), findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(session.locked, true);
    expect(field.text, 'Dato ficticio pendiente');
    await tester.pumpWidget(const SizedBox.shrink());
    session.end();
  });

  testWidgets('GetMaterialApp: aviso, expiracion, clave y formulario vivo', (tester) async {
    var now = DateTime.utc(2026, 1, 1);
    final original = signedFixture(now);
    String? persisted;
    int logins = 0;
    final loginEmails = <Object?>[];
    final loginTokens = <String?>[];
    final session = SessionManager(
      clock: () => now,
      loginUri: () => Uri.parse('http://localhost:4000/api/login/login'),
      persistToken: (t) async { persisted = t; },
      transport: () => MockClient((r) async {
        logins++;
        final credentials = jsonDecode(r.body) as Map;
        loginEmails.add(credentials['email']);
        loginTokens.add(r.headers['authorization']);
        if (credentials['password'] != 'clave-de-prueba') return Response('{}',401);
        return Response(jsonEncode({'user':realUser,'token':signedFixture(now),'must_change_password':false}),200);
      }),
    );
    final draftField = TextEditingController();
    addTearDown(() { session.end(); session.dispose(); draftField.dispose(); });
    session.start(realUser, original);
    await tester.pumpWidget(GetMaterialApp(
      builder: (_, child) => SessionShield(session: session, child: child!),
      home: Scaffold(body: TextField(key: const ValueKey('empresa'),controller: draftField)),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('empresa')), 'Aroma Andino');
    now = now.add(const Duration(seconds: 61));
    session.tick();
    await tester.pump();
    expect(find.text('Tu sesión está próxima a vencer.'), findsOneWidget);
    now = now.add(const Duration(seconds: 30));
    session.tick();
    await tester.pumpAndSettle();
    expect(find.text('Tu sesión ha expirado'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(draftField.text, 'Aroma Andino');
    final passwordField = find.widgetWithText(TextField, 'Contraseña');
    expect(passwordField, findsOneWidget);
    expect(Overlay.maybeOf(tester.element(passwordField)), isNotNull);
    // A real pending mutation is waiting on the real SessionManager gate.
    final sent = <String?>[];
    final sentBodies = <String>[];
    final c = SessionHttpClient(session:session,isApi:(_)=>true,
      transport:()=>MockClient((r) async {
        sent.add(r.headers['authorization']);
        sentBodies.add(r.body);
        return Response('{}',200);
      }));
    addTearDown(c.close);
    final pending = c.send(Request('PATCH',url)
      ..headers['Authorization']='Bearer $original'
      ..headers['Content-Type']='application/json'
      ..body='{"cantidad_empleados":6,"revision_empresa":"42"}');
    await tester.pump();
    expect(sent,isEmpty);
    await tester.enterText(passwordField, 'incorrecta');
    await tester.tap(find.text('Validar y continuar'));
    await tester.pumpAndSettle();
    expect(session.locked,true);
    expect(find.textContaining('No se pudo validar tu identidad'), findsOneWidget);
    expect(sent,isEmpty);
    expect(draftField.text,'Aroma Andino');
    await tester.enterText(passwordField, 'clave-de-prueba');
    await tester.tap(find.text('Validar y continuar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
    expect(session.locked,false);
    expect(persisted,signedFixture(now));
    final saved = await pending;
    expect(saved.statusCode,200);
    expect(sent,['Bearer $persisted']);
    expect(sentBodies,['{"cantidad_empleados":6,"revision_empresa":"42"}']);
    expect(logins,2);
    expect(loginEmails,[realUser['email'],realUser['email']]);
    expect(loginTokens,['Bearer $original','Bearer $original']);
    expect(draftField.text,'Aroma Andino');
    expect(find.byKey(const ValueKey('empresa')),findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    session.end();
  });

  testWidgets('Tiempo de espera agotado: no se envia ni se reintenta al renovar despues', (tester) async {
    var now = DateTime.utc(2026,1,1);
    final old = signedFixture(now);
    final session = SessionManager(clock:()=>now,
      reauthenticationWait:const Duration(seconds:2),
      persistToken: (_) async {},
      loginUri:()=>Uri.parse('http://localhost:4000/api/login/login'),
      transport:()=>MockClient((_) async=>Response(jsonEncode({'user':realUser,'token':signedFixture(now),'must_change_password':false}),200)));
    addTearDown(() { session.end(); session.dispose(); });
    session.start(realUser,old);
    now=now.add(const Duration(seconds:91));
    session.tick();
    int sent=0;
    final c=SessionHttpClient(session:session,isApi:(_)=>true,transport:()=>MockClient((_) async {sent++;return Response('{}',200);}));
    addTearDown(c.close);
    final pending=c.send(Request('PATCH',url)..headers['Authorization']='Bearer $old'..body='{}');
    final expectation=expectLater(pending,throwsA(isA<SessionFailure>()));
    await tester.pump();
    await tester.pump(const Duration(seconds:3));
    await expectation;
    expect(sent,0);
    expect(session.locked,true);
    expect(session.error,contains('Se agotó'));
    expect(await session.reauthenticate('clave-de-prueba'),true);
    await tester.pump();
    expect(sent,0);
    expect(session.locked,false);
    expect((await c.send(Request('PATCH',url)..headers['Authorization']='Bearer ${session.token}'..body='{}')).statusCode,200);
    expect(sent,1);
    session.end();
  });

  testWidgets('El transporte sin respuesta termina sin reintento', (tester) async {
    final session=TestSession();
    int requests=0;
    final never=Completer<Response>();
    final c=SessionHttpClient(session:session,isApi:(_)=>true,timeout:const Duration(seconds:2),transport:()=>MockClient((_) {requests++;return never.future;}));
    final result=expectLater(c.send(mutation()),throwsA(isA<SessionFailure>()));
    await tester.pump();
    await tester.pump(const Duration(seconds:3));
    await result;
    expect(requests,1);
    expect(session.renewals,0);
    never.complete(Response('{}',200));
    await tester.pump();
    c.close();
  });
  test('Borradores: CAS rechaza escritura y borrado con versión antigua', () async {
    if (!kIsWeb) { expect(DraftCipher.supported, false); return; }
    expect(DraftCipher.supported, true);
    final slot = 'FV_TEST_CAS_${DateTime.now().microsecondsSinceEpoch}';
    Future<DraftCommit> put(String? old, String? next, {bool allowed = true}) =>
        DraftCipher.commit(slot, old, next, canCommit: () => allowed);
    try {
      expect(await put(null, 'primero'), DraftCommit.applied);
      expect(await put(null, 'segundo'), DraftCommit.conflict);
      expect(await put(null, null), DraftCommit.conflict);
      expect(await put('primero', 'cancelado', allowed: false), DraftCommit.cancelled);
      expect(DraftCipher.read(slot), 'primero');
      expect(await put('primero', 'segundo'), DraftCommit.applied);
      expect(await put('primero', null), DraftCommit.conflict);
      expect(DraftCipher.read(slot), 'segundo');
    } finally {
      await put(DraftCipher.read(slot), null);
    }
  });
  test('Borradores: dos escrituras simultáneas no pierden cambios', () async {
    if (!kIsWeb) { expect(DraftCipher.supported, false); return; }
    expect(DraftCipher.supported, true);
    final slot = 'FV_TEST_RACE_${DateTime.now().microsecondsSinceEpoch}';
    try {
      final results = await Future.wait([
        DraftCipher.commit(slot, null, 'A', canCommit: () => true),
        DraftCipher.commit(slot, null, 'B', canCommit: () => true),
      ]);
      expect(results.where((x) => x == DraftCommit.applied).length, 1);
      final winner = results.first == DraftCommit.applied ? 'A' : 'B';
      expect(DraftCipher.read(slot), winner);
      expect(await DraftCipher.commit(slot, null, null, canCommit: () => true), DraftCommit.conflict);
      expect(DraftCipher.read(slot), winner);
    } finally {
      await DraftCipher.commit(slot, DraftCipher.read(slot), null, canCommit: () => true);
    }
  });
  test('Borradores: AES-GCM v1 conserva formato y autentica fecha y ámbito', () async {
    if (!kIsWeb) { expect(DraftCipher.supported, false); return; }
    expect(DraftCipher.supported, true);
    final cipher = await DraftCipher.create(base64Encode(List<int>.filled(32, 7)));
    const at = 1800000000000;
    const scope = 'FV_TEST_SCOPE';
    final envelope = await cipher.encrypt('datos ficticios', scope, at);
    const previous = '{"v":1,"at":1800000000000,"iv":"BQUFBQUFBQUFBQUF","ciphertext":"gJ71WrD5EEHAFjME4B/g2yVqqnsBzkQChIeXzHeTIn4B"}';
    expect(await cipher.decrypt(previous, scope, at - 1, at), 'borrador anterior');
    final original = jsonDecode(envelope) as Map;
    expect(original['v'], 1);
    expect(await cipher.decrypt(envelope, scope, at - 1, at), 'datos ficticios');
    await expectLater(cipher.decrypt(envelope, scope, at, at + 1), throwsA(isA<DraftExpired>()));
    await expectLater(cipher.decrypt(envelope, 'otro', at, at), throwsA(anything));
    final changed = jsonEncode({...original, 'at': at - 1});
    await expectLater(cipher.decrypt(changed, scope, at, at), throwsA(isNot(isA<DraftExpired>())));
    await expectLater(cipher.decrypt(envelope, scope, at - 100000, at - 60001), throwsA(anything));
    expect(() => jsonDecode(envelope), returnsNormally);
  });
}
