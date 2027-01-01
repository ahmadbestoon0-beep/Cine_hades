import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../net.dart' show netClient;
import 'tmdb.dart' show Media, Tmdb;

/// The IMDb rating beside TMDB's, fetched once per title and kept on the device: the
/// star people actually look a title up by. A title's IMDb id comes from TMDB's
/// external ids (or the addon id, when that already is one); the score itself from
/// the title's IMDb page, read out of its structured data. Whatever fails leaves
/// TMDB's number standing — a rating is decoration, never a reason to blank a card.
class ImdbRatings {
  ImdbRatings._();

  /// Bumped whenever a rating lands, so the rows showing ratings rebuild.
  static final tick = ValueNotifier<int>(0);

  static final _imdbIdByKey = <String, String?>{};
  static final _ratingByImdb = <String, double>{};
  static final _pending = <String>{};
  static final _failedAt = <String, DateTime>{};
  static SharedPreferences? _prefs;
  static bool _loaded = false;

  /// The title's IMDb id, when known without asking anybody.
  static String? imdbIdOf(Media m) {
    final addon = m.addonId;
    if (addon != null && addon.startsWith('tt')) return addon;
    return _imdbIdByKey[m.key];
  }

  /// The fetched IMDb rating, or null while it is still on its way (or unreachable).
  static double? ratingOf(Media m) {
    final id = imdbIdOf(m);
    return id == null ? null : _ratingByImdb[id];
  }

  /// What a rating should show: IMDb's when it has landed, TMDB's until then, and
  /// null when the title has no rating at all.
  static double? showOf(Media m) {
    final imdb = ratingOf(m);
    if (imdb != null) return imdb;
    return m.rating > 0 ? m.rating : null;
  }

  /// `★ 8.7` for the one-line metas: IMDb's number when it has landed, TMDB's until
  /// then, null when there is no rating to show.
  static String? starLabel(Media m) {
    final v = showOf(m);
    return v == null ? null : '★ ${v.toStringAsFixed(1)}';
  }

  /// Start fetching [m]'s IMDb rating when it is not known yet. Cheap to call from a
  /// build: repeats, parallel asks and fresh failures do nothing.
  static void warm(Media m) {
    if (m.anime) return; // an AniList title's score is its own; it has no IMDb twin here
    final key = m.key;
    if (_pending.contains(key) || ratingOf(m) != null) return;
    final addon = m.addonId;
    if (addon != null && addon.startsWith('tt')) {
      // the id is in hand; only the score is outstanding
    } else {
      if (!m.tmdbKnown) return;
      if (_imdbIdByKey.containsKey(key) && _imdbIdByKey[key] == null) return; // asked TMDB: no IMDb id
    }
    final failed = _failedAt[key];
    if (failed != null && DateTime.now().difference(failed) < const Duration(minutes: 10)) return;
    _pending.add(key);
    unawaited(_resolve(m, key));
  }

  static Future<void> _resolve(Media m, String key) async {
    try {
      await _ensureLoaded();
      var id = imdbIdOf(m);
      if (id == null && !_imdbIdByKey.containsKey(key)) {
        try {
          final ext = await Tmdb.get('/${m.isTv ? 'tv' : 'movie'}/${m.id}/external_ids');
          final v = ext['imdb_id'];
          id = v is String && v.startsWith('tt') ? v : null;
        } catch (_) {}
        _imdbIdByKey[key] = id;
        _saveIds();
      }
      if (id == null) return;
      if (_ratingByImdb.containsKey(id)) return;
      final rating = await _fetch(id);
      if (rating == null) {
        _failedAt[key] = DateTime.now();
        return;
      }
      _ratingByImdb[id] = rating;
      while (_ratingByImdb.length > 800) {
        _ratingByImdb.remove(_ratingByImdb.keys.first);
      }
      tick.value++;
      _saveRatings();
    } catch (_) {
      _failedAt[key] = DateTime.now();
    } finally {
      _pending.remove(key);
    }
  }

  static Future<double?> _fetch(String imdbId) async {
    try {
      final res = await netClient
          .get(
            Uri.parse('https://www.imdb.com/title/$imdbId/'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
              'Accept-Language': 'en-US,en;q=0.9',
              'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      return parseImdbRating(res.body);
    } catch (_) {
      return null;
    }
  }

  /// The score out of a title page's structured data: the aggregate rating first,
  /// then the page's own rating value. Null when the page carries neither.
  static double? parseImdbRating(String html) {
    final patterns = [
      RegExp(r'"aggregateRating"\s*:\s*\{[^}]*?"ratingValue"\s*:\s*"?(\d+(?:\.\d+)?)'),
      RegExp(r'itemprop="ratingValue"[^>]*>([\d.]+)<'),
      RegExp(r'"ratingValue"\s*:\s*"?(\d+(?:\.\d+)?)'),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(html);
      if (m == null) continue;
      final v = double.tryParse(m.group(1)!);
      if (v != null && v > 0 && v <= 10) return v;
    }
    return null;
  }

  static Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final ids = _prefs!.getString('imdb.ids.v1');
      if (ids != null) {
        final j = json.decode(ids);
        if (j is Map) {
          j.forEach((k, v) => _imdbIdByKey['$k'] = v is String ? v : null);
        }
      }
      final ratings = _prefs!.getString('imdb.ratings.v1');
      if (ratings != null) {
        final j = json.decode(ratings);
        if (j is Map) {
          j.forEach((k, v) {
            if (v is num) _ratingByImdb['$k'] = v.toDouble();
          });
        }
      }
    } catch (_) {}
  }

  static void _saveIds() {
    try {
      _prefs?.setString('imdb.ids.v1', json.encode(_imdbIdByKey));
    } catch (_) {}
  }

  static void _saveRatings() {
    try {
      _prefs?.setString('imdb.ratings.v1', json.encode(_ratingByImdb));
    } catch (_) {}
  }
}
