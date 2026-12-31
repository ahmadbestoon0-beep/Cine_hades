import 'dart:convert';
import 'dart:io' show HttpException;

import 'package:http/http.dart' as http;

import 'common.dart';

/// Virgil Search (seek.zqpvr.net, formerly get.zqpvr.net): films and shows as direct download links (DDL), from your
/// own Virgil account. The search is a plain web address — `/?cat=tv&q=<title>&r=<token>` —
/// so there is no API to call: the app signs in (virgil_account.dart holds the session that
/// comes back, in the keychain, like FebBox's token), asks that address for the title it
/// wants, and reads the direct links out of the answer.
///
/// The `r` token is taken from a logged-in page when the site hands one out; the session
/// cookie alone may be enough, in which case the search goes without it. Nothing about
/// anyone's account is in this file: until an account is set up on the device, Virgil is
/// not asked ([virgilReady]).
///
/// What is planned for from the outside only: the search address above, the login page's
/// name/password form, and links that end in a video file (or a same-site DDL address).
/// The parsing below leans on those shapes and stays useful if the page around them moves.

/// Virgil's hosts: the site now lives at seek.zqpvr.net ("Seek", the same Name/Password
/// sign-in as before); get.zqpvr.net is kept only as a fallback if the new host can't be
/// reached. [virgilBase] is the host in use: it starts at the new one and flips to the
/// other when a request to it fails outright (see _virgilFetch), for this run of the app.
const virgilSeekBase = 'https://seek.zqpvr.net';
const virgilGetBase = 'https://get.zqpvr.net';
String virgilBase = virgilSeekBase;

/// The signed-in session (`Cookie` header value), once the app has read it. Null: Virgil
/// isn't asked.
String? virgilCookie;

/// Whether Virgil can be asked at all: a session is on this device.
bool virgilReady() => (virgilCookie ?? '').trim().isNotEmpty;

/// The `r` token last seen on a logged-in page, this session only (never saved: it may
/// only be good for the session that minted it).
String? _virgilR;

/// Forgets the remembered `r` token (a session ended or changed).
void virgilForgetR() => _virgilR = null;

/// A size in the words a file name uses, as the other sources name it ('4K', '1080p'…).
String virgilQualityOf(String text) {
  final l = text.toLowerCase();
  if (l.contains('4320') || l.contains('8k')) return '8K';
  if (l.contains('2160') || l.contains('4k') || l.contains('uhd')) return '4K';
  for (final n in const ['1080', '720', '480', '360']) {
    if (l.contains(n)) return '${n}p';
  }
  return 'Auto';
}

int _virgilLines(String quality) => quality == '8K'
    ? 4320
    : quality == '4K'
    ? 2160
    : (int.tryParse(quality.replaceAll('p', '')) ?? 0);

/// The search words for this title: a film with its year, an episode as `S01E02` — the way
/// file names, and so the search results, carry them.
String virgilSearchQuery({required String title, int? year, required bool isTv, int? season, int? episode}) {
  final t = title.trim();
  if (!isTv) return year == null ? t : '$t $year';
  final s = (season ?? 1).toString().padLeft(2, '0');
  final e = (episode ?? 1).toString().padLeft(2, '0');
  return '$t S${s}E$e';
}

/// The categories to try, best first. `tv` is the site's own word for what was asked for
/// here (a film, too), so it leads for both; the others are fallbacks when `tv` has
/// nothing, and an empty category asks with no `cat` at all.
List<String> virgilCategories(bool isTv) => isTv ? const ['tv', ''] : const ['tv', 'movie', ''];

/// The search address for [query] in [category], with the session's `r` token when there
/// is one.
String virgilSearchUrl({required String query, required String category, String? r}) {
  final params = <String, String>{};
  if (category.isNotEmpty) params['cat'] = category;
  params['q'] = query;
  if (r != null && r.isNotEmpty) params['r'] = r;
  return '$virgilBase/?${Uri(queryParameters: params).query}';
}

/// One attribute's value in a tag, '' when the tag hasn't it.
String _virgilAttr(String tag, String name) {
  final m = RegExp(r'(?:^|\s)' + name + r'''\s*=\s*["']([^"']*)["']''', caseSensitive: false).firstMatch(tag);
  return m?.group(1) ?? '';
}

/// The `r` token a logged-in page hands out: a hidden `r` field if it has one, else the
/// first `r=` in any of its addresses. Null when the page hands out none.
String? virgilExtractR(String html) {
  final h = html.replaceAll('&amp;', '&');
  for (final m in RegExp(r'''<input[^>]+>''', caseSensitive: false).allMatches(h)) {
    final tag = m.group(0)!;
    if (_virgilAttr(tag, 'name') == 'r') {
      final v = _virgilAttr(tag, 'value');
      if (v.isNotEmpty) return v;
    }
  }
  return RegExp(r'[?&]r=([A-Za-z0-9._~%\-]+)').firstMatch(h)?.group(1);
}

/// Whether [html] is the sign-in page again (a session that is over, or none at all)
/// rather than an answer.
bool virgilLooksLoggedOut(String html) {
  final l = html.toLowerCase();
  if (l.contains('sign in - virgil') || l.contains('sign in - seek')) return true;
  // The sign-in page itself, under either name: a password field and no way to sign out.
  // (Seek's page says "come in" and asks for Name and Password; a signed-in answer has
  // neither a password field nor a reason for one.)
  return l.contains('type="password"') && !l.contains('logout');
}

String _virgilFileName(Uri uri) {
  if (uri.pathSegments.isEmpty) return '';
  final last = uri.pathSegments.last;
  try {
    return Uri.decodeComponent(last);
  } catch (_) {
    return last;
  }
}

/// Every direct link in a search answer: addresses of video files, and same-site DDL
/// addresses (which answer with the file), from links and click-handlers alike,
/// de-duplicated, in the order the page lists them. Each carries the headers its host
/// wants — the session cookie only goes to Virgil itself, never to a file host.
List<FoundStream> virgilParseResults(String html, {String? base}) {
  final hostBase = base ?? virgilBase;
  final out = <FoundStream>[];
  final seen = <String>{};
  final baseHost = Uri.parse(hostBase).host;

  void add(String raw, String label) {
    final u = raw.trim().replaceAll('&amp;', '&').replaceAll(r'\u0026', '&');
    if (u.isEmpty || u.startsWith('#')) return;
    final Uri uri;
    try {
      uri = Uri.parse(hostBase).resolve(u);
    } catch (_) {
      return;
    }
    final path = uri.path.toLowerCase();
    final isFile = RegExp(r'\.(mkv|mp4|webm|avi|mov|m4v|m3u8|mpd)$').hasMatch(path);
    final isDdlPath = path.contains('/ddl') || path.contains('/download') || path.contains('/file/');
    if (!isFile && !isDdlPath) return;
    final url = uri.toString();
    if (!seen.add(url)) return;
    final name = _virgilFileName(uri);
    final text = label.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    final headers = <String, String>{'User-Agent': sdkUA, 'Referer': '$hostBase/'};
    final cookie = (virgilCookie ?? '').trim();
    if (uri.host == baseHost && cookie.isNotEmpty) headers['Cookie'] = cookie;
    out.add(
      FoundStream(
        url: url,
        server: 'Virgil',
        quality: virgilQualityOf('$name $text'),
        type: path.endsWith('.m3u8')
            ? 'hls'
            : path.endsWith('.mpd')
            ? 'dash'
            : path.endsWith('.mkv')
            ? 'mkv'
            : 'mp4',
        headers: headers,
      ),
    );
  }

  for (final m in RegExp(
    r'''<a\s[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>''',
    caseSensitive: false,
    dotAll: true,
  ).allMatches(html)) {
    add(m.group(1)!, m.group(2) ?? '');
  }
  for (final m in RegExp(
    r'''(?:data-url|data-href|data-link)\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  ).allMatches(html)) {
    add(m.group(1)!, '');
  }
  for (final m in RegExp(
    r'''https?://[^\s"'<>]+\.(?:mkv|mp4|webm|avi|mov|m4v|m3u8)(?:\?[^\s"'<>]*)?''',
    caseSensitive: false,
  ).allMatches(html)) {
    add(m.group(0)!, '');
  }
  return out;
}

/// [all] narrowed to this title: for a film, the links whose names carry its words (and
/// its year when they say), best first by match then by size; for an episode, only the
/// links named for that very episode — a wrong episode is worse than none.
List<FoundStream> virgilForTitle(
  List<FoundStream> all, {
  required String title,
  int? year,
  required bool isTv,
  int? season,
  int? episode,
}) {
  if (all.isEmpty) return const [];
  const stop = {'the', 'and'};
  final words = title
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((w) => w.length > 2 && !stop.contains(w))
      .toList();

  // The file name as words ('Interstellar.2014.2160p.mkv' → 'interstellar 2014 2160p mkv'),
  // so a title word or a year is matched as its own word, never inside another.
  String keyOf(FoundStream f) {
    var name = f.url;
    try {
      name = _virgilFileName(Uri.parse(f.url));
    } catch (_) {}
    if (name.isEmpty) name = f.url;
    return '$name ${f.quality}'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }

  int titleScore(FoundStream f) {
    final k = ' ${keyOf(f)} ';
    var s = 0;
    for (final w in words) {
      if (k.contains(' $w ')) s++;
    }
    return s;
  }

  bool yearMatch(FoundStream f) => year != null && ' ${keyOf(f)} '.contains(' $year ');

  int score(FoundStream f) => titleScore(f) * 2 + (yearMatch(f) ? 1 : 0);

  int strength(FoundStream f) {
    var name = '';
    try {
      name = _virgilFileName(Uri.parse(f.url));
    } catch (_) {}
    return _virgilLines(virgilQualityOf('$name ${f.quality}'));
  }

  if (isTv) {
    final s = (season ?? 1).toString().padLeft(2, '0');
    final e = (episode ?? 1).toString().padLeft(2, '0');
    final tags = ['s${s}e$e', '${season ?? 1}x${episode ?? 1}'];
    var filtered = [for (final f in all) if (tags.any((t) => keyOf(f).contains(t))) f];
    if (filtered.isEmpty) return const [];
    final titled = [for (final f in filtered) if (titleScore(f) > 0) f];
    if (titled.isNotEmpty) filtered = titled;
    filtered.sort((a, b) => strength(b).compareTo(strength(a)));
    return filtered.take(12).toList();
  }

  // A title match is what keeps a link; the year only ranks the matches (a different
  // film of the same year is not this film). No title match anywhere: keep them all.
  final scored = [for (final f in all) if (titleScore(f) > 0) f];
  final pool = scored.isNotEmpty ? scored : [...all];
  pool.sort((a, b) {
    final byScore = score(b).compareTo(score(a));
    return byScore != 0 ? byScore : strength(b).compareTo(strength(a));
  });
  return pool.take(12).toList();
}

/// What the sign-in form wants: its name and password fields, whatever it calls them, and
/// its hidden fields (a token the form carries) to post back with them.
({String userField, String passField, Map<String, String> hidden}) virgilLoginFields(String html) {
  final hidden = <String, String>{};
  String? userField;
  String? passField;

  String attr(String tag, String name) => _virgilAttr(tag, name);

  for (final m in RegExp(r'''<input[^>]+>''', caseSensitive: false).allMatches(html)) {
    final tag = m.group(0)!;
    final name = attr(tag, 'name');
    if (name.isEmpty) continue;
    final type = attr(tag, 'type').toLowerCase();
    final low = name.toLowerCase();
    if (type == 'hidden') {
      hidden[name] = attr(tag, 'value');
    } else if (type == 'password') {
      passField ??= name;
    } else if (userField == null && (low.contains('user') || low == 'name' || low.contains('login') || low.contains('email'))) {
      userField = name;
    }
  }
  return (userField: userField ?? 'name', passField: passField ?? 'password', hidden: hidden);
}

/// Where the sign-in form posts: its own action when it names the sign-in, else `/login`.
String virgilLoginAction(String html, {String? base}) {
  final hostBase = base ?? virgilBase;
  for (final m in RegExp(r'''<form[^>]+action\s*=\s*["']([^"']+)["']''', caseSensitive: false).allMatches(html)) {
    final a = m.group(1)!;
    final l = a.toLowerCase();
    if (l.contains('login') || l.contains('signin') || l.contains('sign-in')) {
      try {
        return Uri.parse(hostBase).resolve(a).toString();
      } catch (_) {}
    }
  }
  return '$hostBase/login';
}

/// The `name=value` pairs in a `Set-Cookie` answer, as one `Cookie` header value.
String virgilCookieFrom(String setCookie) {
  final jar = <String, String>{};
  for (final part in setCookie.split(RegExp(r',(?=[^ ])'))) {
    final pair = part.split(';')[0].split('=');
    if (pair.length >= 2) jar[pair[0].trim()] = pair.sublist(1).join('=').trim();
  }
  return jar.entries.map((e) => '${e.key}=${e.value}').join('; ');
}

/// [url] on Virgil's other host, and that host becomes the one in use; null when [url]
/// is on neither (nothing to fall back to).
String? _virgilOtherHost(String url) {
  if (url.startsWith(virgilSeekBase)) {
    virgilBase = virgilGetBase;
    return '$virgilGetBase${url.substring(virgilSeekBase.length)}';
  }
  if (url.startsWith(virgilGetBase)) {
    virgilBase = virgilSeekBase;
    return '$virgilSeekBase${url.substring(virgilGetBase.length)}';
  }
  return null;
}

/// A request to Virgil, retried once on the other host when the host in use can't be
/// reached at all (a connection failure, or a 5xx answer): the site moved from
/// get.zqpvr.net to seek.zqpvr.net, so either may be the live one on any given day.
Future<http.Response> _virgilFetch(
  String url, {
  String method = 'GET',
  Map<String, String> headers = const {},
  Object? body,
  bool followRedirects = true,
  Duration timeout = const Duration(seconds: 8),
  bool retry = false,
}) async {
  try {
    final r = await fetchRaw(url, method: method, headers: headers, body: body, followRedirects: followRedirects, timeout: timeout);
    if (r.statusCode >= 500 && !retry) {
      final other = _virgilOtherHost(url);
      if (other != null) {
        return _virgilFetch(other, method: method, headers: headers, body: body, followRedirects: followRedirects, timeout: timeout, retry: true);
      }
    }
    return r;
  } catch (e) {
    if (!retry) {
      final other = _virgilOtherHost(url);
      if (other != null) {
        return _virgilFetch(other, method: method, headers: headers, body: body, followRedirects: followRedirects, timeout: timeout, retry: true);
      }
    }
    rethrow;
  }
}

Future<String> _virgilGet(
  String url, {
  String? cookie,
  Duration timeout = const Duration(seconds: 8),
}) async {
  final r = await _virgilFetch(
    url,
    headers: {
      'User-Agent': sdkUA,
      'Referer': '$virgilBase/',
      if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
    },
    timeout: timeout,
  );
  if (r.statusCode >= 500) throw HttpException('Virgil answered ${r.statusCode}', uri: Uri.parse(url));
  if (r.statusCode < 200 || r.statusCode >= 300) return '';
  return utf8.decode(r.bodyBytes, allowMalformed: true);
}

Future<String?> _virgilRToken(String cookie) async {
  final cached = _virgilR;
  if (cached != null && cached.isNotEmpty) return cached;
  try {
    final html = await _virgilGet('$virgilBase/', cookie: cookie);
    _virgilR = virgilExtractR(html);
  } catch (_) {}
  return _virgilR;
}

/// Signs [user] in at Virgil and gives back the session to keep (a `Cookie` header value);
/// the password itself is never kept. Null when Virgil doesn't take the sign-in. Throws
/// when Virgil can't be reached, so a good account is never called a bad one on a bad
/// connection.
Future<String?> virgilSignIn(String user, String pass) async {
  final page = await _virgilFetch(
    '$virgilBase/login',
    headers: const {'User-Agent': sdkUA},
    timeout: const Duration(seconds: 10),
  );
  if (page.statusCode >= 500) throw HttpException('Virgil answered ${page.statusCode}');
  final html = utf8.decode(page.bodyBytes, allowMalformed: true);
  final fields = virgilLoginFields(html);
  final body = Uri(
    queryParameters: {...fields.hidden, fields.userField: user, fields.passField: pass},
  ).query;
  final res = await _virgilFetch(
    virgilLoginAction(html),
    method: 'POST',
    headers: {'User-Agent': sdkUA, 'Content-Type': 'application/x-www-form-urlencoded', 'Referer': '$virgilBase/login'},
    body: body,
    followRedirects: false,
    timeout: const Duration(seconds: 10),
  );
  if (res.statusCode >= 500) throw HttpException('Virgil answered ${res.statusCode}');
  final cookie = virgilCookieFrom(res.headers['set-cookie'] ?? '');
  if (cookie.isEmpty) return null;
  if (!await _virgilSessionWorks(cookie)) return null;
  return cookie;
}

/// Whether [cookie] signs its owner in: the home page answers as signed-in, and a search
/// with whatever `r` it hands out answers with results rather than the sign-in page.
/// Throws when Virgil can't be reached.
Future<bool> _virgilSessionWorks(String cookie) async {
  final home = await _virgilGet('$virgilBase/', cookie: cookie);
  if (home.isEmpty || virgilLooksLoggedOut(home)) return false;
  final r = virgilExtractR(home);
  if (r != null && r.isNotEmpty) _virgilR = r;
  final test = await _virgilGet(virgilSearchUrl(query: 'test', category: 'tv', r: r), cookie: cookie);
  return test.isNotEmpty && !virgilLooksLoggedOut(test);
}

/// Whether [cookie] still signs its owner in. Throws when Virgil can't be reached.
Future<bool> virgilCheck(String cookie) async {
  if (cookie.trim().isEmpty) return false;
  return _virgilSessionWorks(cookie);
}

/// Virgil (seek.zqpvr.net): this title's direct links, from your own Virgil account.
/// Asked only with a session on the device; answers nothing when the session is over.
Future<List<FoundStream>> virgil(FilmQuery q) async {
  final cookie = (virgilCookie ?? '').trim();
  if (cookie.isEmpty) return const [];
  try {
    final meta = await getTmdbMetadata(q.id, q.isTv);
    final title = meta.title.isNotEmpty ? meta.title : meta.originalTitle;
    if (title.isEmpty) return const [];
    final query = virgilSearchQuery(
      title: title,
      year: meta.year,
      isTv: q.isTv,
      season: q.season,
      episode: q.episode,
    );
    final r = await _virgilRToken(cookie);
    for (final category in virgilCategories(q.isTv)) {
      final html = await _virgilGet(
        virgilSearchUrl(query: query, category: category, r: r),
        cookie: cookie,
      );
      if (html.isEmpty) continue;
      if (virgilLooksLoggedOut(html)) return const [];
      final found = virgilForTitle(
        virgilParseResults(html),
        title: title,
        year: meta.year,
        isTv: q.isTv,
        season: q.season,
        episode: q.episode,
      );
      if (found.isNotEmpty) return found;
    }
    return const [];
  } catch (_) {
    return const [];
  }
}
