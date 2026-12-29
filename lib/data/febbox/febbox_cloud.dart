// Your own FebBox account, browsed in VyseTV: the folders you keep there (Movies, Shows, Anime,
// and whatever else), the files inside them, and a link that plays each one.
//
// Listing asks FebBox's Open Platform: POST https://api.febbox.com/oauth with the account's own
// token as a Bearer credential, module=file_list (and create_dir to make a folder). That token is
// the same "ui" value febbox_account.dart keeps in the keychain, and the same one FebBox's web
// console sends as its `ui` cookie.
//
// A link to play a file is asked of the Open Platform first (module=file_get_download_url), and
// then of the console's quality list (www.febbox.com/console/video_quality_list?fid=…, the route
// febbox.dart already reads a share's sizes and qualities from, with the token as the cookie) —
// which is also the answer with HLS renditions in it.
//
// A folder that is empty is an answer, not a failure: only a refusal or an unreachable FebBox
// throws. Nothing here stores the token, and nothing here sends it anywhere but febbox.com.

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../net.dart';
import '../sources/film_sources/common.dart' show dig, fetchRaw, sdkUA;
import 'febbox_app_key.dart';
import '../sources/film_sources/febbox.dart' show febboxQualities, febboxQuality, febboxTidy, febboxToken;

/// FebBox said no, or could not be asked. [message] is what the page shows.
class FebError implements Exception {
  const FebError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// One file or one folder in your FebBox account.
class FebItem {
  const FebItem({
    required this.id,
    required this.name,
    required this.isFolder,
    this.size = 0,
    this.ext = '',
    this.added,
  });

  /// FebBox's own id for it (its `fid`): what lists inside a folder, and what a link is asked for.
  final String id;

  /// Its name as FebBox has it, extension and all.
  final String name;

  final bool isFolder;

  /// In bytes; 0 where FebBox doesn't say (a folder, mostly).
  final int size;

  /// Lower case, without the dot. Empty when the name has none.
  final String ext;

  final DateTime? added;

  /// The video files VyseTV's player opens.
  static const videoExts = {
    'mp4', 'mkv', 'webm', 'avi', 'mov', 'm4v', 'ts', 'm2ts', 'flv', 'wmv', 'mpg', 'mpeg', '3gp', 'm3u8', 'mpd', 'ogv',
  };

  bool get isVideo => !isFolder && videoExts.contains(ext);

  bool get isSubtitle => !isFolder && const {'srt', 'vtt', 'ass', 'ssa', 'sub'}.contains(ext);

  /// The title the player shows: its name without the extension, dots and underscores as spaces.
  String get title {
    var n = name;
    final dot = n.lastIndexOf('.');
    if (dot > 0 && n.length - dot <= 5) n = n.substring(0, dot);
    n = n.replaceAll(RegExp(r'[._]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return n.isEmpty ? name : n;
  }

  /// '1.4 GB', or '' when FebBox gave no size.
  String get sizeLabel {
    final b = size;
    if (isFolder || b <= 0) return '';
    if (b < 1024) return '$b B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    var v = b / 1024;
    var i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(v >= 10 ? 0 : 1)} ${units[i]}';
  }

  /// 'MKV · 1.4 GB': the line under a file's name.
  String get details => [if (ext.isNotEmpty) ext.toUpperCase(), if (sizeLabel.isNotEmpty) sizeLabel].join(' · ');
}

/// One of the three folders the Feb tab puts first.
class FebShelf {
  const FebShelf({required this.id, required this.title, required this.blurb, required this.folderNames});

  /// What the settings and the page know it by.
  final String id;
  final String title;

  /// A line for its card.
  final String blurb;

  /// What people call the folder in FebBox, in the order its root is looked through for one.
  final List<String> folderNames;

  static const movies = FebShelf(
    id: 'movies',
    title: 'Movies',
    blurb: 'Every film in your Movies folder',
    folderNames: ['movies', 'movie', 'films', 'film', 'cinema'],
  );

  static const shows = FebShelf(
    id: 'shows',
    title: 'Shows',
    blurb: 'Series, seasons and episodes',
    folderNames: ['shows', 'show', 'tv shows', 'tv', 'series', 'tv series', 'television'],
  );

  static const anime = FebShelf(
    id: 'anime',
    title: 'Anime',
    blurb: 'Your anime, kept apart',
    folderNames: ['anime', 'animes', 'animation', 'anime shows', 'anime movies'],
  );

  static const all = [movies, shows, anime];

  /// The folder in a root listing that is this shelf: named as one of [folderNames] exactly,
  /// then one with that name in it ("Movies 2026", "My Movies"). Null when there is none.
  FebItem? folderIn(List<FebItem> root) {
    final folders = [for (final f in root) if (f.isFolder) f];
    for (final want in folderNames) {
      for (final f in folders) {
        if (_plain(f.name) == want) return f;
      }
    }
    for (final want in folderNames) {
      for (final f in folders) {
        final n = _plain(f.name);
        if (n.startsWith('$want ') || n.endsWith(' $want') || n.contains(' $want ')) return f;
      }
    }
    return null;
  }

  /// A folder's name as names are compared: lower case, one space between words, no punctuation.
  static String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// A link that plays one file: FebBox's own, signed, and good for a few hours.
class FebLink {
  const FebLink(this.url, {this.hls = false, this.quality = ''});
  final String url;

  /// An HLS playlist (`.m3u8`) rather than a file.
  final bool hls;

  /// '1080p', '4K', 'Original'… when FebBox's console named it.
  final String quality;
}

/// The files of your FebBox account, asked with the token FebBox.signedIn keeps.
abstract final class FebCloud {
  static const _api = 'https://api.febbox.com/oauth';
  static const _web = 'https://www.febbox.com';
  static const _pageLimit = 100;

  /// How many pages of 100 a folder is read up to in one go (FebBox's own page size). A folder
  /// bigger than this shows the first 500 by its newest; the rest is FebBox's to page.
  static const _pages = 5;
  static const _timeout = Duration(seconds: 20);

  /// How long a folder's listing is kept before FebBox is asked again. Uploading to FebBox and
  /// coming back to the tab asks again anyway (the page's Refresh), so this only saves the asks
  /// a page makes as it is opened and closed.
  static const _ttl = Duration(minutes: 3);

  static const _webHeaders = {
    'user-agent': sdkUA,
    'x-requested-with': 'XMLHttpRequest',
    'accept': 'application/json, text/javascript, */*; q=0.01',
  };

  static final _listed = <String, List<FebItem>>{};
  static final _listedAt = <String, DateTime>{};

  /// The access token an app key was exchanged for this run, and when.
  static String? _appToken;
  static DateTime? _appTokenAt;

  /// The account's token, tidied (febbox_account.dart put it there, from the keychain).
  static String get token => febboxTidy(febboxToken ?? '');

  /// Whether there is an account to ask: its token, or an app key FebBox takes.
  static bool get ready => token.isNotEmpty || FebAppKey.saved.value;

  /// Forgets what each folder listed: the next ask is FebBox's again (after a sign-out, a new
  /// folder made here, or a Refresh).
  static void forget() {
    _listed.clear();
    _listedAt.clear();
  }

  /// Forgets the access token an app key was exchanged for (the key itself was changed).
  static void forgetAppToken() {
    _appToken = null;
    _appTokenAt = null;
  }

  /// What is in the folder [parentId] ('0' is the account's root).
  static Future<List<FebItem>> list(String parentId, {bool refresh = false}) async {
    final kept = _listed[parentId], at = _listedAt[parentId];
    if (!refresh && kept != null && at != null && DateTime.now().difference(at) < _ttl) return kept;
    final got = sorted(await _list(parentId));
    _listed[parentId] = got;
    _listedAt[parentId] = DateTime.now();
    return got;
  }

  /// A link that plays [file]. Throws [FebError] when FebBox gives none.
  static Future<FebLink> link(FebItem file) async {
    if (!ready) throw const FebError('Your FebBox account is not signed in');
    if (file.isFolder) throw const FebError('That is a folder, not a film');
    final t = token;
    Object? failure;
    try {
      final data = await _call({'module': 'file_get_download_url', 'fids[]': file.id, 'ip': ''});
      final url = _urlIn(data);
      if (url != null) return FebLink(url, hls: url.contains('.m3u8'));
    } catch (e) {
      failure = e;
    }
    // (its console's quality list is asked with the account's own cookie: only with a token)
    if (t.isNotEmpty) {
      try {
        final r = await fetchRaw(
          '$_web/console/video_quality_list?fid=${file.id}',
          headers: {'cookie': 'ui=$t', ..._webHeaders},
          timeout: _timeout,
        );
        if (r.statusCode >= 200 && r.statusCode < 300) {
          final sizes = [
            for (final s in febboxQualities(utf8.decode(r.bodyBytes, allowMalformed: true)))
              if (s.url.startsWith('http')) s,
          ];
          if (sizes.isNotEmpty) {
            // a file as it was uploaded plays best; a playlist is the next best thing
            final pick = sizes.where((s) => !s.url.contains('.m3u8')).firstOrNull ?? sizes.first;
            return FebLink(pick.url, hls: pick.url.contains('.m3u8'), quality: febboxQuality(pick.quality));
          }
        }
      } catch (e) {
        failure ??= e;
      }
    }
    if (failure is FebError) throw failure;
    throw const FebError("FebBox didn't give a link for that file");
  }

  /// Makes a folder called [name] in [parentId] ('0': the account's root).
  static Future<void> createFolder(String name, {String parentId = '0'}) async {
    if (!ready) throw const FebError('Your FebBox account is not signed in');
    await _call({'module': 'create_dir', 'parent_id': parentId, 'name': name});
    forget();
  }

  // ───────── asking FebBox ─────────

  static Future<List<FebItem>> _list(String parentId) async {
    if (!ready) throw const FebError('Your FebBox account is not signed in');
    final out = <FebItem>[];
    for (var page = 1; page <= _pages; page++) {
      dynamic data;
      try {
        data = await _call({
          'module': 'file_list',
          'parent_id': parentId,
          'page': '$page',
          'pagelimit': '$_pageLimit',
          'order': 'update_desc',
        });
      } on FebError {
        rethrow;
      } catch (_) {
        throw const FebError('FebBox could not be reached. Check your connection and try again.');
      }
      final got = _itemsIn(data);
      out.addAll(got);
      if (page == 1 && got.isEmpty && dig(data, ['data']) == null) {
        // (it answered, but with nothing at all: its sign-in may have lapsed)
        throw const FebError('FebBox sent no files back. If it has been a while, sign in again.');
      }
      // (a short page is the last one)
      if (got.length < _pageLimit) return out;
    }
    return out;
  }

  /// One Open Platform call, with the account's own token when there is one, and with an app
  /// key's access token when FebBox won't take that (or when there is no token at all).
  static Future<dynamic> _call(Map<String, String> form) async {
    Object? failure;
    if (token.isNotEmpty) {
      try {
        return await _post(form, token);
      } catch (e) {
        failure = e;
      }
    }
    String? app;
    try {
      app = await _accessToken();
    } catch (e) {
      failure ??= e;
    }
    if (app != null) {
      try {
        return await _post(form, app);
      } catch (e) {
        failure ??= e;
      }
    }
    if (failure is FebError) throw failure;
    throw const FebError('Your FebBox account is not signed in');
  }

  /// The access token an app key is good for (the Open Platform's own way in). Kept for ten
  /// hours of this run; null when no key is saved.
  static Future<String?> _accessToken() async {
    final key = await FebAppKey.read();
    if (key == null) return null;
    final kept = _appToken, at = _appTokenAt;
    if (kept != null && at != null && DateTime.now().difference(at) < const Duration(hours: 10)) return kept;
    final t = await _tokenFor(key.$1, key.$2);
    _appToken = t;
    _appTokenAt = DateTime.now();
    return t;
  }

  /// Whether FebBox gives an access token for this client id and secret (the app key box's
  /// check, before one is saved). Throws [FebError] when it says why not.
  static Future<bool> checkAppKey(String clientId, String clientSecret) async {
    if (clientId.trim().isEmpty || clientSecret.trim().isEmpty) return false;
    await _tokenFor(clientId.trim(), clientSecret.trim());
    return true;
  }

  /// POST https://api.febbox.com/oauth/token: a client id and secret for an access token.
  static Future<String> _tokenFor(String clientId, String clientSecret) async {
    final request = http.Request('POST', Uri.parse('$_api/token'))
      ..headers.addAll({'accept': 'application/json', 'user-agent': sdkUA})
      ..bodyFields = {'client_id': clientId, 'client_secret': clientSecret, 'grant_type': 'client_credentials'};
    final sent = await netClient.send(request).timeout(_timeout);
    final res = await http.Response.fromStream(sent).timeout(_timeout);
    final data = _decode(res.bodyBytes);
    final t = '${dig(data, ['data', 'access_token']) ?? ''}'.trim();
    if (t.isEmpty) {
      final msg = '${dig(data, ['msg']) ?? ''}'.trim();
      throw FebError(msg.isEmpty ? 'FebBox would not take that app key' : msg);
    }
    return t;
  }

  /// One Open Platform call: a multipart form, the account's token as a Bearer credential.
  static Future<dynamic> _post(Map<String, String> form, String t) async {
    final request = http.MultipartRequest('POST', Uri.parse(_api))
      ..headers.addAll({'authorization': 'Bearer $t', 'user-agent': sdkUA, 'accept': 'application/json'})
      ..fields.addAll(form);
    final sent = await netClient.send(request).timeout(_timeout);
    final res = await http.Response.fromStream(sent).timeout(_timeout);
    final data = _decode(res.bodyBytes);
    // its words for yes are 0 and 1; an answer without a code that has data is one too
    final code = dig(data, ['code']);
    final ok = code == 0 || code == 1 || (code == null && dig(data, ['data']) != null);
    if (!ok) {
      final msg = '${dig(data, ['msg']) ?? ''}'.trim();
      throw FebError(msg.isEmpty ? 'FebBox turned that down' : msg);
    }
    return data;
  }

  static dynamic _decode(List<int> bytes) {
    final text = utf8.decode(bytes, allowMalformed: true);
    try {
      return json.decode(text);
    } on FormatException {
      // its sign-in page instead of an answer: the token is no longer good
      throw const FebError('FebBox sent a sign-in page instead of an answer. Sign in again');
    }
  }

  static List<FebItem> _itemsIn(dynamic data) {
    final raw = dig(data, ['data', 'file_list']) ?? (dig(data, ['data']) is List ? dig(data, ['data']) : null) ?? (data is List ? data : null);
    final out = <FebItem>[];
    if (raw is List) {
      for (final one in raw) {
        final item = _item(one);
        if (item != null) out.add(item);
      }
    }
    return out;
  }

  static FebItem? _item(dynamic raw) {
    if (raw is! Map) return null;
    final id = '${raw['fid'] ?? raw['id'] ?? raw['file_id'] ?? ''}'.trim();
    final name = '${raw['file_name'] ?? raw['name'] ?? raw['title'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final dir = raw['is_dir'];
    final isFolder = dir == 1 || dir == '1' || dir == true;
    final extRaw = '${raw['ext'] ?? ''}'.trim().replaceFirst(RegExp(r'^\.'), '').toLowerCase();
    return FebItem(
      id: id,
      name: name,
      isFolder: isFolder,
      size: _int(raw['file_size'] ?? raw['size']),
      ext: extRaw.isNotEmpty ? extRaw : (name.contains('.') ? name.split('.').last.toLowerCase() : ''),
      added: _time(raw['add_time'] ?? raw['file_update_time'] ?? raw['update_time']),
    );
  }

  static String? _urlIn(dynamic data) {
    final list = dig(data, ['data']);
    final raws = list is Map ? [list] : (list is List ? list : const []);
    for (final raw in raws) {
      final url = '${dig(raw, ['download_url']) ?? dig(raw, ['url']) ?? dig(raw, ['play_url']) ?? ''}'.trim();
      if (url.startsWith('http')) return url;
    }
    return null;
  }

  static int _int(dynamic v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim()) ?? 0;
    return 0;
  }

  static DateTime? _time(dynamic v) {
    if (v is num) {
      final n = v.toInt();
      if (n <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(n > 100000000000 ? n : n * 1000);
    }
    if (v is String) {
      final s = v.trim();
      if (s.isEmpty) return null;
      final n = int.tryParse(s);
      if (n != null) return _time(n);
      return DateTime.tryParse(s.replaceFirst(' ', 'T'));
    }
    return null;
  }

  // ───────── the order they are shown in ─────────

  /// Folders first, then files; each by name, numbers by their value ("Episode 2" before 10).
  static List<FebItem> sorted(List<FebItem> items) => [...items]..sort(_order);

  static int _order(FebItem a, FebItem b) {
    if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
    return _natural(a.name.toLowerCase(), b.name.toLowerCase());
  }

  static int _natural(String a, String b) {
    var i = 0, j = 0;
    while (i < a.length && j < b.length) {
      final ca = a.codeUnitAt(i), cb = b.codeUnitAt(j);
      if (_digit(ca) && _digit(cb)) {
        var x = i;
        while (x < a.length && _digit(a.codeUnitAt(x))) {
          x++;
        }
        var y = j;
        while (y < b.length && _digit(b.codeUnitAt(y))) {
          y++;
        }
        final na = int.tryParse(a.substring(i, x)) ?? 0;
        final nb = int.tryParse(b.substring(j, y)) ?? 0;
        if (na != nb) return na.compareTo(nb);
        i = x;
        j = y;
        continue;
      }
      if (ca != cb) return ca.compareTo(cb);
      i++;
      j++;
    }
    return (a.length - i).compareTo(b.length - j);
  }

  static bool _digit(int c) => c >= 48 && c <= 57;
}
