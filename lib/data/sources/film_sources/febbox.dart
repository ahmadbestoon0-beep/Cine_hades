import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

import 'common.dart';

/// FebBox (febbox.js): films and shows from your own FebBox account. The title is found through
/// Showbox's app API, whose share link names a FebBox folder; the account's "ui" cookie then
/// lists the folder's files and the sizes FebBox has of each. A share whose files sit in a
/// named folder (or a show's season and episode folders) is descended into, and when the
/// share has nothing, your own FebBox drive is searched for a folder or file you added
/// there. The links stream straight in mpv (files) or through the relay (HLS), carrying
/// the referer FebBox's hosts expect and the "ui" cookie only to FebBox/FebCloud hosts.
///
/// Pure Dart, like the other sources: the token is handed in by febbox_account.dart, which
/// keeps it in the keychain.

/// The account's "ui" cookie, once the app has read it. Null: FebBox isn't asked.
String? febboxToken;

/// FebBox can be asked: an account's token is on this device.
bool febboxReady() => (febboxToken ?? '').isNotEmpty;

const _showboxBase = 'https://mbpapi.shegu.net/api/api_client/index/';
const _showboxKey = '123d6cedf626dy54233aa1w6';
const _showboxIv = 'wEiphTn!';
const _showboxAppKey = 'moviebox';
const _showboxDefaults = <String, Object>{
  'CHILD_MODE': '0',
  'APP_VERSION': '11.5',
  'LANG': 'en',
  'PLATFORM': 'android',
  'CHANNEL': 'Website',
  'APPID': '27',
  'VERSION': '129',
  'MEDIUM': 'Website',
};
const _febboxBase = 'https://www.febbox.com';
const _shareBase = 'https://www.showbox.media';
const _appAgent = 'okhttp/3.2.0';
const _febboxHeaders = {'user-agent': sdkUA, 'x-requested-with': 'XMLHttpRequest'};

String _md5(String s) => md5.convert(utf8.encode(s)).toString();

/// febbox.js encryptTripleDES: 3DES in CBC with PKCS7 padding, as base64.
String showboxEncrypt(String text) {
  final cipher = PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(DESedeEngine()))
    ..init(
      true,
      PaddedBlockCipherParameters<CipherParameters, CipherParameters>(
        ParametersWithIV(KeyParameter(Uint8List.fromList(utf8.encode(_showboxKey))), Uint8List.fromList(utf8.encode(_showboxIv))),
        null,
      ),
    );
  return base64.encode(cipher.process(Uint8List.fromList(utf8.encode(text))));
}

/// What Showbox's API is posted for [payload] (febbox.js showboxRequest), up to the random
/// token it ends with.
String showboxForm(Map<String, Object?> payload) {
  final enc = showboxEncrypt(json.encode(payload));
  final body = json.encode({'app_key': _md5(_showboxAppKey), 'verify': _md5('${_md5(_showboxAppKey)}$_showboxKey$enc'), 'encrypt_data': enc});
  return Uri(queryParameters: {
    'data': base64.encode(utf8.encode(body)),
    'appid': '${_showboxDefaults['APPID']}',
    'platform': '${_showboxDefaults['PLATFORM']}',
    'version': '${_showboxDefaults['VERSION']}',
    'medium': '${_showboxDefaults['MEDIUM']}',
  }).query;
}

final _rng = Random.secure();

Future<dynamic> _showbox(String module, Map<String, Object?> params) async {
  final form = showboxForm({
    ..._showboxDefaults,
    'expired_date': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 60 * 60 * 12,
    'module': module,
    ...params,
  });
  final token = [for (var i = 0; i < 16; i++) _rng.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  return fetchJson(
    _showboxBase,
    method: 'POST',
    headers: {'Platform': '${_showboxDefaults['PLATFORM']}', 'Content-Type': 'application/x-www-form-urlencoded', 'User-Agent': _appAgent},
    body: utf8.encode('$form&token$token'),
    timeout: const Duration(seconds: 8),
  );
}

/// febbox.js titleSimilarity.
double febboxTitleMatch(String? a, String? b) {
  String norm(String? s) => (s ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final na = norm(a), nb = norm(b);
  if (na == nb) return 1;
  if (na.contains(nb) || nb.contains(na)) return .85;
  final wordsA = na.split(' ').toSet(), wordsB = nb.split(' ');
  return wordsB.where(wordsA.contains).length / max(wordsA.length, wordsB.length);
}

/// febbox.js parseQuality: FebBox's word for a size ('4K', '1080P', 'ORG') as Cinehades names it.
/// 'Original' is the file as it was uploaded.
String febboxQuality(String? label) {
  final l = (label ?? '').toLowerCase();
  if (l.contains('2160') || l.contains('4k') || l.contains('uhd')) return '4K';
  for (final n in ['1080', '720', '480', '360']) {
    if (l.contains(n)) return '${n}p';
  }
  if (l == 'org' || l.contains('orig')) return 'Original';
  return 'Auto';
}

/// febbox.js parseFebboxQualityHtml: each size FebBox has of a file, as its page lists them.
List<({String url, String quality})> febboxQualities(String html) => [
  for (final m in RegExp(r'<div[^>]*class="file_quality"[^>]*data-url="([^"]+)"[^>]*data-quality="([^"]+)"', caseSensitive: false).allMatches(html))
    (url: m[1]!.replaceAll('&amp;', '&'), quality: m[2]!),
];

/// Who a token belongs to, and how much of the account's traffic is left.
class FebBoxUser {
  const FebBoxUser({required this.name, this.vip = false, this.limitMb = 0, this.usedMb = 0});
  final String name;
  final bool vip;
  final num limitMb;
  final num usedMb;

  num get leftMb => max(0, limitMb - usedMb);

  static String _size(num mb) => mb >= 1024 ? '${(mb / 1024).toStringAsFixed(mb >= 10240 ? 0 : 1)} GB' : '${mb.round()} MB';

  /// 'ayman · VIP · 82 GB of 100 GB left'.
  String get describe => [name, if (vip) 'VIP', if (limitMb > 0) '${_size(leftMb)} of ${_size(limitMb)} left'].join(' · ');
}

/// A token as people paste it: the cookie's value, without "ui=", quotes or the ";" after it.
String febboxTidy(String raw) {
  var t = raw.trim();
  final named = RegExp(r'(?:^|[;\s])ui=([^;\s]+)').firstMatch(t);
  if (named != null) t = named[1]!;
  return t.replaceAll(RegExp('^["\']+|["\';]+\$'), '').trim();
}

/// febbox.js validateFebboxToken: the account [token] belongs to, or null when FebBox doesn't
/// take it (wrong, cut short, or signed out since). Throws when FebBox can't be reached, so a
/// good token is never called a bad one on a bad connection.
Future<FebBoxUser?> febboxUser(String token) async {
  final t = febboxTidy(token);
  if (t.isEmpty) return null;
  final r = await fetchRaw(
    '$_febboxBase/console/user_cards',
    headers: {..._febboxHeaders, 'cookie': 'ui=$t', 'accept': 'application/json, text/javascript, */*; q=0.01'},
    timeout: const Duration(seconds: 8),
  );
  if (r.statusCode >= 500) throw HttpException('FebBox answered ${r.statusCode}');
  if (r.statusCode < 200 || r.statusCode >= 300) return null;
  final dynamic data;
  try {
    data = json.decode(utf8.decode(r.bodyBytes, allowMalformed: true));
  } on FormatException {
    return null; // (its sign-in page, not an answer)
  }
  if (dig(data, ['code']) != 1 || !truthy(dig(data, ['data']))) return null;
  final user = dig(data, ['data', 'user']), flow = dig(data, ['data', 'flow']);
  num n(dynamic v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
  return FebBoxUser(
    name: '${firstTruthy([dig(user, ['username']), dig(user, ['email'])]) ?? 'Your account'}',
    vip: truthy(dig(user, ['is_vip'])),
    limitMb: n(dig(flow, ['traffic_limit_mb'])),
    usedMb: n(dig(flow, ['traffic_usage_mb'])),
  );
}

bool _isDir(dynamic f) {
  if (f is! Map) return false;
  final v = f['is_dir'];
  if (v != null) return v == 1 || v == '1' || v == true;
  // No is_dir (a listing that calls it something else): a folder carries no extension.
  return '${dig(f, ['ext']) ?? ''}'.isEmpty && !_name(f).contains('.');
}

String _name(dynamic f) => '${dig(f, ['file_name']) ?? dig(f, ['name']) ?? ''}'.toLowerCase();

/// The folder of season [s] among [files]: named for it exactly, then with it in its name (as a
/// whole number: "Season 1" is not "Season 10"), then, as febbox.js does, the first folder.
dynamic febboxSeason(List<dynamic> files, int s) =>
    febboxNamedSeason(files, s) ?? files.where(_isDir).firstOrNull;

/// The folder of season [s] among [files] when a folder is actually named for it (exactly
/// "season s"/"sNN", then with it in its name as a whole number); null when none is — the
/// first-folder fallback is febboxSeason's alone, never a guess while descending folders.
dynamic febboxNamedSeason(List<dynamic> files, int s) {
  final dirs = files.where(_isDir).toList();
  final pad = '$s'.padLeft(2, '0');
  final named = RegExp('season\\s*0*$s(?!\\d)');
  return dirs.where((f) => _name(f) == 'season $s' || _name(f) == 's$pad').firstOrNull ??
      dirs.where((f) => named.hasMatch(_name(f))).firstOrNull;
}

/// Episode [e] of season [s] among a season folder's [files]: by its name (s01e05, 1x05,
/// "episode 5", ep05, e05; the number whole, so e01 is not e010), then, as febbox.js does, by
/// its place in the folder.
dynamic febboxEpisode(List<dynamic> files, int s, int e) {
  final list = files.where((f) => !_isDir(f)).toList();
  final ep = '$e'.padLeft(2, '0'), sp = '$s'.padLeft(2, '0');
  final named = RegExp('s${sp}e$ep(?!\\d)|s${s}e$ep(?!\\d)|(?<!\\d)${s}x$ep(?!\\d)|episode\\s*0*$e(?!\\d)|ep$ep(?!\\d)|e$ep(?!\\d)');
  final hit = list.where((f) => named.hasMatch(_name(f))).firstOrNull;
  if (hit != null) return hit;
  list.sort((a, b) => _name(a).compareTo(_name(b)));
  return e >= 1 && e <= list.length ? list[e - 1] : null;
}

/// The size a link starts on, as febbox.js sorts them: 1080p, then 4K, 720p, the original file,
/// and the small ones. The others are in the player's Quality menu.
const _startOrder = ['1080p', '4K', '720p', 'Original', '480p', '360p', 'Auto'];

/// Lists one folder's entries: a share folder's, or your own drive's. [parent] is a
/// folder's `fid` (0 for the top).
typedef FebboxLister = Future<List<dynamic>> Function(Object parent);

const _febboxVideoExts = {'mp4', 'mkv', 'avi', 'webm', 'mov', 'm4v', 'ts', 'm3u8', 'mpd', 'flv', 'wmv'};

/// Whether [f] is a video file (not a folder, not a poster or a sidecar): by its `ext`
/// when FebBox gives one, else by its name's ending.
bool febboxIsVideoFile(dynamic f) {
  if (_isDir(f) || f is! Map) return false;
  final ext = '${dig(f, ['ext']) ?? ''}'.toLowerCase().replaceAll('.', '');
  if (ext.isNotEmpty) return _febboxVideoExts.contains(ext);
  final n = _name(f);
  return _febboxVideoExts.any((e) => n.endsWith('.$e'));
}

/// The file list in a FebBox listing answer, whichever of its shapes the endpoint used
/// (the web's `data.file_list`, the OAuth API's `data` list…). Null when there is none.
List<dynamic>? febboxFileListOf(dynamic r) {
  for (final path in const [
    ['data', 'file_list'],
    ['data', 'list'],
    ['file_list'],
    ['list'],
  ]) {
    final v = dig(r, path);
    if (v is List) return v;
  }
  final data = dig(r, ['data']);
  return data is List ? data : null;
}

/// The headers a FebBox stream link plays with: the referer its host expects, and the
/// account's "ui" cookie only when the link itself lives on a FebBox/FebCloud host (the
/// cookie is never handed to an unrelated file host). The player sends these to mpv
/// (files) or through the relay (HLS), and the probe that checks a link answers uses
/// them too — without them FebBox's hosts refuse the link outright.
Map<String, String> febboxPlaybackHeaders(String url, {required String token, String? referer}) {
  final headers = <String, String>{};
  if (referer != null && referer.isNotEmpty) headers['Referer'] = referer;
  var host = '';
  try {
    host = Uri.parse(url).host.toLowerCase();
  } catch (_) {}
  if (host == 'febbox.com' ||
      host.endsWith('.febbox.com') ||
      host == 'febcloud.com' ||
      host.endsWith('.febcloud.com')) {
    headers['Cookie'] = 'ui=$token';
  }
  return headers;
}

double _febboxMatchScore(String title, int? year, String name, String path) {
  var s = febboxTitleMatch(title, name);
  if (path.isNotEmpty) s += febboxTitleMatch(title, path) * .5;
  if (year != null && '$name $path'.contains('$year')) s += .5;
  return s;
}

/// A film's video files under [list], descending into folders when the top holds none:
/// a share (or a folder you added) whose files sit in a folder named for the film, level
/// by level — the first level that has files is the last one listed, so a flat folder is
/// asked exactly once, as before. Best matches first (discovery order breaks ties, as
/// before), at most three, as the old top-level take had it.
Future<List<dynamic>> febboxMovieFiles(
  FebboxLister list, {
  required String title,
  int? year,
}) async {
  final found = <dynamic>[];
  var frontier = <({Object parent, String path})>[(parent: 0, path: '')];
  final seen = <String>{};
  var visited = 0;
  for (var depth = 0; depth < 4 && visited < 8 && frontier.isNotEmpty; depth++) {
    final next = <({Object parent, String path})>[];
    for (final item in frontier) {
      if (visited >= 8) break;
      if (!seen.add('${item.parent}')) continue;
      visited++;
      List<dynamic> entries;
      try {
        entries = await list(item.parent);
      } catch (_) {
        continue;
      }
      final dirs = <dynamic>[];
      for (final e in entries) {
        if (febboxIsVideoFile(e) && e is Map) {
          final copy = Map<String, dynamic>.from(e);
          copy['_febbox_path'] = item.path;
          found.add(copy);
        } else if (_isDir(e)) {
          dirs.add(e);
        }
      }
      dirs.sort((a, b) {
        final byScore = _febboxMatchScore(title, year, _name(b), '').compareTo(_febboxMatchScore(title, year, _name(a), ''));
        return byScore != 0 ? byScore : _name(a).compareTo(_name(b));
      });
      for (final d in dirs) {
        final fid = dig(d, ['fid']);
        if (fid == null || '$fid'.isEmpty) continue;
        final name = '${dig(d, ['file_name']) ?? dig(d, ['name']) ?? ''}';
        next.add((parent: fid, path: item.path.isEmpty ? name : '${item.path} $name'));
      }
    }
    if (found.isNotEmpty) break;
    frontier = next;
  }
  if (found.isEmpty) return const [];
  final indexed = found.indexed.toList();
  indexed.sort((a, b) {
    final byScore = _febboxMatchScore(
      title,
      year,
      _name(b.$2),
      '${dig(b.$2, ['_febbox_path']) ?? ''}',
    ).compareTo(_febboxMatchScore(title, year, _name(a.$2), '${dig(a.$2, ['_febbox_path']) ?? ''}'));
    return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed.take(3)) e.$2];
}

/// The folder of season [s] under [list], at the top or inside a folder named for the
/// show (the shape an added show folder has). Only a folder actually named for the
/// season counts while descending; the caller falls back to febboxSeason's first folder.
Future<dynamic> febboxSeasonFolder(FebboxLister list, int s) async {
  var frontier = <Object>[0];
  final seen = <String>{};
  var visited = 0;
  for (var depth = 0; depth < 4 && visited < 8 && frontier.isNotEmpty; depth++) {
    final next = <Object>[];
    for (final parent in frontier) {
      if (visited >= 8) break;
      if (!seen.add('$parent')) continue;
      visited++;
      List<dynamic> entries;
      try {
        entries = await list(parent);
      } catch (_) {
        continue;
      }
      final named = febboxNamedSeason(entries, s);
      if (named != null) return named;
      final dirs = entries.where(_isDir).toList()
        ..sort((a, b) {
          final byKind = (_name(a).contains('season') ? 0 : 1).compareTo(_name(b).contains('season') ? 0 : 1);
          return byKind != 0 ? byKind : _name(a).compareTo(_name(b));
        });
      for (final d in dirs) {
        final fid = dig(d, ['fid']);
        if (fid != null && '$fid'.isNotEmpty) next.add(fid);
      }
    }
    frontier = next;
  }
  return null;
}

/// Episode [e] of season [s] under the folder whose id is [seasonParent]: its files, and
/// when they sit in episode folders of their own, the files in those — each file judged
/// by its folder's name with its own (febboxEpisode), so a folder named for the episode
/// counts as much as a file named for it.
Future<dynamic> febboxEpisodeFile(FebboxLister list, Object seasonParent, int s, int e) async {
  final collected = <dynamic>[];
  var frontier = <({Object parent, String prefix})>[(parent: seasonParent, prefix: '')];
  final seen = <String>{};
  var visited = 0;
  for (var depth = 0; depth < 3 && visited < 8 && frontier.isNotEmpty; depth++) {
    final next = <({Object parent, String prefix})>[];
    for (final item in frontier) {
      if (visited >= 8) break;
      if (!seen.add('${item.parent}')) continue;
      visited++;
      List<dynamic> entries;
      try {
        entries = await list(item.parent);
      } catch (_) {
        continue;
      }
      final dirs = <dynamic>[];
      for (final entry in entries) {
        if (febboxIsVideoFile(entry) && entry is Map) {
          final copy = Map<String, dynamic>.from(entry);
          final own = '${dig(entry, ['file_name']) ?? dig(entry, ['name']) ?? ''}';
          copy['file_name'] = item.prefix.isEmpty ? own : '${item.prefix} $own';
          collected.add(copy);
        } else if (_isDir(entry)) {
          dirs.add(entry);
        }
      }
      dirs.sort((a, b) => _name(a).compareTo(_name(b)));
      for (final d in dirs) {
        final fid = dig(d, ['fid']);
        if (fid == null || '$fid'.isEmpty) continue;
        final name = '${dig(d, ['file_name']) ?? dig(d, ['name']) ?? ''}';
        next.add((parent: fid, prefix: item.prefix.isEmpty ? name : '${item.prefix} $name'));
      }
    }
    if (collected.isNotEmpty) break;
    frontier = next;
  }
  if (collected.isEmpty) return null;
  return febboxEpisode(collected, s, e);
}

/// This title's file(s) under [list]: a film's best files (febboxMovieFiles), or the one
/// episode file (its season folder found at any depth, then febboxEpisodeFile). Falls
/// back to febboxSeason's first-folder reading for a layout no folder is named for.
Future<List<dynamic>> febboxTargets(
  FebboxLister list, {
  required bool isTv,
  required String title,
  int? year,
  int? season,
  int? episode,
}) async {
  if (!isTv) return febboxMovieFiles(list, title: title, year: year);
  final s = season ?? 1, e = episode ?? 1;
  final folder = await febboxSeasonFolder(list, s);
  if (folder != null) {
    final fid = dig(folder, ['fid']);
    if (fid == null || '$fid'.isEmpty) return const [];
    final ep = await febboxEpisodeFile(list, fid, s, e);
    return ep == null ? const [] : [ep];
  }
  List<dynamic> top;
  try {
    top = await list(0);
  } catch (_) {
    return const [];
  }
  final legacy = febboxSeason(top, s);
  final fid = legacy == null ? null : dig(legacy, ['fid']);
  if (fid == null || '$fid'.isEmpty) return const [];
  final ep = await febboxEpisodeFile(list, fid, s, e);
  return ep == null ? const [] : [ep];
}

/// Your own FebBox drive's listing of [parent], the web way: the console's file list with
/// the "ui" cookie. Throws when FebBox doesn't answer with a file list.
Future<List<dynamic>> _febboxWebPersonalList(String token, Object parent) async {
  final r = await fetchJson(
    '$_febboxBase/file/file_list?parent_id=$parent&is_html=0',
    headers: {..._febboxHeaders, 'cookie': 'ui=$token', 'referer': '$_febboxBase/'},
    timeout: const Duration(seconds: 5),
  );
  final list = febboxFileListOf(r);
  if (list == null) throw const FormatException('FebBox drive list shape');
  return list;
}

/// Your own FebBox drive's listing of [parent], the open-platform way: module=file_list
/// on api.febbox.com/oauth with the account token as the Bearer credential.
Future<List<dynamic>> _febboxOauthPersonalList(String token, Object parent) async {
  const boundary = '----CinehadesFebboxBoundary7f3a';
  String field(String k, String v) => '--$boundary\r\nContent-Disposition: form-data; name="$k"\r\n\r\n$v\r\n';
  final body =
      field('module', 'file_list') +
      field('parent_id', '$parent') +
      field('page', '1') +
      field('pagelimit', '100') +
      field('order', 'update_desc') +
      '--$boundary--\r\n';
  final r = await fetchJson(
    'https://api.febbox.com/oauth',
    method: 'POST',
    headers: {'Authorization': 'Bearer $token', 'Content-Type': 'multipart/form-data; boundary=$boundary'},
    body: utf8.encode(body),
    timeout: const Duration(seconds: 5),
  );
  final list = febboxFileListOf(r);
  if (list == null) throw const FormatException('FebBox oauth list shape');
  return list;
}

/// Your own FebBox drive's listing of [parent]: the web console first, the OAuth API
/// when the web answer has no file list in it.
Future<List<dynamic>> _febboxPersonalList(String token, Object parent) async {
  try {
    return await _febboxWebPersonalList(token, parent);
  } catch (_) {
    return _febboxOauthPersonalList(token, parent);
  }
}

Future<List<FoundStream>> febbox(FilmQuery q) async {
  final token = febboxTidy(febboxToken ?? '');
  if (token.isEmpty) return const [];
  try {
    final meta = await getTmdbMetadata(q.id, q.isTv);
    final title = meta.title.isNotEmpty ? meta.title : meta.originalTitle;
    if (title.isEmpty) return const [];

    final search = await _showbox('Search5', {'keyword': title, 'type': q.isTv ? 'tv' : 'movie', 'page': 1, 'pagelimit': 10});
    final results = dig(search, ['data']);
    var targets = <dynamic>[];
    String? referer;

    if (results is List && results.isNotEmpty) {
      final wanted = q.isTv ? 2 : 1;
      dynamic best;
      var bestScore = 0.0;
      for (final r in results) {
        var score = febboxTitleMatch(title, str(dig(r, ['title'])));
        score += dig(r, ['box_type']) == wanted ? .2 : -.15;
        if (meta.year != null && truthy(dig(r, ['year'])) && '${dig(r, ['year'])}' == '${meta.year}') score += .15;
        if (score > bestScore) {
          bestScore = score;
          best = r;
        }
      }

      if (best != null && bestScore >= .5) {
        final share = await fetchJson(
          '$_shareBase/index/share_link?id=${dig(best, ['id'])}&type=${firstTruthy([dig(best, ['box_type'])]) ?? wanted}',
          headers: {'User-Agent': _appAgent},
          timeout: const Duration(seconds: 6),
        );
        final shareKey = '${dig(share, ['data', 'link']) ?? ''}'.split('/').last;
        if (shareKey.isNotEmpty) {
          final headers = {..._febboxHeaders, 'cookie': 'ui=$token', 'referer': '$_febboxBase/share/$shareKey'};
          Future<List<dynamic>> shareList(Object parent) async {
            final r = await fetchJson(
              '$_febboxBase/file/file_share_list?share_key=$shareKey&pwd=&parent_id=$parent&is_html=0',
              headers: headers,
              timeout: const Duration(seconds: 8),
            );
            final list = febboxFileListOf(r);
            if (list == null) throw const FormatException('FebBox share list shape');
            return list;
          }

          targets = await febboxTargets(
            shareList,
            isTv: q.isTv,
            title: title,
            year: meta.year,
            season: q.season,
            episode: q.episode,
          );
          if (targets.isNotEmpty) referer = '$_febboxBase/share/$shareKey';
        }
      }
    }

    if (targets.isEmpty) {
      // Nothing the share gave (or Showbox has no close title): look in your own FebBox
      // drive for a folder or file you added there under this title.
      targets = await febboxTargets(
        (parent) => _febboxPersonalList(token, parent),
        isTv: q.isTv,
        title: title,
        year: meta.year,
        season: q.season,
        episode: q.episode,
      );
      if (targets.isNotEmpty) referer = '$_febboxBase/';
    }
    if (targets.isEmpty) return const [];

    final qualityHeaders = <String, String>{
      ..._febboxHeaders,
      'cookie': 'ui=$token',
      if (referer != null) 'referer': referer,
    };
    final hls = <FoundStream>[], files = <FoundStream>[];
    for (final file in targets) {
      try {
        final r = await fetchJson('$_febboxBase/console/video_quality_list?fid=${dig(file, ['fid'])}', headers: qualityHeaders, timeout: const Duration(seconds: 8));
        final sizes = <({String label, String url})>[];
        for (final s in febboxQualities('${dig(r, ['html']) ?? ''}')) {
          if (!s.url.startsWith('http')) continue;
          final label = febboxQuality(s.quality);
          if (s.url.contains('.m3u8')) {
            hls.add(
              FoundStream(
                url: s.url,
                server: 'FebBox',
                quality: label,
                type: 'hls',
                headers: febboxPlaybackHeaders(s.url, token: token, referer: referer),
              ),
            );
          } else if (!sizes.any((x) => x.label == label)) {
            sizes.add((label: label, url: s.url));
          }
        }
        if (sizes.isEmpty) continue;
        final start = ([...sizes]..sort((a, b) => _startOrder.indexOf(a.label).compareTo(_startOrder.indexOf(b.label)))).first;
        files.add(
          FoundStream(
            url: start.url,
            server: 'FebBox',
            quality: start.label,
            type: start.url.toLowerCase().contains('.mkv') ? 'mkv' : 'mp4',
            qualities: sizes.length > 1 ? sizes : const [],
            headers: febboxPlaybackHeaders(start.url, token: token, referer: referer),
          ),
        );
      } catch (_) {}
    }
    return [...hls, ...files];
  } catch (_) {
    return const [];
  }
}
