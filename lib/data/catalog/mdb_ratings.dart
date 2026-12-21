import 'dart:convert';

import 'package:http/http.dart' as http;

import 'tmdb.dart';

/// IMDb, Rotten Tomatoes and Letterboxd scores for a title, from MDBList (free key).
/// Returns e.g. {'imdb': '8.1', 'tomatoes': '92%', 'letterboxd': '4.0'}; empty when there
/// is no key, no match or no network.
class MdbRatings {
  static const _apiKey = 'pxjyp1yvu39u48h2mbm0iyry8';

  static final _cache = <String, Future<Map<String, String>>>{};

  static Future<Map<String, String>> of(Media m) {
    final k = m.key;
    return _cache.putIfAbsent(k, () async {
      final r = await _load(m);
      if (r.isEmpty) _cache.remove(k); // try again next time (bad key, offline...)
      return r;
    });
  }

  static Future<Map<String, String>> _load(Media m) async {
    final kind = m.isTv ? 'show' : 'movie';
    final imdb = m.addonId ?? '';
    final String path;
    if (imdb.startsWith('tt')) {
      path = 'imdb/$kind/$imdb';
    } else if (m.id > 0) {
      path = 'tmdb/$kind/${m.id}';
    } else {
      return {};
    }
    try {
      final res = await http.get(Uri.parse('https://api.mdblist.com/$path?apikey=$_apiKey')).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return {};
      final ratings = (jsonDecode(res.body) as Map)['ratings'];
      if (ratings is! List) return {};
      final out = <String, String>{};
      for (final r in ratings) {
        if (r is! Map) continue;
        final source = '${r['source']}';
        final value = (r['value'] as num?)?.toDouble();
        final score = (r['score'] as num?)?.toDouble();
        switch (source) {
          case 'imdb':
            if (value != null && value > 0) out['imdb'] = value.toStringAsFixed(1);
          case 'tomatoes':
            final v = value ?? score;
            if (v != null && v > 0) out['tomatoes'] = '${v.round()}%';
          case 'letterboxd':
            if (value != null && value > 0) {
              // (Letterboxd is out of 5; if the API hands it out of 100, scale it)
              out['letterboxd'] = (value > 5 ? value / 20 : value).toStringAsFixed(1);
            }
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }
}
