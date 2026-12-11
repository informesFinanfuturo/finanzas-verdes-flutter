import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'clipboard_helper_stub.dart'
    if (dart.library.js_interop) 'clipboard_helper_web.dart';

/// Copia texto al portapapeles usando Clipboard.setData y respaldo DOM en HTTP web.
Future<bool> copyTextSafely(String text) async {
  if (kIsWeb) {
    final fallbackOk = await copyTextWebFallback(text, onlyWhenInsecure: true);
    if (fallbackOk) return true;
  }
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } catch (_) {
    return copyTextWebFallback(text);
  }
}
