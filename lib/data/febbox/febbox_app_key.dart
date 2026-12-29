// A FebBox app key: the client id and secret from febbox.com/open/clients. FebBox's Open Platform
// takes those for an access token of its own (POST https://api.febbox.com/oauth/token), which is
// the way its own documentation gives for reading an account's files.
//
// The Feb tab signs in with the account's "ui" token (FebBox.signedIn, febbox_account.dart) and
// asks with that first; an app key is the second way in, for an account FebBox won't take the
// token from. It is kept in the system keychain, never in plain settings, never synced.

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract final class FebAppKey {
  static const _storage = FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false));
  static const _key = 'febbox.app';

  static (String, String)? _kept;
  static bool _looked = false;
  static Future<(String, String)?>? _pending;

  /// Whether a key is on this device (for the Feb tab to show its folders, or the sign-in panel).
  static final saved = ValueNotifier<bool>(false);

  /// The key's client id and secret, from the keychain the first time it is asked for (every
  /// caller waiting on the first read waits on the same one).
  static Future<(String, String)?> read() {
    if (_looked) return Future.value(_kept);
    return _pending ??= _readNow();
  }

  static Future<(String, String)?> _readNow() async {
    try {
      final raw = await _storage.read(key: _key);
      _kept = _split(raw);
    } catch (_) {
      _kept = null;
    }
    _looked = true;
    _pending = null;
    saved.value = _kept != null;
    return _kept;
  }

  /// Keeps [clientId] and [clientSecret]. An empty one takes the key away.
  static Future<void> save(String clientId, String clientSecret) async {
    final id = clientId.trim(), secret = clientSecret.trim();
    _kept = id.isEmpty || secret.isEmpty ? null : (id, secret);
    _looked = true;
    _pending = null;
    saved.value = _kept != null;
    try {
      if (_kept == null) {
        await _storage.delete(key: _key);
      } else {
        await _storage.write(key: _key, value: '$id:$secret');
      }
    } catch (_) {}
  }

  static Future<void> clear() => save('', '');

  static (String, String)? _split(String? raw) {
    if (raw == null) return null;
    final at = raw.indexOf(':');
    if (at <= 0 || at == raw.length - 1) return null;
    final id = raw.substring(0, at).trim(), secret = raw.substring(at + 1).trim();
    if (id.isEmpty || secret.isEmpty) return null;
    return (id, secret);
  }
}
