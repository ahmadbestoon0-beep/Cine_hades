import 'common.dart';

/// superembed.stream (SuperEmbed): its public JSON API (seapi.link) answers with a
/// play page per server for the title, and the page's own player config carries the
/// stream address. Asked by TMDB id, as the API takes it.
Future<List<FoundStream>> superembed(FilmQuery q) async {
  final ua = getUA();
  try {
    final url = StringBuffer('https://seapi.link/?type=tmdb&id=${q.id}&max_results=2');
    if (q.hasEpisode) url.write('&season=${q.season}&episode=${q.episode}');
    final data = await fetchJson(url.toString(), headers: {'User-Agent': ua}, timeout: const Duration(seconds: 10));
    final results = dig(data, ['results']);
    if (results is! List) return const [];

    final out = <FoundStream>[];
    final seen = <String>{};
    for (final r in results) {
      final pageUrl = dig(r, ['url']);
      if (pageUrl is! String || !pageUrl.startsWith('http')) continue;
      try {
        final page = await fetchText(pageUrl, headers: {'User-Agent': ua, 'Referer': 'https://www.superembed.stream/'}, timeout: const Duration(seconds: 10));
        final found = _seStream(page);
        if (found == null || !seen.add(found)) continue;
        final server = dig(r, ['server']);
        final quality = dig(r, ['quality']);
        String referer;
        try {
          referer = '${Uri.parse(pageUrl).origin}/';
        } catch (_) {
          referer = 'https://www.superembed.stream/';
        }
        out.add(FoundStream(
          url: found,
          server: 'SuperEmbed - ${server is String && server.isNotEmpty ? server : 'Server ${out.length + 1}'}',
          quality: quality is String && quality.isNotEmpty ? quality : 'Auto',
          type: found.contains('.m3u8') ? 'hls' : 'mp4',
          headers: {'User-Agent': ua, 'Referer': referer},
        ));
      } catch (_) {}
    }
    return out;
  } catch (_) {
    return const [];
  }
}

/// The stream address in a play page: a player's `file:`/`source:` value, or a
/// playlist/file literal in the page.
String? _seStream(String html) {
  final patterns = [
    RegExp(r'"file"\s*:\s*"(https?://[^"]+?)"'),
    RegExp(r'\bsource\s*:\s*"(https?://[^"]+?)"'),
    RegExp(r'(https?://[^\s"<>]+\.m3u8[^\s"<>]*)'),
    RegExp(r'(https?://[^\s"<>]+\.mp4[^\s"<>]*)'),
  ];
  for (final p in patterns) {
    for (final m in p.allMatches(html)) {
      final u = m.group(1)!.replaceAll(r'\/', '/');
      if (u.contains('.m3u8') || u.contains('.mp4')) return u;
    }
  }
  return null;
}
