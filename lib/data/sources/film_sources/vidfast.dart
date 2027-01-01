import 'dart:convert';

import 'common.dart';
import '../../subtitles/subtitles.dart';

/// vidfast.vc: the embed page carries an encrypted `en` site-data token; the public
/// token worker turns it into the encrypted server-list path and decrypts the
/// answers — the flow the public extractors follow. The page's own cookies ride
/// along on the encrypted POSTs, as the player's do.
Future<List<FoundStream>> vidfast(FilmQuery q) async {
  const site = 'https://vidfast.vc';
  const workers = ['https://vidfast.yogeshkumarjamre1.workers.dev', 'https://icy-art-1d5b-movy.ntb7nmytsd.workers.dev'];
  final ua = getUA();
  try {
    final embedUrl = q.hasEpisode ? '$site/tv/${q.id}/${q.season}/${q.episode}' : '$site/movie/${q.id}';
    final page = await fetchRaw(embedUrl, headers: {
      'User-Agent': ua,
      'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'Accept-Language': 'en-US,en;q=0.9',
      'Referer': '$site/',
    }, timeout: const Duration(seconds: 10));
    if (page.statusCode >= 300) return const [];
    final cookie = _cookieHeader(page.headers['set-cookie']);
    final candidates = _vidfastTokens(page.body);
    if (candidates.isEmpty) return const [];

    for (final worker in workers) {
      final cfg = await _vidfastRouteConfig(worker);
      if (cfg == null) continue;
      final out = await _vidfastWith(site: site, worker: worker, cfg: cfg, ua: ua, cookie: cookie, candidates: candidates);
      if (out.isNotEmpty) return out;
    }
    return const [];
  } catch (_) {
    return const [];
  }
}

typedef _VfCfg = ({String staticPath, String serverPath, String streamPath, Map<String, String> headers});

_VfCfg? _vfCfg;
String? _vfCfgWorker;
DateTime? _vfCfgAt;

/// The worker's route shape (where the encrypted asks live, and the headers they
/// carry), kept for five minutes as the public extractors keep it.
Future<_VfCfg?> _vidfastRouteConfig(String worker) async {
  final at = _vfCfgAt;
  if (_vfCfg != null && _vfCfgWorker == worker && at != null && DateTime.now().difference(at) < const Duration(minutes: 5)) return _vfCfg;
  try {
    final j = await fetchJson('$worker/route-config', headers: {'Accept': 'application/json'}, timeout: const Duration(seconds: 8));
    final sp = dig(j, ['data', 'static_path']);
    final svp = dig(j, ['data', 'server_path']);
    final stp = dig(j, ['data', 'stream_path']);
    if (sp is! String || svp is! String || stp is! String) return null;
    final headers = <String, String>{};
    final h = dig(j, ['headers']);
    if (h is Map) {
      h.forEach((k, v) {
        if (v is String) headers['$k'] = v;
      });
    }
    _vfCfg = (staticPath: sp, serverPath: svp, streamPath: stp, headers: headers);
    _vfCfgWorker = worker;
    _vfCfgAt = DateTime.now();
    return _vfCfg;
  } catch (_) {
    return null;
  }
}

Future<List<FoundStream>> _vidfastWith({
  required String site,
  required String worker,
  required _VfCfg cfg,
  required String ua,
  required String cookie,
  required List<String> candidates,
}) async {
  Future<String?> postEnc(String url) async {
    try {
      final r = await fetchRaw(url, method: 'POST', headers: {
        ...cfg.headers,
        'Content-Type': 'application/json',
        'User-Agent': ua,
        'Origin': site,
        'Sec-Fetch-Site': 'same-origin',
        'Sec-Fetch-Mode': 'cors',
        'Sec-Fetch-Dest': 'empty',
        if (cookie.isNotEmpty) 'Cookie': cookie,
      }, body: '{}', timeout: const Duration(seconds: 9));
      if (r.statusCode >= 300) return null;
      return r.body;
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> decrypt(String text) async {
    try {
      return await fetchJson('$worker/decrypt', method: 'POST', headers: {'Content-Type': 'application/json'}, body: json.encode({'response': text}), timeout: const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
  }

  // The worker encrypts any string, but only the real site-data token yields a
  // server-list path vidfast.vc accepts (wrong tokens are answered 404), so each
  // candidate is tried until one does.
  for (final siteData in candidates) {
    dynamic generated;
    try {
      generated = await fetchJson('$worker/generate', method: 'POST', headers: {'Content-Type': 'application/json'}, body: json.encode({'siteData': siteData}), timeout: const Duration(seconds: 8));
    } catch (_) {
      continue;
    }
    final payload = dig(generated, ['payload']);
    if (payload is! String || payload.isEmpty) continue;

    // the payload is a multi-segment path, inserted raw: its slashes encoded would 404
    final encServers = await postEnc('$site/${cfg.staticPath}/${cfg.serverPath}/$payload');
    if (encServers == null) continue;
    final servers = dig(await decrypt(encServers), ['data']);
    if (servers is! List || servers.isEmpty) continue;

    final out = <FoundStream>[];
    for (final server in servers.take(4)) {
      final serverId = dig(server, ['data']);
      if (serverId is! String || serverId.isEmpty) continue;
      final encStream = await postEnc('$site/${cfg.staticPath}/${cfg.streamPath}/$serverId');
      if (encStream == null) continue;
      final decStream = await decrypt(encStream);
      final url = dig(decStream, ['data', 'url']);
      if (url is! String || !url.startsWith('https://')) continue;
      final name = dig(server, ['name']);
      out.add(FoundStream(
        url: url,
        server: 'VidFast - ${name is String && name.isNotEmpty ? name : 'Server ${out.length + 1}'}',
        quality: 'Auto',
        type: url.contains('.m3u8') ? 'hls' : 'mp4',
        headers: {'User-Agent': ua, 'Referer': '$site/'},
        subtitles: _vidfastSubs(decStream),
      ));
    }
    if (out.isNotEmpty) return out;
  }
  return const [];
}

/// The caption tracks the stream answer carries, when it carries any.
List<SubtitleTrack> _vidfastSubs(dynamic decStream) {
  final tracks = dig(decStream, ['data', 'tracks']);
  if (tracks is! List) return const [];
  return [
    for (final t in tracks)
      if (dig(t, ['kind']) == 'captions' && dig(t, ['file']) is String && (dig(t, ['file']) as String).startsWith('https://'))
        SubtitleTrack(
          id: dig(t, ['file']) as String,
          provider: 'VidFast',
          lang: '${dig(t, ['label']) ?? ''}',
          language: '${dig(t, ['label']) ?? ''}',
          release: '',
          url: dig(t, ['file']) as String,
          format: (dig(t, ['file']) as String).endsWith('.vtt') ? 'vtt' : 'srt',
        ),
  ];
}

/// The page's `en` tokens, longest first: the real site-data token is long, and
/// short matches are usually language labels (`"en":"English"`).
List<String> _vidfastTokens(String html) {
  final found = <String>{};
  for (final m in RegExp(r'\\"en\\":\\"([^"]+)\\"').allMatches(html)) {
    final t = m.group(1)!;
    if (t.length >= 8) found.add(t);
  }
  for (final m in RegExp(r'"en"\s*:\s*"([^"]+)"').allMatches(html)) {
    final t = m.group(1)!;
    if (t.length >= 8) found.add(t);
  }
  final list = found.toList()..sort((a, b) => b.length.compareTo(a.length));
  return list.take(6).toList();
}

/// A Set-Cookie header as a Cookie header: each cookie's own `name=value`, joined.
String _cookieHeader(String? setCookie) {
  if (setCookie == null || setCookie.isEmpty) return '';
  final pairs = <String>[];
  for (final m in RegExp(r'(?:^|,)\s*([^=;,]+)=([^;,]+)').allMatches(setCookie)) {
    pairs.add('${m.group(1)!.trim()}=${m.group(2)!.trim()}');
  }
  return pairs.join('; ');
}
