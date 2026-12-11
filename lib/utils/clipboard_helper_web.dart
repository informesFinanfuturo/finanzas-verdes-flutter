import 'package:web/web.dart' as web;

Future<bool> copyTextWebFallback(String text, {bool onlyWhenInsecure = false}) async {
  try {
    if (onlyWhenInsecure && web.window.isSecureContext) {
      return false;
    }
    final body = web.document.body;
    if (body == null) return false;
    final textarea = web.document.createElement('textarea') as web.HTMLTextAreaElement;
    textarea.value = text;
    textarea.setAttribute('readonly', '');
    textarea.style.position = 'fixed';
    textarea.style.top = '-9999px';
    textarea.style.left = '-9999px';
    body.appendChild(textarea);
    textarea.focus();
    textarea.select();
    final copied = web.document.execCommand('copy');
    textarea.remove();
    return copied;
  } catch (_) {
    return false;
  }
}
