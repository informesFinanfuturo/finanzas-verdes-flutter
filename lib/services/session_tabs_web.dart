import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;
import 'session_tabs.dart';

const _markerKey = 'FVE:auth:tab:v1';
const _lockKey = 'FVE:auth:transition:v1';
SessionTabs createSessionTabs() => BrowserSessionTabs();

class BrowserSessionTabs implements SessionTabs {
  @override
  bool get enabled {
    try { return web.window.isSecureContext && web.window.navigator.hasProperty('locks'.toJS).toDart; }
    catch (_) { return false; }
  }
  @override
  String? readMarker() => web.window.localStorage.getItem(_markerKey);
  @override
  void writeMarker(String marker) => web.window.localStorage.setItem(_markerKey, marker);

  @override
  Future<T> exclusive<T>(Future<T> Function() operation) async {
    if (!enabled) return operation();
    final locks = web.window.navigator.getProperty<JSObject>('locks'.toJS);
    final options = JSObject();
    options.setProperty('mode'.toJS, 'exclusive'.toJS);
    options.setProperty('ifAvailable'.toJS, true.toJS);
    var granted = false;
    late T result;
    Object? failure;
    StackTrace? stack;
    Future<JSAny?> run(JSAny? lock) async {
      if (lock == null) return false.toJS;
      granted = true;
      try { result = await operation(); }
      catch (e, trace) { failure = e; stack = trace; }
      return true.toJS;
    }
    JSPromise<JSAny?> callback(JSAny? lock) => run(lock).toJS;
    // The lock lasts for the whole network-and-storage transition, not only
    // for the call that starts it. Busy requests are rejected, never queued.
    await locks.callMethod<JSPromise<JSAny?>>('request'.toJS, _lockKey.toJS, options, callback.toJS).toDart;
    if (!granted) throw const SessionTabsBusy();
    if (failure != null) Error.throwWithStackTrace(failure!, stack!);
    return result;
  }
}
