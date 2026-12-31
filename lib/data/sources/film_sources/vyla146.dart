// Film and TV sources added from the Vyla SDK refresh of 2026-12-29 (npm
// @vyla-entertainment/sdk 1.46.0, src/sources/*.js): each keeps its JS requests, headers and
// extraction. What the SDK had that is NOT here (yet): the ones whose token dance runs a
// WebAssembly module (vidapi, autoembed, watchly; vidsrcmov is ported in vidsrc.dart,
// which recovers its ChaCha20 key from the module instead of running it), the anime-only set, pengu
// (needs a manifest URL configured), lemovie (its segments are XOR-hidden; the relay does not
// unhide those), and the large obfuscated ones (arc018, vidora, levidia).

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:http/http.dart' as http;
import 'package:pointycastle/export.dart' as pc;

import '../../net.dart';
import 'common.dart';

/// Base64 the tolerant way (JS Buffer.from(x, 'base64') accepts -_ and missing padding).
List<int> _146b64(String s) {
  var t = s.replaceAll('-', '+').replaceAll('_', '/');
  while (t.length % 4 != 0) t += '=';
  return base64.decode(t);
}

/// A JS headers object (behaviorHints and friends) as Dart headers: string values only.
Map<String, String> _146headers(dynamic v) {
  if (v is! Map) return const {};
  return {for (final e in v.entries) '${e.key}': '${e.value}'};
}

String _146type(String url, [Object? declared]) {
  final d = '${declared ?? ''}'.toLowerCase();
  if (d == 'dash' || d == 'mpd' || url.contains('.mpd')) return 'dash';
  if (d == 'mp4' || url.contains('.mp4')) return 'mp4';
  return url.contains('.m3u8') ? 'hls' : 'mp4';
}

// ── hyper.js ──

Future<List<FoundStream>> hyper(FilmQuery q) async {
  const base = 'https://hyper.stravo.site';
  final path = q.hasEpisode ? '/local/stream/series/tmdb:${q.id}:${q.season}:${q.episode}.json' : '/local/stream/movie/tmdb:${q.id}.json';
  try {
    final res = await fetchJson('$base$path', timeout: const Duration(seconds: 12));
    final streams = dig(res, ['streams']);
    if (streams is! List) return const [];
    final out = <FoundStream>[];
    for (final item in streams) {
      if (item is! Map || item['url'] is! String || (item['url'] as String).isEmpty || truthy(item['externalUrl'])) continue;
      final title = '${item['title'] ?? ''}';
      if (title.contains('🔒')) continue;
      final name = title.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
      final url = item['url'] as String;
      var headers = _146headers(dig(item, ['behaviorHints', 'proxyHeaders', 'request']));
      if (headers.isEmpty) headers = const {'Referer': 'https://mzfi.me/', 'Accept': '*/*'};
      out.add(FoundStream(
        url: url,
        server: 'Hyper - ${name.isEmpty ? 'Server' : name}',
        quality: 'Auto',
        type: url.contains('.m3u8') ? 'hls' : 'mp4',
        headers: headers,
      ));
    }
    return out;
  } catch (_) {
    return const [];
  }
}

// ── flaxmovies.js ──

Future<List<FoundStream>> flaxmovies(FilmQuery q) async {
  final seg = q.hasEpisode ? '/${q.id}/${q.season}/${q.episode}' : '/${q.id}';
  final kind = q.hasEpisode ? 'tv' : 'movie';

  Future<List<FoundStream>> themoviebox() async {
    final res = await fetchJson('https://themoviebox.uk/api/resolve?type=$kind&id=${q.id}${q.hasEpisode ? '&season=${q.season}&episode=${q.episode}' : ''}', timeout: const Duration(seconds: 12));
    final sources = dig(res, ['sources']);
    if (!truthy(dig(res, ['success'])) || sources is! List) return const [];
    final out = <FoundStream>[];
    for (final item in sources) {
      final url = '${firstTruthy([dig(item, ['url']), dig(item, ['original_url'])]) ?? ''}';
      if (url.isEmpty || url.contains('themoviebox.uk')) continue;
      out.add(FoundStream(
        url: url,
        server: 'TheMovieBox - ${firstTruthy([dig(item, ['server']), dig(item, ['provider'])]) ?? 'Server'}',
        quality: 'Auto',
        type: url.contains('.m3u8') ? 'hls' : 'mp4',
        headers: const {'Referer': 'https://themoviebox.uk/', 'Origin': 'https://themoviebox.uk'},
      ));
    }
    return out;
  }

  Future<List<FoundStream>> byName(String host, String label, String? Function(dynamic) nameOf, {bool withQuality = false}) async {
    final res = await fetchJson('https://$host/$kind$seg', timeout: const Duration(seconds: 12));
    final sources = dig(res, ['primarySources']);
    if (!truthy(dig(res, ['success'])) || sources is! List) return const [];
    final out = <FoundStream>[];
    for (final item in sources) {
      final url = '${firstTruthy([dig(item, ['url']), dig(item, ['originalUrl'])]) ?? ''}';
      if (url.isEmpty || url.contains('themoviebox.uk')) continue;
      var headers = _146headers(dig(item, ['headers']));
      if (headers.isEmpty) headers = {'Referer': 'https://$host/', 'Origin': 'https://$host'};
      out.add(FoundStream(
        url: url,
        server: '$label - ${nameOf(item) ?? 'Server'}',
        quality: withQuality ? '${firstTruthy([dig(item, ['quality'])]) ?? 'Auto'}' : 'Auto',
        type: url.contains('.m3u8') ? 'hls' : 'mp4',
        headers: headers,
      ));
    }
    return out;
  }

  Future<List<FoundStream>> freaky() async {
    final url = 'https://freakyniki.elaxo.lol/?tmdb_id=${q.id}${q.hasEpisode ? '&season=${q.season}&episode=${q.episode}' : ''}';
    final res = await fetchJson(url, timeout: const Duration(seconds: 12));
    final streams = dig(res, ['streams']);
    if (streams is! List) return const [];
    const headers = {'Referer': 'https://freakyniki.elaxo.lol/', 'Origin': 'https://freakyniki.elaxo.lol'};
    final out = <FoundStream>[];
    for (final item in streams) {
      final u = '${firstTruthy([dig(item, ['url']), dig(item, ['raw_url'])]) ?? ''}';
      if (u.isEmpty || u.contains('themoviebox.uk')) continue;
      out.add(FoundStream(
        url: u,
        server: 'FreakyNiki - ${firstTruthy([dig(item, ['server']), dig(item, ['provider'])]) ?? 'Server'}',
        quality: 'Auto',
        type: u.contains('.m3u8') ? 'hls' : 'mp4',
        headers: headers,
      ));
    }
    return out;
  }

  final parts = await Future.wait([
    themoviebox().catchError((Object _) => const <FoundStream>[]),
    byName('pro2.nabilekson.workers.dev', 'CineBros', (it) => '${firstTruthy([dig(it, ['name']), dig(it, ['quality'])]) ?? 'Server'}', withQuality: true).catchError((Object _) => const <FoundStream>[]),
    byName('praxi.nabilekson.workers.dev', 'Praxi', (it) => '${firstTruthy([dig(it, ['name']), dig(it, ['providerName'])]) ?? 'Server'}').catchError((Object _) => const <FoundStream>[]),
    freaky().catchError((Object _) => const <FoundStream>[]),
  ]);
  return [for (final p in parts) ...p];
}

// ── vidrift.js ──

Future<List<FoundStream>> vidrift(FilmQuery q) async {
  const embeds = ['https://embed.vidrift.in', 'https://embed.vidrift.net'];
  const ua = 'Mozilla/5.0 (Linux; Android 13; SM-G991B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36';
  final path = q.hasEpisode ? '/api/boot/tv/${q.id}/${q.season}/${q.episode}' : '/api/boot/movie/${q.id}';
  dynamic meta;
  var activeHost = embeds[0];
  for (final host in embeds) {
    try {
      final res = await fetchJson('$host$path', headers: {
        'User-Agent': ua,
        'Accept': '*/*',
        'Referer': '$host/embed2/play',
        'x-embed-parent': 'https://vidrift.net',
        'sec-fetch-mode': 'cors',
        'sec-fetch-site': 'same-origin',
        'sec-fetch-dest': 'empty',
      }, timeout: const Duration(seconds: 8));
      final m = dig(res, ['meta']);
      if (m != null) {
        meta = m;
        activeHost = host;
        break;
      }
    } catch (_) {}
  }
  if (meta == null) return const [];
  final out = <FoundStream>[];
  final seen = <String>{};
  final bb = firstTruthy([dig(meta, ['bigbangUrl']), dig(meta, ['bigbangFallback'])]);
  if (bb is String && bb.startsWith('http') && seen.add(bb)) {
    out.add(FoundStream(url: bb, server: 'ViDrift - BigBang', quality: 'Auto', type: 'hls', headers: const {'User-Agent': ua}));
  }
  for (final (label, key) in [('Evion', 'evionUrl'), ('Vexon', 'vexonUrl')]) {
    final lane = dig(meta, [key]);
    if (lane is! String || !lane.startsWith('http') || seen.contains(lane)) continue;
    try {
      final r = await fetchRaw(lane, method: 'HEAD', headers: const {'User-Agent': ua}, timeout: const Duration(milliseconds: 1500));
      if (r.statusCode >= 200 && r.statusCode < 300 && seen.add(lane)) {
        out.add(FoundStream(url: lane, server: 'ViDrift - $label', quality: 'Auto', type: 'hls', headers: const {'User-Agent': ua}));
      }
    } catch (_) {}
  }
  final orion = dig(meta, ['orionStreams']);
  if (orion is List) {
    for (final item in orion) {
      final raw = dig(item, ['url']);
      if (raw is! String || raw.isEmpty) continue;
      final url = raw.startsWith('/') ? '$activeHost$raw' : raw;
      if (!url.startsWith('http') || !seen.add(url)) continue;
      var height = 0;
      final rungs = dig(item, ['rungs']);
      if (rungs is List) {
        for (final r in rungs) {
          final h = (dig(r, ['height']) as num?)?.toInt() ?? 0;
          if (h > height) height = h;
        }
      }
      final quality = height >= 2000 ? '4K' : height >= 1000 ? '1080p' : height > 0 ? '${height}p' : 'Auto';
      var name = '${dig(item, ['name']) ?? 'Orion'}'.replaceFirst(RegExp(r'^Orion\s*[·-]\s*', caseSensitive: false), '').trim();
      if (name.isEmpty) name = 'Orion';
      out.add(FoundStream(
        url: url,
        server: 'ViDrift - Orion $name ($quality)',
        quality: quality,
        type: dig(item, ['type']) == 'mp4' ? 'mp4' : 'hls',
        headers: {'Referer': '$activeHost/', 'User-Agent': ua},
      ));
    }
  }
  return out;
}

// ── vpn84.js ──

Future<List<FoundStream>> vpn84(FilmQuery q) async {
  const base = 'https://player.vpn84.xyz';
  const play = {'User-Agent': sdkUA, 'Referer': '$base/', 'Origin': base};
  final imdb = q.id.startsWith('tt') ? q.id : await resolveImdbId(q.id, q.isTv);
  if (imdb.isEmpty) return const [];
  final mediaId = q.hasEpisode ? '$imdb/${q.season}/${q.episode}' : imdb;
  final referer = '$base/embed/$mediaId';

  Future<dynamic> resolveIndex(int index) async {
    try {
      final r = await fetchRaw('$base/r2/api/resolve',
          method: 'POST',
          headers: {'User-Agent': sdkUA, 'Content-Type': 'application/json', 'Accept': '*/*', 'Origin': base, 'Referer': referer},
          body: json.encode({'type': 'r2', 'id': mediaId, 'season': 0, 'episode': 0, 'index': index}),
          timeout: const Duration(seconds: 10));
      if (r.statusCode < 200 || r.statusCode >= 300) return null;
      return json.decode(r.body);
    } catch (_) {
      return null;
    }
  }

  final first = await resolveIndex(0);
  if (!truthy(dig(first, ['ok']))) return const [];
  final total = dig(first, ['total']) is num ? (dig(first, ['total']) as num).toInt() : 1;
  final count = total < 1 ? 1 : total;
  final out = <FoundStream>[];
  final seen = <String>{};

  void extract(dynamic data, int index) {
    if (!truthy(dig(data, ['ok']))) return;
    final format = dig(data, ['format']) == 'mp4' ? 'mp4' : 'hls';
    final prefix = count > 1 ? 'VPN84 - Server ${index + 1}' : 'VPN84';
    final qualities = dig(data, ['qualities']);
    if (qualities is List && qualities.isNotEmpty) {
      final sorted = [...qualities]..sort((a, b) => (((dig(b, ['height']) as num?)?.toInt() ?? 0)).compareTo((dig(a, ['height']) as num?)?.toInt() ?? 0));
      for (final qq in sorted) {
        final url = dig(qq, ['url']);
        if (url is! String || !url.startsWith('http') || !seen.add(url)) continue;
        final quality = '${firstTruthy([dig(qq, ['label'])]) ?? (dig(qq, ['height']) != null ? '${dig(qq, ['height'])}p' : 'Auto')}';
        out.add(FoundStream(url: url, server: '$prefix ($quality)', quality: quality, type: _146type(url, format), headers: play));
      }
    }
    final url = dig(data, ['url']);
    if (url is String && url.startsWith('http') && seen.add(url)) {
      out.add(FoundStream(url: url, server: prefix, quality: 'Auto', type: _146type(url, format), headers: play));
    }
  }

  extract(first, 0);
  if (count > 1) {
    final extra = count - 1 > 3 ? 3 : count - 1;
    final got = await Future.wait([for (var i = 1; i <= extra; i++) resolveIndex(i)]);
    for (var i = 0; i < got.length; i++) {
      extract(got[i], i + 1);
    }
  }
  return out;
}

// ── stardusty.js ──

Future<List<FoundStream>> stardusty(FilmQuery q) async {
  const base = 'https://stardusty.net';
  const headers = {'User-Agent': sdkUA, 'Accept': '*/*', 'Referer': '$base/', 'Origin': base};
  final meta = await getTmdbMetadata(q.id, q.isTv);
  final baseParams = <String, String>{
    'type': q.hasEpisode ? 'tv' : 'movie',
    'tmdbId': q.id,
    'season': q.hasEpisode ? '${q.season}' : '1',
    'episode': q.hasEpisode ? '${q.episode}' : '1',
    'category': q.hasEpisode ? (meta.isAnime ? 'anime' : 'tv') : 'movie',
    if (meta.imdbId != null && meta.imdbId!.isNotEmpty) 'imdbId': meta.imdbId!,
    if (meta.title.isNotEmpty) 'title': meta.title,
  };
  final resolveParams = {...baseParams, 'server': 'nitro', 'isLive': '', 'streamUrls': ''};
  final (resolveRes, dubRes) = await (
    fetchJson('$base/api/resolve-stream?${Uri(queryParameters: resolveParams).query}', headers: headers, timeout: const Duration(seconds: 15)).catchError((Object _) => null),
    fetchJson('$base/api/dub-languages?${Uri(queryParameters: baseParams).query}', headers: headers, timeout: const Duration(seconds: 15)).catchError((Object _) => null),
  ).wait;

  String? unwrap(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      final full = Uri.parse(base).resolve(raw);
      if (full.path.contains('/api/hls-proxy')) {
        final target = full.queryParameters['url'];
        if (target != null && target.startsWith('http')) return target;
      }
      return full.toString();
    } catch (_) {
      return null;
    }
  }

  String qualityOfTrack(dynamic track) {
    try {
      final su = dig(track, ['streamUrl']) as String?;
      if (su != null) {
        final v = Uri.parse(base).resolve(su).queryParameters['v'];
        if (v != null && v.isNotEmpty) {
          final decoded = json.decode(utf8.decode(_146b64(v)));
          if (decoded is List && decoded.isNotEmpty) {
            var maxH = 0;
            for (final it in decoded) {
              final h = (dig(it, ['height']) as num?)?.toInt() ?? 0;
              if (h > maxH) maxH = h;
            }
            if (maxH >= 2160) return '2160p';
            if (maxH > 0) return '${maxH}p';
          }
        }
      }
    } catch (_) {}
    final label = '${dig(track, ['label']) ?? ''}';
    if (RegExp(r'4k|2160p', caseSensitive: false).hasMatch(label)) return '2160p';
    if (RegExp(r'1080p', caseSensitive: false).hasMatch(label)) return '1080p';
    if (RegExp(r'720p', caseSensitive: false).hasMatch(label)) return '720p';
    if (RegExp(r'480p', caseSensitive: false).hasMatch(label)) return '480p';
    return 'Auto';
  }

  final out = <FoundStream>[];
  final seen = <String>{};
  void add(Object? raw, String server, String quality) {
    final url = unwrap(raw);
    if (url == null || !url.startsWith('http') || !seen.add(url)) return;
    out.add(FoundStream(url: url, server: server, quality: quality, type: _146type(url), headers: headers));
  }

  final qs = dig(resolveRes, ['qualitySources']);
  if (qs is Map) {
    for (final k in ['2160', '1080', '720', '480', '360', 'auto']) {
      final raw = qs[k];
      if (raw == null) continue;
      final label = k == 'auto' ? 'Auto' : '${k}p';
      add(raw, 'Stardusty - Nitro ($label)', label);
    }
  }
  final streams = dig(resolveRes, ['streams']);
  if (streams is List) {
    for (final raw in streams) {
      final m = RegExp(r'/(2160|1080|720|480|360)/').firstMatch('$raw');
      add(raw, 'Stardusty - Nitro', m != null ? '${m[1]}p' : 'Auto');
    }
  }
  for (final src in [dig(resolveRes, ['dubTracks']), dig(dubRes, ['dubTracks'])]) {
    if (src is! List) continue;
    for (final track in src) {
      final su = dig(track, ['streamUrl']);
      if (su == null) continue;
      final lang = '${firstTruthy([dig(track, ['languageName']), dig(track, ['lang'])]) ?? 'Unknown'}';
      final prov = '${firstTruthy([dig(track, ['provider'])]) ?? 'Direct'}';
      add(su, 'Stardusty - $prov ($lang)', qualityOfTrack(track));
    }
  }
  return out;
}

// ── radicalmovies.js ──

List<dynamic>? _radicalCatalog;
int _radicalCatalogAt = 0;

Future<List<dynamic>> _radicalGetCatalog() async {
  const api = 'https://api.radicalmovies.org';
  const headers = {'User-Agent': sdkUA, 'Accept': '*/*', 'Origin': 'https://radicalmovies.org', 'Referer': 'https://radicalmovies.org/'};
  final now = DateTime.now().millisecondsSinceEpoch;
  if (_radicalCatalog != null && now - _radicalCatalogAt < 15 * 60 * 1000) return _radicalCatalog!;
  for (final url in ['$api/api/catalog', '$api/api/catalog?rev=128']) {
    try {
      final data = await fetchJson(url, headers: headers, timeout: const Duration(seconds: 15));
      final items = data is List ? data : firstTruthy([dig(data, ['items']), dig(data, ['catalog']), dig(data, ['data'])]);
      if (items is List && items.isNotEmpty) {
        _radicalCatalog = items;
        _radicalCatalogAt = now;
        return items;
      }
    } catch (_) {}
  }
  return _radicalCatalog ?? const [];
}

Future<List<FoundStream>> radicalmovies(FilmQuery q) async {
  const api = 'https://api.radicalmovies.org';
  const cdn = 'https://cdn.radicalmovies.org';
  const headers = {'User-Agent': sdkUA, 'Accept': '*/*', 'Origin': 'https://radicalmovies.org', 'Referer': 'https://radicalmovies.org/'};
  final catalog = await _radicalGetCatalog();
  if (catalog.isEmpty) return const [];
  int? asInt(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
  final matches = [
    for (final item in catalog)
      if (item is Map && item['id'] != null && '${item['tmdbId']}' == q.id && (q.hasEpisode ? (item['type'] == 'tv' && asInt(item['season']) == q.season && asInt(item['episode']) == q.episode) : item['type'] == 'movie')) item,
  ];
  if (matches.isEmpty) return const [];
  final got = await Future.wait([
    for (final item in matches)
      () async {
        try {
          final r = await fetchRaw('$api/api/stream-token', method: 'POST', headers: {...headers, 'Content-Type': 'application/json'}, body: json.encode({'jobId': item['id']}), timeout: const Duration(seconds: 10));
          if (r.statusCode < 200 || r.statusCode >= 300) return null;
          return json.decode(r.body);
        } catch (_) {
          return null;
        }
      }(),
  ]);
  final out = <FoundStream>[];
  final seen = <String>{};
  for (var i = 0; i < got.length; i++) {
    final raw = '${dig(got[i], ['url']) ?? ''}'.trim();
    if (raw.isEmpty) continue;
    final url = raw.startsWith('http') ? raw : '$cdn${raw.startsWith('/') ? '' : '/'}$raw';
    if (!url.startsWith('http') || !seen.add(url)) continue;
    final quality = '${matches[i]['quality'] ?? 'Auto'}'.trim();
    out.add(FoundStream(
      url: url,
      server: 'RadicalMovies - ${quality.isEmpty ? 'Auto' : quality}',
      quality: quality.isEmpty ? 'Auto' : quality,
      type: url.contains('.m3u8') ? 'hls' : url.contains('.mpd') ? 'dash' : 'mp4',
      headers: headers,
    ));
  }
  int weight(String s) {
    final t = s.toLowerCase();
    if (t.contains('2160') || t.contains('4k')) return 2160;
    if (t.contains('1440') || t.contains('2k')) return 1440;
    if (t.contains('1080')) return 1080;
    if (t.contains('720')) return 720;
    if (t.contains('480')) return 480;
    return int.tryParse(RegExp(r'\d+').firstMatch(t)?[0] ?? '') ?? 0;
  }

  out.sort((a, b) => weight(b.quality).compareTo(weight(a.quality)));
  return out;
}

// ── nhdapi.js (SSE) ──

Future<List<FoundStream>> nhdapi(FilmQuery q) async {
  const base = 'https://nhdapi.com';
  const play = {'User-Agent': sdkUA, 'Referer': '$base/', 'Origin': base};
  final path = q.hasEpisode ? '/stream/tv?id=${q.id}&season=${q.season}&episode=${q.episode}' : '/stream/movie?id=${q.id}';
  final referer = q.hasEpisode ? '$base/player/tv/${q.id}/${q.season}/${q.episode}' : '$base/player/movie/${q.id}';
  final completer = Completer<List<FoundStream>>();
  final out = <FoundStream>[];
  final seen = <String>{};
  StreamSubscription<String>? sub;
  Timer? settle;
  Timer? hard;

  int comfortRank(String s) {
    final m = RegExp(r'(\d{3,4})').firstMatch(s);
    if (m == null) return RegExp(r'auto', caseSensitive: false).hasMatch(s) ? 500 : 100;
    final n = int.parse(m[1]!);
    return n <= 1080 ? n : (1080 - (n - 1080) / 4).ceil();
  }

  void finish() {
    if (completer.isCompleted) return;
    settle?.cancel();
    hard?.cancel();
    sub?.cancel();
    out.sort((a, b) => comfortRank(b.quality).compareTo(comfortRank(a.quality)));
    completer.complete(out);
  }

  bool onEvent(dynamic event) {
    if (event is! Map) return false;
    if (event['type'] == 'done') return true;
    if (event['type'] != 'source' || event['source'] is! Map) return false;
    final raw = event['source'] as Map;
    final provider = '${firstTruthy([raw['label'], raw['source']]) ?? 'Server'}';
    final entries = <dynamic>[raw, ...(raw['allUrls'] is List ? raw['allUrls'] as List : const [])];
    for (final entry in entries) {
      if (entry is! Map) continue;
      final rawUrl = entry['url'];
      if (rawUrl is! String || rawUrl.isEmpty) continue;
      final url = rawUrl.startsWith('http') ? rawUrl : Uri.parse(base).resolve(rawUrl).toString();
      if (!seen.add(url)) continue;
      var quality = '${firstTruthy([entry['quality'], raw['quality']]) ?? 'Auto'}'.trim();
      if (RegExp(r'^\d+$').hasMatch(quality)) quality = '${quality}p';
      if (quality.isEmpty) quality = 'Auto';
      var headers = _146headers(firstTruthy([entry['headers'], raw['headers']]));
      if (headers.isEmpty) headers = play;
      final declared = '${firstTruthy([entry['type'], raw['type']]) ?? ''}'.toLowerCase();
      final isM3u8 = entry['isM3U8'] ?? raw['isM3U8'];
      String type;
      if (declared == 'dash' || url.contains('.mpd')) {
        type = 'dash';
      } else if (declared == 'mp4' || declared == 'file' || declared == 'progressive') {
        type = url.contains('.m3u8') ? 'hls' : 'mp4';
      } else if (isM3u8 == true || declared.contains('hls') || declared.contains('m3u8') || declared.contains('mpegurl') || url.contains('.m3u8')) {
        type = 'hls';
      } else if (isM3u8 == false || url.contains('.mp4')) {
        type = 'mp4';
      } else {
        type = 'hls';
      }
      out.add(FoundStream(url: url, server: 'NHD - $provider', quality: quality, type: type, headers: headers));
    }
    if (out.isNotEmpty && settle == null) settle = Timer(const Duration(seconds: 4), finish);
    return false;
  }

  try {
    final rq = http.Request('GET', Uri.parse('$base$path'))
      ..followRedirects = true
      ..headers.addAll({
        'User-Agent': sdkUA,
        'Accept': 'text/event-stream',
        'Accept-Language': 'en-US,en;q=0.9',
        'Referer': referer,
        'Sec-Fetch-Dest': 'empty',
        'Sec-Fetch-Mode': 'cors',
        'Sec-Fetch-Site': 'same-origin',
        'Connection': 'keep-alive',
      });
    final res = await netClient.send(rq).timeout(const Duration(seconds: 18));
    if (res.statusCode != 200) return const [];
    hard = Timer(const Duration(seconds: 18), finish);
    var buffer = '';
    sub = res.stream.transform(utf8.decoder).listen(
      (chunk) {
        buffer += chunk.replaceAll('\r\n', '\n');
        var edge = buffer.indexOf('\n\n');
        while (edge != -1) {
          final block = buffer.substring(0, edge);
          buffer = buffer.substring(edge + 2);
          final dataLines = [for (final line in block.split('\n')) if (line.startsWith('data:')) line.substring(5).trimLeft()];
          if (dataLines.isNotEmpty) {
            try {
              if (onEvent(json.decode(dataLines.join('\n')))) {
                finish();
                return;
              }
            } catch (_) {}
          }
          edge = buffer.indexOf('\n\n');
        }
      },
      onDone: () {
        if (buffer.trim().isNotEmpty) {
          final dataLines = [for (final line in buffer.split('\n')) if (line.startsWith('data:')) line.substring(5).trimLeft()];
          if (dataLines.isNotEmpty) {
            try {
              onEvent(json.decode(dataLines.join('\n')));
            } catch (_) {}
          }
        }
        finish();
      },
      onError: (Object _) => finish(),
      cancelOnError: true,
    );
    return completer.future;
  } catch (_) {
    return const [];
  }
}

// ── aether.js ──

Future<List<FoundStream>> aether(FilmQuery q) async {
  const domain = 'raccoonunbutteredbagel.zip';
  const site = 'https://aether.st';
  const headers = {'User-Agent': sdkUA, 'Origin': site, 'Referer': '$site/', 'Accept': 'application/json, text/plain, */*', 'Accept-Language': 'en-US,en;q=0.9'};
  const play = {'User-Agent': sdkUA, 'Referer': '$site/', 'Origin': site};
  const providers = [
    (name: 'Lul', base: 'https://lul.$domain', tvShow: true),
    (name: 'Ghost', base: 'https://gh.$domain', tvShow: false),
    (name: 'Lil', base: 'https://lil.$domain', tvShow: true),
    (name: 'Meridian', base: 'https://meridian.$domain', tvShow: true),
    (name: 'Rock', base: 'https://rock.$domain', tvShow: false),
    (name: 'Tiki', base: 'https://tiki.$domain', tvShow: false),
    (name: 'Link', base: 'https://link.$domain', tvShow: false),
    (name: 'Fast', base: 'https://vfast.$domain', tvShow: true),
  ];

  var seasonId = '';
  var episodeId = '';
  if (q.hasEpisode) {
    try {
      final meta = await getTmdbMetadata(q.id, true);
      for (final s in meta.seasons) {
        if ((dig(s, ['season_number']) as num?)?.toInt() == q.season && dig(s, ['id']) != null) {
          seasonId = '${dig(s, ['id'])}';
          break;
        }
      }
      if (seasonId.isNotEmpty) {
        final epData = await tmdbJson('/tv/${q.id}/season/${q.season}');
        final eps = dig(epData, ['episodes']);
        if (eps is List) {
          for (final e in eps) {
            if ((dig(e, ['episode_number']) as num?)?.toInt() == q.episode && dig(e, ['id']) != null) {
              episodeId = '${dig(e, ['id'])}';
              break;
            }
          }
        }
      }
    } catch (_) {}
  }

  String normQ(Object? raw) {
    if (!truthy(raw)) return 'Auto';
    final s = '$raw'.trim();
    if (s.isEmpty) return 'Auto';
    return RegExp(r'^\d+$').hasMatch(s) ? '${s}p' : s;
  }

  List<FoundStream> extract(dynamic payload, String providerName) {
    final found = <FoundStream>[];
    if (payload == null) return found;
    final data = dig(payload, ['data']) is Map ? dig(payload, ['data']) : payload;
    if (data is! Map) return found;
    void push(Object? url, String suffix, Object? quality) {
      if (url is! String || !RegExp(r'^https?://').hasMatch(url)) return;
      found.add(FoundStream(url: url, server: 'Aether - $providerName${suffix.isEmpty ? '' : ' ($suffix)'}', quality: normQ(quality), type: _146type(url), headers: play));
    }

    final stream = data['stream'];
    if (stream is Map) {
      final qualities = stream['qualities'];
      if (qualities is List) {
        for (final qq in qualities) {
          if (qq is Map && qq['url'] != null) push(qq['url'], '${qq['label'] ?? ''}', firstTruthy([qq['quality'], qq['label'], 'Auto']));
        }
      }
      push(firstTruthy([stream['url'], stream['playlist'], stream['file']]), '${firstTruthy([stream['server'], data['server']]) ?? ''}', firstTruthy([stream['quality'], data['quality'], 'Auto']));
    } else if (stream is String) {
      push(stream, '${data['server'] ?? ''}', firstTruthy([data['quality'], 'Auto']));
    }
    final lists = <dynamic>[...(data['streams'] is List ? data['streams'] as List : const []), ...(data['sources'] is List ? data['sources'] as List : const [])];
    for (final item in lists) {
      if (item is String) {
        push(item, '', 'Auto');
      } else if (item is Map) {
        push(firstTruthy([item['url'], item['file'], item['playlist']]), '${firstTruthy([item['name'], item['server'], item['language']]) ?? ''}', firstTruthy([item['quality'], item['label'], 'Auto']));
      }
    }
    for (final key in ['directUrl', 'playlist', 'url']) {
      if (data[key] is String) push(data[key], '${data['server'] ?? ''}', firstTruthy([data['quality'], 'Auto']));
    }
    return found;
  }

  final perProvider = await Future.wait([
    for (final p in providers)
      () async {
        final urls = <String>[];
        if (!q.hasEpisode) {
          urls.add('${p.base}/movie/${q.id}');
        } else {
          if (p.tvShow) {
            urls.add('${p.base}/show/${q.id}/${q.season}/${q.episode}');
            urls.add('${p.base}/tv/${q.id}/${q.season}/${q.episode}');
          } else {
            urls.add('${p.base}/tv/${q.id}/${q.season}/${q.episode}');
            urls.add('${p.base}/show/${q.id}/${q.season}/${q.episode}');
          }
          if (seasonId.isNotEmpty && episodeId.isNotEmpty) urls.add('${p.base}/show/${q.id}/$seasonId/$episodeId');
        }
        for (final u in urls) {
          try {
            final data = await fetchJson(u, headers: headers, timeout: const Duration(seconds: 8));
            if (data != null) return extract(data, p.name);
          } catch (_) {}
        }
        return const <FoundStream>[];
      }(),
  ]);
  final out = <FoundStream>[];
  final seen = <String>{};
  for (final list in perProvider) {
    for (final f in list) {
      if (seen.add(f.url)) out.add(f);
    }
  }
  return out;
}

// ── fmovies4u.js ──

Future<List<FoundStream>> fmovies4u(FilmQuery q) async {
  const base = 'https://fmfau.com';
  const headers = {'User-Agent': sdkUA, 'Referer': '$base/', 'Origin': base, 'Accept': 'application/json, text/plain, */*', 'Accept-Language': 'en-US,en;q=0.9'};
  const play = {'User-Agent': sdkUA, 'Referer': '$base/', 'Origin': base};
  const providers = [
    'moovie', 'mapple', 'anikoto', 'anikototv', 'anistream', 'aniwave', 'animex', 'yenime', 'otakutsu', 'vidnest',
    'phantomflix', 'movy', 'cinetaro', 'filmu', 'streamingunity', 'vaultplayer', 'vixsrc', 'ernax', 'watchflux', 'xtream', 'rarefilmm',
  ];
  final meta = await getTmdbMetadata(q.id, q.isTv);
  final imdb = await resolveImdbId(q.id, q.isTv);
  final params = <String, String>{
    'tmdbId': q.id,
    'mediaType': q.hasEpisode ? 'tv' : 'movie',
    'title': meta.title,
    'year': '${meta.year ?? ''}',
    'imdbId': imdb,
    'audioPreference': 'sub',
    if (q.hasEpisode) ...{'season': '${q.season}', 'episode': '${q.episode}', 'seasonTitle': 'Season ${q.season}'},
  };
  final qs = Uri(queryParameters: params).query;

  List<FoundStream> extract(dynamic data, String providerName) {
    final list = <FoundStream>[];
    if (data == null) return list;
    dynamic rawList;
    if (data is List) {
      rawList = data;
    } else if (dig(data, ['sources']) is List) {
      rawList = dig(data, ['sources']);
    } else if (dig(data, ['streams']) is List) {
      rawList = dig(data, ['streams']);
    } else if (dig(data, ['data', 'sources']) is List) {
      rawList = dig(data, ['data', 'sources']);
    } else if (dig(data, ['result', 'sources']) is List) {
      rawList = dig(data, ['result', 'sources']);
    }
    if (rawList is List) {
      for (final item in rawList) {
        final url = item is String ? item : '${firstTruthy([dig(item, ['url']), dig(item, ['file']), dig(item, ['src'])]) ?? ''}';
        if (!url.startsWith('http')) continue;
        var quality = '${firstTruthy([dig(item, ['quality']), dig(item, ['label'])]) ?? 'Auto'}';
        if (RegExp(r'^\d+$', caseSensitive: false).hasMatch(quality)) quality = '${quality}p';
        final type = '${firstTruthy([dig(item, ['type']), dig(item, ['format'])]) ?? (url.contains('.m3u8') ? 'hls' : url.contains('.mpd') ? 'dash' : 'mp4')}';
        final server = '${firstTruthy([dig(item, ['name']), dig(item, ['server'])]) ?? providerName}';
        list.add(FoundStream(url: url, server: 'Fmovies4U - $server', quality: quality, type: type, headers: play));
      }
    }
    final single = firstTruthy([dig(data, ['url']), dig(data, ['file']), dig(data, ['src']), dig(data, ['stream', 'url']), dig(data, ['stream'])]);
    if (single is String && single.startsWith('http')) {
      final type = '${firstTruthy([dig(data, ['type'])]) ?? (single.contains('.m3u8') ? 'hls' : single.contains('.mpd') ? 'dash' : 'mp4')}';
      list.add(FoundStream(url: single, server: 'Fmovies4U - $providerName', quality: '${firstTruthy([dig(data, ['quality'])]) ?? 'Auto'}', type: type, headers: play));
    }
    return list;
  }

  final perProvider = await Future.wait([
    for (final provider in providers)
      () async {
        try {
          final data = await fetchJson('$base/api/sources/$provider?$qs', headers: headers, timeout: const Duration(seconds: 10));
          final name = provider.isEmpty ? provider : '${provider[0].toUpperCase()}${provider.substring(1)}';
          return extract(data, name);
        } catch (_) {
          return const <FoundStream>[];
        }
      }(),
  ]);
  final out = <FoundStream>[];
  final seen = <String>{};
  for (final list in perProvider) {
    for (final f in list) {
      if (seen.add(f.url)) out.add(f);
    }
  }
  return out;
}

// ── 02movie.js ──

dynamic _o2movieDecrypt(String encryptedBase64) {
  final packed = base64.decode(encryptedBase64);
  if (packed.length < 28) return null;
  final key = Uint8List.fromList(crypto.sha256.convert(utf8.encode('o2by_M0v1e_S3cur_Ek3y!')).bytes);
  final iv = Uint8List.fromList(packed.sublist(0, 12));
  final tag = packed.sublist(12, 28);
  final ct = packed.sublist(28);
  final cipher = pc.GCMBlockCipher(pc.AESEngine())
    ..init(false, pc.AEADParameters(pc.KeyParameter(key), 128, iv, Uint8List(0)));
  final plain = cipher.process(Uint8List.fromList([...ct, ...tag]));
  return json.decode(utf8.decode(plain));
}

Future<List<FoundStream>> o2movie(FilmQuery q) async {
  const base = 'https://02movie.com';
  final encId = Uri.encodeComponent(q.id);
  final referer = q.hasEpisode ? '$base/tv-shows/$encId' : '$base/movie/$encId';
  Map<String, String> reqHeaders() => {'User-Agent': sdkUA, 'Referer': referer, 'Accept': '*/*'};
  final tokenUrl = q.hasEpisode
      ? '$base/api/tv/download-token?id=$encId&season=${q.season}&episode=${q.episode}'
      : '$base/api/movies/download-token?id=$encId';

  String? token;
  try {
    final j = await fetchJson(tokenUrl, headers: reqHeaders(), timeout: const Duration(seconds: 8));
    final t = dig(j, ['token']);
    if (t is String && t.isNotEmpty) token = t;
  } catch (_) {}
  if (token == null) return const [];
  final encToken = Uri.encodeQueryComponent(token);

  Future<dynamic> decryptedJson(String url) async {
    try {
      final j = await fetchJson(url, headers: reqHeaders(), timeout: const Duration(seconds: 10));
      if (j == null) return null;
      final e = dig(j, ['_e']);
      if (e is String) {
        try {
          return _o2movieDecrypt(e);
        } catch (_) {
          return null;
        }
      }
      return j;
    } catch (_) {
      return null;
    }
  }

  dynamic primary;
  dynamic fallback;
  if (q.hasEpisode) {
    primary = await decryptedJson('$base/api/tv/download?id=$encId&season=${q.season}&episode=${q.episode}&t=$encToken');
  } else {
    final (p, f) = await (
      decryptedJson('$base/api/movies/download?id=$encId&t=$encToken'),
      decryptedJson('$base/api/movies/fallback?tmdbId=$encId&t=$encToken'),
    ).wait;
    primary = p;
    fallback = f;
  }

  String normQ(Object? raw) {
    final s = '$raw'.trim();
    if (s.isEmpty || s == 'null') return 'Auto';
    if (RegExp(r'^2160p?$', caseSensitive: false).hasMatch(s) || RegExp(r'\b4k\b', caseSensitive: false).hasMatch(s)) return '4K';
    if (RegExp(r'^\d+$').hasMatch(s)) return '${s}p';
    final m = RegExp(r'(\d+p)', caseSensitive: false).firstMatch(s);
    if (m != null) return m[1]!.toLowerCase();
    if (RegExp(r'\bhd\b', caseSensitive: false).hasMatch(s)) return '720p';
    if (RegExp(r'\bstandard\b', caseSensitive: false).hasMatch(s)) return '480p';
    return s;
  }

  int weight(String s) {
    final t = s.toLowerCase();
    if (t.contains('4k') || t.contains('2160')) return 2160;
    if (t.contains('1440') || t.contains('2k')) return 1440;
    if (t.contains('1080')) return 1080;
    if (t.contains('720') || t.contains('hd')) return 720;
    if (t.contains('480') || t.contains('standard')) return 480;
    if (t.contains('360')) return 360;
    return int.tryParse(RegExp(r'\d+').firstMatch(t)?[0] ?? '') ?? 0;
  }

  final play = {'User-Agent': sdkUA, 'Referer': '$base/', 'Origin': base};
  final out = <FoundStream>[];
  final seen = <String>{};
  void addEntry(Object? rawUrl, Object? rawQuality, Object? rawFormat, String label) {
    if (rawUrl is! String || !RegExp(r'^https?://', caseSensitive: false).hasMatch(rawUrl) || !seen.add(rawUrl)) return;
    final quality = normQ(rawQuality);
    final fmt = '${rawFormat ?? ''}'.toLowerCase();
    final lower = rawUrl.toLowerCase();
    final type = (fmt == 'hls' || fmt == 'm3u8' || lower.contains('.m3u8'))
        ? 'hls'
        : (fmt == 'dash' || fmt == 'mpd' || lower.contains('.mpd'))
            ? 'dash'
            : (fmt == 'mkv' || lower.contains('.mkv'))
                ? 'mkv'
                : 'mp4';
    out.add(FoundStream(url: rawUrl, server: '$label ($quality)', quality: quality, type: type, headers: play));
  }

  final opts = dig(primary, ['downloadOptions']);
  if (opts is List) for (final o in opts) addEntry(dig(o, ['url']), dig(o, ['quality']), dig(o, ['format']), '02Movie - Server 1');
  final links = dig(primary, ['links']);
  if (links is List) for (final l in links) addEntry(firstTruthy([dig(l, ['downloadLink']), dig(l, ['url'])]), dig(l, ['quality']), dig(l, ['format']), '02Movie - Server 1');
  final sources = dig(primary, ['sources']);
  if (sources is List) for (final s in sources) addEntry(firstTruthy([dig(s, ['url']), dig(s, ['file'])]), dig(s, ['quality']), firstTruthy([dig(s, ['format']), dig(s, ['type'])]), '02Movie - Server 1');
  if (dig(primary, ['url']) is String) addEntry(dig(primary, ['url']), dig(primary, ['quality']), dig(primary, ['format']), '02Movie - Server 1');
  final fLinks = dig(fallback, ['links']);
  if (fLinks is List) for (final l in fLinks) addEntry(firstTruthy([dig(l, ['downloadLink']), dig(l, ['url'])]), dig(l, ['quality']), dig(l, ['format']), '02Movie - Server 2');
  final fOpts = dig(fallback, ['downloadOptions']);
  if (fOpts is List) for (final o in fOpts) addEntry(dig(o, ['url']), dig(o, ['quality']), dig(o, ['format']), '02Movie - Server 2');
  out.sort((a, b) => weight(b.quality).compareTo(weight(a.quality)));
  return out;
}

// ── vidprime.js ──

const _vidprimeServers = [
  (key: 'h5kq', label: 'Titan'),
  (key: 'x9pv', label: 'Helix'),
  (key: 'p9fx', label: 'Prime'),
  (key: 'w7dn', label: 'Orion'),
  (key: 'b4tz', label: 'Nova'),
  (key: 'c7hw', label: 'Atlas'),
  (key: 'd2lx', label: 'Lyra'),
  (key: 'vjej', label: 'Zenith'),
];
const _vidprimeDefaultKey = 'f3b72e73c80c9a996574379798703796a1936efa3516a7105cb0e43048b46b5a';
String _vidprimeKey = _vidprimeDefaultKey;
int _vidprimeKeyAt = 0;

Future<List<FoundStream>> vidprime(FilmQuery q) async {
  const base = 'https://vidprime.top';
  const play = {'User-Agent': sdkUA, 'Referer': '$base/', 'Origin': base};
  final apiPath = q.hasEpisode ? '/v1/tv/${q.id}/${q.season}/${q.episode}' : '/v1/movie/${q.id}';
  final referer = q.hasEpisode ? '$base/tv/${q.id}/${q.season}/${q.episode}' : '$base/movie/${q.id}';

  Future<String> refreshKey() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _vidprimeKeyAt < 300000) return _vidprimeKey;
    try {
      final html = await fetchText('$base/', headers: const {'User-Agent': sdkUA}, timeout: const Duration(seconds: 6));
      final main = RegExp(r"""src=["'](/assets/main-[^"']+\.js)["']""", caseSensitive: false).firstMatch(html);
      if (main == null) return _vidprimeKey;
      final js = await fetchText('$base${main[1]}', headers: const {'User-Agent': sdkUA}, timeout: const Duration(seconds: 8));
      final m = RegExp(r"""[`"']([0-9a-f]{64})[`"']""", caseSensitive: false).firstMatch(js) ?? RegExp(r"""x-player-key["']?\s*:\s*([A-Za-z0-9_$]+)""").firstMatch(js);
      final cand = m?.group(1);
      if (cand != null && RegExp(r'^[0-9a-f]{64}$', caseSensitive: false).hasMatch(cand)) {
        _vidprimeKey = cand;
        _vidprimeKeyAt = now;
      }
    } catch (_) {}
    return _vidprimeKey;
  }

  ({String url, Map<String, String> headers})? unwrap(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      final parsed = Uri.parse(base).resolve(raw);
      if (parsed.path.contains('/proxy') && parsed.queryParameters.containsKey('url')) {
        final target = parsed.queryParameters['url']!;
        if (!target.startsWith('http')) return null;
        final headers = <String, String>{'User-Agent': sdkUA};
        final dataParam = parsed.queryParameters['data'];
        if (dataParam != null && dataParam.isNotEmpty) {
          try {
            for (final part in utf8.decode(_146b64(dataParam)).split('|')) {
              final eq = part.indexOf('=');
              if (eq > 0) {
                final k = part.substring(0, eq).trim();
                final v = part.substring(eq + 1).trim();
                if (k.isNotEmpty && v.isNotEmpty) headers[k] = v;
              }
            }
          } catch (_) {}
        }
        headers.putIfAbsent('Referer', () => '$base/');
        headers.putIfAbsent('Origin', () => base);
        return (url: target, headers: headers);
      }
      final href = parsed.toString();
      if (!href.startsWith('http')) return null;
      return (url: href, headers: play);
    } catch (_) {
      return null;
    }
  }

  final out = <FoundStream>[];
  final seen = <String>{};
  void extract(dynamic data, String label) {
    if (!truthy(dig(data, ['result']))) return;
    final sources = dig(data, ['sources']);
    if (sources is! List) return;
    for (final src in sources) {
      if (src is! Map) continue;
      final qualities = src['qualities'];
      if (qualities is List && qualities.isNotEmpty) {
        for (final qq in qualities) {
          final un = unwrap(dig(qq, ['url']));
          if (un == null || !seen.add(un.url)) continue;
          final height = dig(qq, ['height']) != null ? '${dig(qq, ['height'])}p' : 'Auto';
          out.add(FoundStream(url: un.url, server: 'VidPrime - $label ($height)', quality: height, type: _146type(un.url), headers: un.headers));
        }
      }
      final un = unwrap(src['url']);
      if (un != null && seen.add(un.url)) {
        out.add(FoundStream(url: un.url, server: 'VidPrime - $label', quality: 'Auto', type: _146type(un.url), headers: un.headers));
      }
    }
  }

  Future<({bool auth, dynamic data})> query(String key, String srvKey) async {
    try {
      final r = await fetchRaw('$base/api/vidora$apiPath?source=${Uri.encodeQueryComponent(srvKey)}',
          headers: {'User-Agent': sdkUA, 'Accept': '*/*', 'Referer': referer, 'x-player-key': key}, timeout: const Duration(seconds: 10));
      if (r.statusCode == 401 || r.statusCode == 403) return (auth: true, data: null);
      if (r.statusCode < 200 || r.statusCode >= 300) return (auth: false, data: null);
      return (auth: false, data: json.decode(r.body));
    } catch (_) {
      return (auth: false, data: null);
    }
  }

  final first = await Future.wait([for (final s in _vidprimeServers) query(_vidprimeKey, s.key)]);
  final authFailed = <int>[];
  for (var i = 0; i < first.length; i++) {
    if (first[i].auth) {
      authFailed.add(i);
    } else if (first[i].data != null) {
      extract(first[i].data, _vidprimeServers[i].label);
    }
  }
  if (authFailed.isNotEmpty && out.isEmpty) {
    final newKey = await refreshKey();
    final retry = await Future.wait([for (final i in authFailed) query(newKey, _vidprimeServers[i].key)]);
    for (var j = 0; j < retry.length; j++) {
      if (retry[j].data != null) extract(retry[j].data, _vidprimeServers[authFailed[j]].label);
    }
  }
  return out;
}

// ── movienerds.js ──

Future<List<FoundStream>> movienerds(FilmQuery q) async {
  const api = 'https://api.movienerds.online';
  const play = {'User-Agent': sdkUA, 'Referer': 'https://vidrock.net/', 'Origin': 'https://vidrock.net'};
  const bad = [
    'apopheniaatlas.site', 'lifestylefreedomlab.site', 'aoneroom.com/other', '/other/202', 'mb=1',
    'b164fbfb4347792950bdfbfb563d39d9', 'dummy', 'teaser', 'trailer', 'promo', 'sample', 'fastcloud.live',
    'bigtits', 'tiktokcdn.com', 'tiktokcdn', 'tos-alisg', 'tos-maliva', 'byteoversea', 'ibytedtos',
    'ibyteimg', 'bytedance', 'staticreverie.site', 'staticreverie',
  ];
  bool isBad(Object? u) {
    if (u == null) return true;
    final lower = '$u'.toLowerCase();
    var decoded = '';
    try {
      decoded = Uri.decodeComponent(lower);
    } catch (_) {}
    return bad.any((p) => lower.contains(p) || decoded.contains(p));
  }

  bool valid(dynamic src) {
    final url = dig(src, ['url']);
    if (url is! String || url.isEmpty) return false;
    final l = url.toLowerCase();
    final raw = '${dig(src, ['rawUrl']) ?? ''}'.toLowerCase();
    if (l.contains('unavailable') || raw.contains('unavailable')) return false;
    if (!l.startsWith('http://') && !l.startsWith('https://')) return false;
    return !isBad(l) && !isBad(raw);
  }

  final params = <String, String>{
    'tmdbId': q.id,
    'type': q.hasEpisode ? 'tv' : 'movie',
    'lang': 'en',
    if (q.hasEpisode) ...{'season': '${q.season}', 'episode': '${q.episode}'},
  };
  dynamic data;
  try {
    data = await fetchJson('$api/api/stream?${Uri(queryParameters: params).query}',
        headers: const {'Accept': 'application/json', 'x-client-app': 'movienerds', 'x-app-key': 'mn_sec_2026_stream_auth'}, timeout: const Duration(seconds: 25));
  } catch (_) {
    return const [];
  }
  final sources = dig(data, ['sources']);
  if (sources is! List) return const [];
  final ok = [for (final s in sources) if (s is Map && valid(s)) s];
  bool isEmbed(dynamic s) => dig(s, ['type']) == 'embed' || dig(s, ['isDirect']) == false;
  final sorted = [...ok.where((s) => !isEmbed(s)), ...ok.where(isEmbed)];
  final out = <FoundStream>[];
  final seen = <String>{};
  for (final src in sorted) {
    final url = '${src['url']}';
    if (!seen.add(url)) continue;
    final type = dig(src, ['type']) == 'embed' ? 'hls' : (url.contains('.m3u8') ? 'hls' : url.contains('.mpd') ? 'dash' : 'mp4');
    var quality = '${dig(src, ['quality']) ?? ''}';
    if (quality.isEmpty || quality == 'null') {
      quality = 'Auto';
    } else if (RegExp(r'^\d+$').hasMatch(quality)) {
      quality = '${quality}p';
    }
    out.add(FoundStream(url: url, server: 'MovieNerds - ${firstTruthy([dig(src, ['server']), dig(src, ['name'])]) ?? 'Direct'}', quality: quality, type: type, headers: play));
  }
  return out;
}

// ── chillflix.js ──

Future<List<FoundStream>> chillflix(FilmQuery q) async {
  const base = 'https://www.chillflix.pw';
  const vapOrigin = 'https://nextgencloudfabric.com';
  const headers0 = {'User-Agent': sdkUA, 'Accept': 'application/json, text/plain, */*', 'Accept-Language': 'en-US,en;q=0.9', 'Origin': base};
  const play = {'User-Agent': sdkUA, 'Referer': '$base/', 'Origin': base};
  const fastProviders = ['novahd', 'cinesu', 'filesun', 'notorrent'];
  final referer = q.hasEpisode
      ? '$base/embed/tv/${q.id}/${q.season}/${q.episode}?autoplay=true&watchparty=false&title=false&parent_origin=https%3A%2F%2Fwww.chillflix.lol'
      : '$base/embed/movie/${q.id}?autoplay=true&watchparty=false&title=false&parent_origin=https%3A%2F%2Fwww.chillflix.lol';
  final headers = {...headers0, 'Referer': referer};
  final baseParams = <String, String>{
    'type': q.hasEpisode ? 'tv' : 'movie',
    'tmdbId': q.id,
    if (q.hasEpisode) ...{'season': '${q.season}', 'episode': '${q.episode}'},
  };

  bool isDecoy(String url) => RegExp(r'/hm-decoy/|/promo/', caseSensitive: false).hasMatch(url);
  int weight(String s) {
    final t = s.toLowerCase();
    if (t.contains('4k') || t.contains('2160') || t.contains('uhd')) return 2160;
    if (t.contains('1440') || t.contains('2k')) return 1440;
    if (t.contains('1080') || t.contains('fhd')) return 1080;
    if (t.contains('720') || t.contains('hd')) return 720;
    if (t.contains('480') || t.contains('sd')) return 480;
    return int.tryParse(RegExp(r'\d+').firstMatch(t)?[0] ?? '') ?? 0;
  }

  Future<dynamic> get(String path, Map<String, String> params, Duration timeout) =>
      fetchJson('$base$path?${Uri(queryParameters: params).query}', headers: headers, timeout: timeout).catchError((Object _) => null);

  final results = await Future.wait(<Future<({String kind, dynamic data})>>[
    get('/api/cinepro/sources', baseParams, const Duration(seconds: 25)).then((d) => (kind: 'cinepro', data: d)),
    get('/api/playback/vaplayer-resolve', baseParams, const Duration(seconds: 12)).then((d) => (kind: 'vaplayer', data: d)),
    get('/api/4k/resolve', baseParams, const Duration(seconds: 12)).then((d) => (kind: '4k', data: d)),
    for (final prov in fastProviders)
      get('/api/cinepro/sources', {...baseParams, 'provider': prov}, const Duration(seconds: 25)).then((d) => (kind: 'cinepro', data: d)),
  ]);
  final out = <FoundStream>[];
  final seen = <String>{};
  for (final r in results) {
    final data = r.data;
    if (data == null) continue;
    if (r.kind == 'cinepro') {
      final sources = dig(data, ['sources']);
      if (sources is! List) continue;
      for (final item in sources) {
        if (item is! Map) continue;
        var url = '${item['url'] ?? ''}';
        if (url.startsWith('/')) url = '$base$url';
        if (!url.startsWith('http') || !seen.add(url) || isDecoy(url)) continue;
        final providerName = '${firstTruthy([dig(item, ['provider', 'name']), dig(item, ['provider', 'id'])]) ?? 'Direct'}';
        var quality = '${item['quality'] ?? 'Auto'}'.trim();
        if (RegExp(r'^\d+$').hasMatch(quality)) quality = '${quality}p';
        final tracks = dig(item, ['audioTracks']);
        String langLabel = '';
        if (tracks is List && tracks.isNotEmpty) {
          final lang = '${firstTruthy([dig(tracks[0], ['language']), dig(tracks[0], ['label'])]) ?? ''}';
          if (lang.isNotEmpty && !RegExp(r'original', caseSensitive: false).hasMatch(lang)) langLabel = ' ($lang)';
        }
        out.add(FoundStream(url: url, server: 'ChillFlix - $providerName $quality$langLabel', quality: quality, type: '${firstTruthy([item['type']]) ?? (url.contains('.m3u8') ? 'hls' : 'mp4')}', headers: play));
      }
    } else if (r.kind == 'vaplayer') {
      final streams = dig(data, ['streams']) is List ? dig(data, ['streams']) as List : (dig(data, ['urls']) is List ? dig(data, ['urls']) as List : const []);
      final ref = '${firstTruthy([dig(data, ['referer'])]) ?? '$vapOrigin/'}';
      for (final rawUrl in streams) {
        final url = '$rawUrl'.trim();
        if (!url.startsWith('http') || !seen.add(url) || isDecoy(url)) continue;
        out.add(FoundStream(url: url, server: 'ChillFlix - VAPlayer', quality: 'Auto', type: url.contains('.m3u8') ? 'hls' : 'mp4', headers: {'User-Agent': sdkUA, 'Referer': ref, 'Origin': vapOrigin}));
      }
    } else if (r.kind == '4k') {
      final streams = dig(data, ['streams']);
      if (streams is! List) continue;
      for (final item in streams) {
        final url = '${dig(item, ['url']) ?? ''}'.trim();
        if (!url.startsWith('http') || !seen.add(url) || isDecoy(url)) continue;
        final quality = '${firstTruthy([dig(item, ['quality'])]) ?? '4K'}';
        out.add(FoundStream(url: url, server: 'ChillFlix - 4K ($quality)', quality: quality, type: '${firstTruthy([dig(item, ['type'])]) ?? (url.contains('.m3u8') ? 'hls' : 'mp4')}', headers: play));
      }
    }
  }
  out.sort((a, b) => weight(b.quality).compareTo(weight(a.quality)));
  return out;
}

// ── cinevu.js ──

Future<List<FoundStream>> cinevu(FilmQuery q) async {
  const api = 'https://api.cinevu.icu';
  const origin = 'https://movisu.app';
  const apiHeaders = {'User-Agent': sdkUA, 'Accept': '*/*', 'Origin': origin, 'Referer': '$origin/'};
  const play = {'User-Agent': sdkUA, 'Referer': '$origin/', 'Origin': origin};
  const sourceIds = ['solis', 'gucci', 'aether', 'vale', 'celine', 'prada'];
  final path = q.hasEpisode ? '/api/tv/${q.id}/${q.season}/${q.episode}' : '/api/movie/${q.id}';

  String absolute(Object? raw) {
    if (raw is! String || raw.isEmpty) return '';
    try {
      return Uri.parse(api).resolve(raw).toString();
    } catch (_) {
      return '';
    }
  }

  String detect(String url, Object? format) {
    final fmt = '${format ?? ''}'.toLowerCase();
    if (fmt == 'dash' || RegExp(r'\.mpd(\?|#|$)', caseSensitive: false).hasMatch(url)) return 'dash';
    if (fmt == 'mp4' || RegExp(r'\.mp4(\?|#|$)', caseSensitive: false).hasMatch(url)) return 'mp4';
    return 'hls';
  }

  List<FoundStream> extract(dynamic payload, String sourceId) {
    final body = firstTruthy([dig(payload, ['data']), dig(payload, ['result'])]) ?? payload;
    if (body is! Map) return const [];
    final label = '${sourceId[0].toUpperCase()}${sourceId.substring(1)}';
    dynamic variants = firstTruthy([body['sources'], body['streams'], body['providers']]);
    if (variants == null && body[sourceId] != null) variants = body;
    dynamic selected;
    if (truthy(body['url']) && (!truthy(body['source']) || '${body['source']}'.toLowerCase() == sourceId)) {
      selected = body;
    } else if (variants is Map) {
      selected = variants[sourceId];
    }
    if (selected == null && variants is List) {
      for (final item in variants) {
        if (item is Map && [item['source'], item['provider'], item['id'], item['name']].any((n) => '${n ?? ''}'.toLowerCase() == sourceId)) {
          selected = item;
          break;
        }
      }
    }
    if (selected == null) {
      final anyObject = variants is List ? variants.any((e) => e is Map) : variants is Map;
      if (anyObject) {
        if (variants is! List) return const [];
        selected = variants.first;
      } else if (truthy(body['source']) && '${body['source']}'.toLowerCase() != sourceId) {
        return const [];
      } else {
        selected = body;
      }
    }
    final candidates = <dynamic>[
      selected,
      if (body['streams'] is List && (body['streams'] as List).isNotEmpty) ...(body['streams'] as List),
    ];
    final out = <FoundStream>[];
    final seen = <String>{};
    for (final entry in candidates) {
      if (entry is! Map) continue;
      final stream = entry['stream'] is Map ? entry['stream'] as Map : entry;
      final format = firstTruthy([entry['format'], body['format']]);
      final headers = <String, String>{
        ...play,
        ..._146headers(body['headers']),
        ..._146headers(entry['headers']),
      };
      final qualities = entry['qualities'] is List ? entry['qualities'] as List : (stream['qualities'] is List ? stream['qualities'] as List : const []);
      for (final qq in qualities) {
        if (qq is! Map) continue;
        final url = absolute(qq['url']);
        if (url.isEmpty || !seen.add(url)) continue;
        final qLabel = '${qq['label'] ?? 'Auto'}'.trim();
        out.add(FoundStream(url: url, server: 'Cinevu - $label (${qLabel.isEmpty ? 'Auto' : qLabel})', quality: qLabel.isEmpty ? 'Auto' : qLabel, type: detect(url, firstTruthy([qq['format'], format])), headers: headers));
      }
      final rawUrl = firstTruthy([stream['url'], stream['stream_url'], stream['streamUrl'], stream['file'], stream['link']]);
      final mainUrl = absolute(rawUrl);
      if (mainUrl.isNotEmpty && seen.add(mainUrl)) {
        out.add(FoundStream(url: mainUrl, server: 'Cinevu - $label', quality: '${entry['quality'] ?? 'Auto'}', type: detect(mainUrl, format), headers: headers));
      }
    }
    return out;
  }

  final perSource = await Future.wait([
    for (final sourceId in sourceIds)
      () async {
        try {
          final res = await fetchJson('$api$path?source=$sourceId', headers: apiHeaders, timeout: const Duration(seconds: 12));
          return extract(res, sourceId);
        } catch (_) {
          return const <FoundStream>[];
        }
      }(),
  ]);
  final out = <FoundStream>[];
  final seen = <String>{};
  for (final list in perSource) {
    for (final f in list) {
      if (seen.add(f.url)) out.add(f);
    }
  }
  return out;
}

// ── tungtube.js ──

final Map<String, String> _tungCookies = {};
int _tungSessionAt = 0;
Future<void>? _tungSessionPromise;

Future<List<FoundStream>> tungtube(FilmQuery q) async {
  const base = 'https://media.tung.download';
  const ua = sdkUA;
  final season = q.hasEpisode ? q.season! : 0;
  final episode = q.hasEpisode ? q.episode! : 0;
  final streamsUrl = q.hasEpisode
      ? '$base/api/streams/tv/${q.id}?season=$season&episode=$episode&hevc=1'
      : '$base/api/streams/movie/${q.id}?season=0&episode=0&hevc=1';
  final referer = q.hasEpisode ? '$base/title/tv/${q.id}' : '$base/title/movie/${q.id}';

  String cookieHeader() {
    _tungCookies.putIfAbsent('tt_js', () => '1');
    return _tungCookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  void capture(Map<String, String> headers) {
    final raw = headers['set-cookie'];
    if (raw == null || raw.isEmpty) return;
    for (final m in RegExp(r'(tt_bp|tt_js)=([^;,]+)').allMatches(raw)) {
      _tungCookies[m[1]!] = m[2]!.trim();
    }
  }

  Map<String, String> buildHeaders() => {
    'User-Agent': ua,
    'Accept': '*/*',
    'Accept-Language': 'en-US,en;q=0.9',
    'Content-Type': 'application/json',
    'Cookie': cookieHeader(),
    'Referer': referer,
    'Sec-Fetch-Dest': 'empty',
    'Sec-Fetch-Mode': 'cors',
    'Sec-Fetch-Site': 'same-origin',
  };

  Future<void> ensureSession(bool force) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && _tungCookies.containsKey('tt_bp') && now - _tungSessionAt < 6 * 60 * 60 * 1000) return;
    if (!force && _tungSessionPromise != null) return _tungSessionPromise;
    final job = () async {
      try {
        final r = await fetchRaw('$base/api/pass', headers: {
          'User-Agent': ua,
          'Accept': '*/*',
          'Accept-Language': 'en-US,en;q=0.9',
          'Cookie': cookieHeader(),
          'Referer': referer,
          'Sec-Fetch-Dest': 'empty',
          'Sec-Fetch-Mode': 'cors',
          'Sec-Fetch-Site': 'same-origin',
        }, timeout: const Duration(seconds: 8));
        capture(r.headers);
        if (_tungCookies.containsKey('tt_bp')) _tungSessionAt = DateTime.now().millisecondsSinceEpoch;
      } catch (_) {}
    }();
    _tungSessionPromise = job;
    try {
      await job;
    } finally {
      _tungSessionPromise = null;
    }
  }

  String parseQuality(Object? title) {
    final t = '$title';
    if (RegExp(r'2160p|4k|uhd', caseSensitive: false).hasMatch(t)) return '2160p';
    if (RegExp(r'1440p|2k', caseSensitive: false).hasMatch(t)) return '1440p';
    if (RegExp(r'1080p|fhd', caseSensitive: false).hasMatch(t)) return '1080p';
    if (RegExp(r'720p|hd', caseSensitive: false).hasMatch(t)) return '720p';
    if (RegExp(r'480p', caseSensitive: false).hasMatch(t)) return '480p';
    return 'Auto';
  }

  int qualityScore(String s) => switch (s) {
    '2160p' => 5,
    '1440p' => 4,
    '1080p' => 3,
    '720p' => 2,
    '480p' => 1,
    _ => 0,
  };

  await ensureSession(false);
  http.Response? listRes;
  try {
    listRes = await fetchRaw(streamsUrl, headers: buildHeaders(), timeout: const Duration(seconds: 8));
    capture(listRes.headers);
    if (listRes.statusCode == 403 || listRes.statusCode == 429) {
      await ensureSession(true);
      listRes = await fetchRaw(streamsUrl, headers: buildHeaders(), timeout: const Duration(seconds: 8));
      capture(listRes.headers);
    }
  } catch (_) {
    return const [];
  }
  if (listRes == null || listRes.statusCode < 200 || listRes.statusCode >= 300) return const [];
  dynamic listData;
  try {
    listData = json.decode(listRes.body);
  } catch (_) {
    return const [];
  }
  final items = dig(listData, ['items']);
  if (items is! List || items.isEmpty || truthy(dig(listData, ['not_out']))) return const [];

  final cachedAll = [
    for (final x in items)
      if (x is Map && truthy(x['cached']) && truthy(x['info_hash']) && truthy(x['magnet']))
        (x: x, q: parseQuality(x['title']), imax: RegExp(r'\bimax\b', caseSensitive: false).hasMatch('${x['title'] ?? ''}')),
  ];
  num sizeOf(dynamic x) => (dig(x, ['size']) as num?) ?? double.infinity;
  Map? pickLightest(String want) {
    var matches = [for (final c in cachedAll) if (c.q == want) c.x];
    if (matches.isEmpty) return null;
    final nonImax = [for (final c in cachedAll) if (c.q == want && !c.imax) c.x];
    matches = nonImax.isNotEmpty ? nonImax : matches;
    matches.sort((a, b) => sizeOf(a).compareTo(sizeOf(b)));
    return matches.first as Map;
  }

  final picked = <Map>[?pickLightest('2160p'), ?pickLightest('1080p')];
  if (picked.isEmpty && cachedAll.isNotEmpty) {
    final all = [for (final c in cachedAll) c.x]..sort((a, b) => sizeOf(a).compareTo(sizeOf(b)));
    picked.add(all.first as Map);
  }
  if (picked.isEmpty) return const [];

  final out = <FoundStream>[];
  final seen = <String>{};
  for (final pick in picked) {
    http.Response? playRes;
    try {
      playRes = await fetchRaw('$base/api/play',
          method: 'POST',
          headers: {...buildHeaders(), 'Origin': base},
          body: json.encode({
            'info_hash': pick['info_hash'],
            'magnet': pick['magnet'],
            'season': season,
            'episode': episode,
            'label': pick['title'],
            'direct': true,
            'tmdb': q.tmdbId,
            'media': q.hasEpisode ? 'tv' : 'movie',
            'hevc': 1,
          }),
          timeout: const Duration(seconds: 10));
      capture(playRes.headers);
    } catch (_) {
      continue;
    }
    if (playRes.statusCode == 403 || playRes.statusCode == 429) break;
    if (playRes.statusCode < 200 || playRes.statusCode >= 300) continue;
    dynamic data;
    try {
      data = json.decode(playRes.body);
    } catch (_) {
      continue;
    }
    if (dig(data, ['state']) != 'ready') continue;
    final rawUrl = dig(data, ['url']);
    if (rawUrl is! String || rawUrl.isEmpty) continue;
    final url = rawUrl.startsWith('http') ? rawUrl : '$base${rawUrl.startsWith('/') ? '' : '/'}$rawUrl';
    if (!seen.add(url)) continue;
    final quality = parseQuality(firstTruthy([dig(data, ['file']), pick['title']]));
    final type = url.contains('.m3u8') ? 'hls' : url.contains('.mpd') ? 'dash' : url.contains('.mkv') ? 'mkv' : 'mp4';
    out.add(FoundStream(
      url: url,
      server: 'TungTube - $quality',
      quality: quality,
      type: type,
      headers: {'User-Agent': ua, 'Referer': '$base/', 'Origin': base, 'Cookie': cookieHeader()},
    ));
  }
  out.sort((a, b) => qualityScore(b.quality).compareTo(qualityScore(a.quality)));
  return out;
}
