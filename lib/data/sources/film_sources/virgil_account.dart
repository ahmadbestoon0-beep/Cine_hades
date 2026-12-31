import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'film_sources.dart';
import 'source_settings.dart';
import 'virgil.dart';

/// Your Virgil Search account on this device: the session its sign-in came back with, in
/// the system keychain (never in plain settings, never synced to your Cinehades account),
/// and what follows from having one: the Virgil source can be asked. The password used to
/// sign in is not kept anywhere — only the session it earned is.
class Virgil {
  static const _storage = FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false));
  static const _key = 'virgil.cookie';

  static FilmSource get source => filmSources.firstWhere((s) => s.id == 'virgil');

  /// A session is saved on this device.
  static final signedIn = ValueNotifier<bool>(false);

  /// Reads the saved session as the app starts.
  static Future<void> initialize() async {
    try {
      final v = await _storage.read(key: _key);
      if (v != null && v.isNotEmpty) virgilCookie = v;
    } catch (_) {}
    signedIn.value = virgilReady();
  }

  /// Signs in with [user] and [pass]. A session Virgil accepts is kept, and the Virgil
  /// source is switched on and moved to the top of your sources. False when Virgil doesn't
  /// take the sign-in (nothing changes then); throws when Virgil can't be reached.
  static Future<bool> signIn(String user, String pass) async {
    final cookie = await virgilSignIn(user.trim(), pass);
    if (cookie == null || cookie.isEmpty) return false;
    virgilCookie = cookie;
    virgilForgetR();
    try {
      await _storage.write(key: _key, value: cookie);
    } catch (_) {}
    signedIn.value = true;
    final s = source;
    setFilmSourceOn(s, true);
    setFilmSourceOrder([s, for (final x in orderedFilmSources()) if (x != s) x]);
    return true;
  }

  /// Whether the saved session still signs its owner in, for Settings. Throws when Virgil
  /// can't be reached.
  static Future<bool> check() async {
    final c = virgilCookie;
    if (c == null || c.isEmpty) return false;
    return virgilCheck(c);
  }

  /// Forgets the saved session. The source stays where you put it, and is skipped.
  static Future<void> signOut() async {
    virgilCookie = null;
    virgilForgetR();
    signedIn.value = false;
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}
