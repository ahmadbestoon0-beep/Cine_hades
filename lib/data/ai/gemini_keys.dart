import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Your Gemini API keys for Cinehades Intelligence (Profile → Sources → Gemini keys),
/// kept in the system keychain like your TMDB key, never in plain settings and never
/// synced. Add as many as you like: every request goes out with the next key in the
/// round-robin and a refused or rate-limited key steps aside for the others, so the
/// pool's limits are the sum of all of them — one big effective quota.
abstract final class GeminiKeys {
  static const _storage = FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false));
  static const _key = 'gemini.keys';

  /// The keys saved on this device, in the order they were added.
  static final ValueNotifier<List<String>> keys = ValueNotifier(const []);

  static bool get hasKeys => keys.value.isNotEmpty;
  static int get count => keys.value.length;

  /// Reads the saved keys as the app starts.
  static Future<void> initialize() async {
    try {
      final v = await _storage.read(key: _key);
      if (v != null && v.isNotEmpty) {
        final list = (jsonDecode(v) as List).cast<String>();
        keys.value = [for (final k in list) if (k.isNotEmpty) k];
      }
    } catch (_) {}
  }

  /// A key as people paste it: lead-ins, quotes and spaces gone.
  static String tidy(String raw) => raw
      .trim()
      .replaceFirst(RegExp(r'^(authorization:\s*)?bearer\s+', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s'), '')
      .replaceAll('"', '')
      .replaceAll("'", '');

  static Future<void> _save() async {
    try {
      await _storage.write(key: _key, value: jsonEncode(keys.value));
    } catch (_) {}
  }

  /// Adds [raw] (tidied first); a key already here is ignored.
  static Future<void> add(String raw) async {
    final k = tidy(raw);
    if (k.isEmpty || keys.value.contains(k)) return;
    keys.value = [...keys.value, k];
    await _save();
  }

  static Future<void> remove(String key) async {
    keys.value = [for (final k in keys.value) if (k != key) k];
    await _save();
  }
}
