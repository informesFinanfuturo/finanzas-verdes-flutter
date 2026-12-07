// No plaintext persistence on platforms without the browser's Web Crypto API.
import 'draft_commit.dart';

class DraftCipher {
  static bool get supported => false;
  static Future<DraftCipher> create(String key) async => throw UnsupportedError('Borradores locales no disponibles');
  static String? read(String name) => null;
  static Future<DraftCommit> commit(String name, String? expected, String? replacement,
      {required bool Function() canCommit}) async => DraftCommit.cancelled;
  Future<String> encrypt(String value, String scope, int timestamp) async => throw UnsupportedError('Borradores locales no disponibles');
  Future<String> decrypt(String value, String scope, int cutoff, int serverNow) async => throw UnsupportedError('Borradores locales no disponibles');
}
