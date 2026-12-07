import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'draft_commit.dart';

/// AES-GCM through Web Crypto, not a custom cipher. No key is persisted.
class DraftCipher {
  final web.CryptoKey _key;
  DraftCipher._(this._key);
  static bool get supported {
    try { return web.window.isSecureContext && web.window.navigator.hasProperty('locks'.toJS).toDart; } catch (_) { return false; }
  }
  static Future<DraftCipher> create(String encoded) async {
    if (!supported) throw StateError('Contexto no seguro');
    final bytes = base64Decode(encoded);
    if (bytes.length != 32) throw StateError('Clave no válida');
    final key = await web.window.crypto.subtle.importKey('raw',
      bytes.toJS, 'AES-GCM'.toJS, false, ['encrypt'.toJS,'decrypt'.toJS].toJS).toDart;
    return DraftCipher._(key);
  }
  static String? read(String name) => web.window.localStorage.getItem(name);
  // All updated tabs cooperate using the same Web Locks name per slot.
  // No cryptography or network I/O takes place inside the critical section.
  // ifAvailable avoids indefinitely waiting on a suspended browser tab.
  static Future<DraftCommit> commit(String name, String? expected,
      String? replacement, {required bool Function() canCommit}) async {
    if (!supported) throw StateError('Bloqueo local no disponible');
    final locks = web.window.navigator.getProperty<JSObject>('locks'.toJS);
    final options = JSObject();
    options.setProperty('mode'.toJS, 'exclusive'.toJS);
    options.setProperty('ifAvailable'.toJS, true.toJS);
    var result = DraftCommit.cancelled;
    var accepting = true;
    JSBoolean granted(JSAny? lock) {
      if (!accepting || !canCommit()) return false.toJS;
      if (lock == null) {
        result = DraftCommit.busy;
        return false.toJS;
      }
      final store = web.window.localStorage;
      if (store.getItem(name) != expected) {
        result = DraftCommit.conflict;
        return false.toJS;
      }
      if (replacement == null) {
        store.removeItem(name);
      } else {
        if (replacement.length > maxDraftEnvelopeChars) {
          throw StateError('Borrador demasiado extenso');
        }
        store.setItem(name, replacement);
      }
      result = DraftCommit.applied;
      return true.toJS;
    }
    try {
      await locks.callMethod<JSPromise<JSAny?>>('request'.toJS,
          ('FVE:draft:lock:v1:$name').toJS, options, granted.toJS)
          .toDart.timeout(const Duration(seconds: 5));
      return result;
    } finally {
      // A delayed callback must not write after a timeout or disposal.
      accepting = false;
    }
  }
  JSObject _algorithm(Uint8List iv, String scope, int timestamp) {
    // AAD authenticates the storage slot and creation time as well as the data.
    final params=JSObject();
    params.setProperty('name'.toJS,'AES-GCM'.toJS);
    params.setProperty('iv'.toJS,iv.toJS);
    params.setProperty('additionalData'.toJS,Uint8List.fromList(utf8.encode('$scope|$timestamp')).toJS);
    params.setProperty('tagLength'.toJS,(128).toJS);
    return params;
  }
  Future<String> encrypt(String value, String scope, int timestamp) async {
    final random = Random.secure();
    final iv=Uint8List.fromList(List<int>.generate(12,(_)=>random.nextInt(256)));
    final input=Uint8List.fromList(utf8.encode(value));
    final encrypted=await web.window.crypto.subtle.encrypt(_algorithm(iv,scope,timestamp),_key,input.toJS).toDart;
    final bytes=(encrypted as JSArrayBuffer).toDart.asUint8List();
    final envelope = jsonEncode({'v':1,'at':timestamp,'iv':base64Encode(iv),'ciphertext':base64Encode(bytes)});
    if (envelope.length > maxDraftEnvelopeChars) throw StateError('Borrador demasiado extenso');
    return envelope;
  }
  Future<String> decrypt(String value, String scope, int cutoff, int serverNow) async {
    if (value.length > maxDraftEnvelopeChars) throw StateError('Borrador demasiado extenso');
    final data=jsonDecode(value) as Map;
    final at=data['at'];
    if (data['v']!=1 || at is! int || at<=0 || at>serverNow+60000) throw StateError('Borrador no válido');
    final iv=base64Decode(data['iv'] as String);
    if (iv.length!=12) throw StateError('Borrador no válido');
    final encrypted=base64Decode(data['ciphertext'] as String);
    if (encrypted.length < 16) throw StateError('Borrador no válido');
    final clear=await web.window.crypto.subtle.decrypt(_algorithm(iv,scope,at),_key,encrypted.toJS).toDart;
    // Expiry is checked after authenticating the timestamp (AAD), so an
    // altered timestamp cannot cause automatic deletion of an older draft.
    if (at <= cutoff) throw const DraftExpired();
    return utf8.decode((clear as JSArrayBuffer).toDart.asUint8List());
  }
}
