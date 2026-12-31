// VidSrc (vidsrc.sh / vidsrc.mov, the SDK's vidsrcmov.js): films and shows from VidSrc's
// own servers, at up to 1080p, as HLS playlists the player opens like any other source's
// (quality variants from each master playlist, external subtitles attachable in the player).
//
// The chain, as the SDK walks it: the vidsrc.sh embed page hands over an iframe on the
// current embed host; vs_src.php names the landing page on that host; the landing page
// names the player page; the player page carries window.CONFIG (its API address and a
// short-lived apiToken). The API returns the stream URLs encrypted: a base64 blob whose
// first 12 bytes are a ChaCha20 nonce, the rest the URLs under a 32-byte key. The SDK runs
// the site's WebAssembly module to undo that; Dart has no WASM runtime, so the key is
// recovered instead, the way the site's own player ships it: often it is in the API
// answer's metadata, and when it is not, the module's data section holds two 32-byte
// blocks whose XOR is the key, at the two offsets its own bytecode reads them from.
// Plain ChaCha20 (counter from 0) is reimplemented below against that layout.
//
// Titles whose player page carries no apiToken but a slider CAPTCHA instead (the site's
// "cold" titles: a browser solves it) answer nothing here — there is no token to ask the
// API with, and no other source is affected: this one simply comes back empty for them.
//
// The stream API may live on a rotating "pool" host (named by the player page, else by
// the API's own metadata): the SDK asks the pool first and falls back to data.vidsrc.sh
// with a freshly-read token when the pool answer is no good, and so does this port —
// the pool's answer is the one carrying the gen_token its generate.php accepts.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'common.dart';

const _vsUa = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36';
const _vsMovBase = 'https://vidsrc.mov';
const _vsShBase = 'https://vidsrc.sh';
const _vsDataHost = 'data.vidsrc.sh';

String? _vsIframeSrc(String html) => RegExp(r'''<iframe[^>]+src=["']([^"']+)["']''', caseSensitive: false).firstMatch(html)?.group(1);

String? _vsPlayerPath(String html, String origin) {
  final m = RegExp(r'''["']((?:https?://[^"']+)?/embed/player/[^"']+)["']''', caseSensitive: false).firstMatch(html);
  if (m == null) return null;
  final raw = m.group(1)!.replaceAll(r'\/', '/');
  return raw.startsWith('http') ? raw : '$origin${raw.startsWith('/') ? '' : '/'}$raw';
}

/// The player page's window.CONFIG: brace-counted out of the script (strings respected),
/// with the SDK's field-by-field fallback.
Map<String, dynamic>? _vsExtractConfig(String html) {
  final marker = html.indexOf('window.CONFIG');
  if (marker != -1) {
    final start = html.indexOf('{', marker);
    if (start != -1) {
      var depth = 0;
      var inStr = false;
      var escaped = false;
      for (var i = start; i < html.length; i++) {
        final ch = html[i];
        if (escaped) {
          escaped = false;
          continue;
        }
        if (ch == r'\') {
          escaped = true;
          continue;
        }
        if (ch == '"') {
          inStr = !inStr;
          continue;
        }
        if (inStr) continue;
        if (ch == '{') depth++;
        if (ch == '}') {
          depth--;
          if (depth == 0) {
            try {
              final v = json.decode(html.substring(start, i + 1));
              if (v is Map<String, dynamic>) return v;
            } catch (_) {}
            break;
          }
        }
      }
    }
  }
  String field(String name) => RegExp(r'"' + name + r'"\s*:\s*"([^"]+)"').firstMatch(html)?.group(1)?.replaceAll(r'\/', '/') ?? '';
  return {
    'apiToken': field('apiToken'),
    'api': field('api'),
    'streamBase': field('streamBase'),
    'streamApiHost': field('streamApiHost'),
  };
}

String _vsCfg(Map<String, dynamic> cfg, String key) {
  final v = cfg[key];
  return v is String ? v : '';
}

/// A minted token by its shape: a JWT (base64url, so it opens with eyJ) of real
/// length. Error pages and rate-limit apologies are shorter and plainer; stamping one
/// of those would only break the link, so they are not accepted as tokens.
bool _vsLooksJwt(String token) => token.startsWith('eyJ') && token.length > 150 && !token.contains('<');

/// A token out of a generate.php answer: a JSON field, else the trimmed text itself.
String _vsParseToken(String text) {
  final t = text.trim();
  if (t.isEmpty) return '';
  if (t.startsWith('{') || t.startsWith('[')) {
    try {
      final j = json.decode(t);
      if (j is String) return j.isNotEmpty ? j : t;
      if (j is Map) {
        for (final k in const ['token', 'data', 'string', 'result']) {
          final v = j[k];
          if (v is String && v.isNotEmpty) return v;
        }
      }
    } catch (_) {}
    return t;
  }
  return t;
}

String _vsApplyToken(String url, String token) {
  if (token.isEmpty) return url;
  if (url.contains('__TOKEN__')) return url.split('__TOKEN__').join(token);
  if (url.contains('?token=') || url.contains('&token=')) return url;
  return '$url${url.contains('?') ? '&' : '?'}token=${Uri.encodeQueryComponent(token)}';
}

String _vsSwapHost(String urlStr, String host) {
  if (host.isEmpty) return urlStr;
  try {
    return Uri.parse(urlStr).replace(host: host).toString();
  } catch (_) {
    return urlStr;
  }
}

String _vsWithApiToken(String urlStr, String apiToken) {
  if (apiToken.isEmpty) return urlStr;
  return '$urlStr${urlStr.contains('?') ? '&' : '?'}api_token=${Uri.encodeQueryComponent(apiToken)}';
}

/// Base64 the tolerant way (JS Buffer.from(x, 'base64') accepts -_ and missing padding).
List<int> _vsB64(String s) {
  var t = s.replaceAll('-', '+').replaceAll('_', '/');
  while (t.length % 4 != 0) {
    t += '=';
  }
  return base64.decode(t);
}

// ── ChaCha20 (the stream_urls cipher: 12-byte nonce prefix, counter from 0) ──

int _vsLoad32(List<int> b, int off) => b[off] | (b[off + 1] << 8) | (b[off + 2] << 16) | (b[off + 3] << 24);

Uint8List _vsChaChaBlock(List<int> key, List<int> nonce, int counter) {
  final x = List<int>.filled(16, 0);
  x[0] = 0x61707865;
  x[1] = 0x3320646e;
  x[2] = 0x79622d32;
  x[3] = 0x6b206574;
  for (var i = 0; i < 8; i++) {
    x[4 + i] = _vsLoad32(key, i * 4);
  }
  x[12] = counter & 0xffffffff;
  x[13] = _vsLoad32(nonce, 0);
  x[14] = _vsLoad32(nonce, 4);
  x[15] = _vsLoad32(nonce, 8);
  final start = List<int>.from(x);

  void qr(int a, int b, int c, int d) {
    x[a] = (x[a] + x[b]) & 0xffffffff;
    x[d] = ((x[d] ^ x[a]) << 16 | (x[d] ^ x[a]) >> 16) & 0xffffffff;
    x[c] = (x[c] + x[d]) & 0xffffffff;
    x[b] = ((x[b] ^ x[c]) << 12 | (x[b] ^ x[c]) >> 20) & 0xffffffff;
    x[a] = (x[a] + x[b]) & 0xffffffff;
    x[d] = ((x[d] ^ x[a]) << 8 | (x[d] ^ x[a]) >> 24) & 0xffffffff;
    x[c] = (x[c] + x[d]) & 0xffffffff;
    x[b] = ((x[b] ^ x[c]) << 7 | (x[b] ^ x[c]) >> 25) & 0xffffffff;
  }

  for (var i = 0; i < 10; i++) {
    qr(0, 4, 8, 12);
    qr(1, 5, 9, 13);
    qr(2, 6, 10, 14);
    qr(3, 7, 11, 15);
    qr(0, 5, 10, 15);
    qr(1, 6, 11, 12);
    qr(2, 7, 8, 13);
    qr(3, 4, 9, 14);
  }
  final out = Uint8List(64);
  for (var i = 0; i < 16; i++) {
    var v = (x[i] + start[i]) & 0xffffffff;
    for (var j = 0; j < 4; j++) {
      out[i * 4 + j] = v & 0xff;
      v >>= 8;
    }
  }
  return out;
}

/// [ciphertext] (nonce || ChaCha20 stream) under [key] (32 bytes), or null when it
/// doesn't come out as URLs.
List<String>? _vsDecryptUrlsWith(List<int> ciphertext, List<int> key) {
  if (ciphertext.length < 12 || key.length != 32) return null;
  final plain = Uint8List.fromList(ciphertext.sublist(12));
  final nonce = ciphertext.sublist(0, 12);
  for (var off = 0, counter = 0; off < plain.length; off += 64, counter++) {
    final block = _vsChaChaBlock(key, nonce, counter);
    final n = plain.length - off < 64 ? plain.length - off : 64;
    for (var i = 0; i < n; i++) {
      plain[off + i] ^= block[i];
    }
  }
  final text = utf8.decode(plain, allowMalformed: true);
  if (!text.trimLeft().startsWith('http://') && !text.trimLeft().startsWith('https://')) return null;
  return [for (final line in text.split('\n')) if (line.trim().isNotEmpty) line.trim()];
}

/// A 32-byte key out of a metadata value: 64 hex chars, or base64 of exactly 32 bytes.
List<int>? _vsKeyBytes(dynamic v) {
  if (v is! String) return null;
  final s = v.trim();
  if (s.isEmpty) return null;
  if (RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(s)) {
    return [for (var i = 0; i < 32; i++) int.parse(s.substring(i * 2, i * 2 + 2), radix: 16)];
  }
  try {
    final b = _vsB64(s);
    return b.length == 32 ? b : null;
  } catch (_) {
    return null;
  }
}

List<int> _vsXor(List<int> a, List<int> b) => [for (var i = 0; i < 32; i++) a[i] ^ b[i]];

// ── Reading the key blocks out of the site's WASM module (its data section) ──

class _VsBlock {
  const _VsBlock(this.offset, this.bytes);
  final int offset;
  final List<int> bytes;
}

({int value, int offset})? _vsUnsignedLeb(List<int> b, int off) {
  var value = 0;
  var shift = 0;
  var o = off;
  while (o < b.length) {
    final byte = b[o++];
    value |= (byte & 0x7f) << shift;
    shift += 7;
    if ((byte & 0x80) == 0) return (value: value, offset: o);
    if (shift > 63) return null;
  }
  return null;
}

({int value, int offset})? _vsSignedLeb(List<int> b, int off) {
  var value = 0;
  var shift = 0;
  var o = off;
  var byte = 0;
  do {
    if (o >= b.length) return null;
    byte = b[o++];
    value |= (byte & 0x7f) << shift;
    shift += 7;
    if (shift > 70) return null;
  } while ((byte & 0x80) != 0);
  if (shift < 64 && (byte & 0x40) != 0) value |= -(1 << shift);
  return (value: value, offset: o);
}

/// `i32.const <offset> end` at [off]: the offset and where the next segment part starts.
(int, int)? _vsOffsetExpr(List<int> b, int off, int end) {
  if (off >= end || off >= b.length || b[off] != 0x41) return null;
  final r = _vsUnsignedLeb(b, off + 1);
  if (r == null || r.offset >= end || r.offset >= b.length || b[r.offset] != 0x0b) return null;
  return (r.value, r.offset + 1);
}

/// The module's data section as 32-byte blocks at their memory offsets.
List<_VsBlock> _vsDataBlocks(List<int> wasm) {
  if (wasm.length < 8 || wasm[0] != 0x00 || wasm[1] != 0x61 || wasm[2] != 0x73 || wasm[3] != 0x6d) return const [];
  final blocks = <_VsBlock>[];
  var sectionOffset = 8;
  while (sectionOffset < wasm.length) {
    final sectionId = wasm[sectionOffset++];
    final sizeR = _vsUnsignedLeb(wasm, sectionOffset);
    if (sizeR == null) break;
    sectionOffset = sizeR.offset;
    var sectionEnd = sectionOffset + sizeR.value;
    if (sectionEnd > wasm.length) sectionEnd = wasm.length;
    if (sectionId == 11) {
      var off = sectionOffset;
      final countR = _vsUnsignedLeb(wasm, off);
      if (countR == null) break;
      off = countR.offset;
      for (var i = 0; i < countR.value && off < sectionEnd; i++) {
        final flagsR = _vsUnsignedLeb(wasm, off);
        if (flagsR == null) break;
        off = flagsR.offset;
        final flags = flagsR.value;
        var segOffset = 0;
        var failed = false;
        if (flags == 0) {
          final r = _vsOffsetExpr(wasm, off, sectionEnd);
          if (r == null) {
            failed = true;
          } else {
            segOffset = r.$1;
            off = r.$2;
          }
        } else if (flags == 2) {
          final memR = _vsUnsignedLeb(wasm, off);
          if (memR == null) {
            failed = true;
          } else {
            off = memR.offset;
            final r = _vsOffsetExpr(wasm, off, sectionEnd);
            if (r == null) {
              failed = true;
            } else {
              segOffset = r.$1;
              off = r.$2;
            }
          }
        } else if (flags != 1) {
          failed = true; // an unknown segment kind: stop reading this section
        }
        if (failed) break;
        final lenR = _vsUnsignedLeb(wasm, off);
        if (lenR == null) break;
        off = lenR.offset;
        var bytesEnd = off + lenR.value;
        if (bytesEnd > sectionEnd) bytesEnd = sectionEnd;
        final bytes = wasm.sublist(off, bytesEnd);
        off = bytesEnd;
        if (flags == 1) continue; // passive segment: no memory offset to place it at
        if (bytes.length >= 32) {
          for (var bo = 0; bo + 32 <= bytes.length; bo += 32) {
            blocks.add(_VsBlock(segOffset + bo, bytes.sublist(bo, bo + 32)));
          }
        }
      }
    }
    sectionOffset = sectionEnd;
  }
  return blocks;
}

/// The two memory offsets the module's ChaCha code reads its key blocks from: an
/// `i32.const 0`, a load, an `i32.const <second>`, another load, then an xor (0x73).
({int first, int second})? _vsKeyOffsets(List<int> wasm) {
  var off = 0;
  while (off + 12 < wasm.length) {
    if (wasm[off] != 0x41) {
      off++;
      continue;
    }
    final first = _vsSignedLeb(wasm, off + 1);
    if (first == null || first.value != 0 || first.offset >= wasm.length || wasm[first.offset] != 0x28) {
      off++;
      continue;
    }
    var cursor = first.offset + 1;
    final align1 = _vsUnsignedLeb(wasm, cursor);
    if (align1 == null) break;
    cursor = align1.offset;
    final off1 = _vsUnsignedLeb(wasm, cursor);
    if (off1 == null) break;
    cursor = off1.offset;
    if (cursor >= wasm.length || wasm[cursor] != 0x41) {
      off++;
      continue;
    }
    final second = _vsSignedLeb(wasm, cursor + 1);
    if (second == null) break;
    cursor = second.offset;
    if (cursor >= wasm.length || wasm[cursor] != 0x28) {
      off++;
      continue;
    }
    cursor++;
    final align2 = _vsUnsignedLeb(wasm, cursor);
    if (align2 == null) break;
    cursor = align2.offset;
    final off2 = _vsUnsignedLeb(wasm, cursor);
    if (off2 == null) break;
    cursor = off2.offset;
    if (cursor < wasm.length && wasm[cursor] == 0x73) return (first: first.value, second: second.value);
    off++;
  }
  return null;
}

/// The module bytes the API answer points at: inline base64, or its wasm_url.
Future<List<int>?> _vsWasmBytes(dynamic json, Map<String, String> headers) async {
  final vs = dig(json, ['vs']);
  if (vs is! Map) return null;
  final inline = vs['wasm'];
  if (inline is String && inline.isNotEmpty) {
    try {
      return _vsB64(inline);
    } catch (_) {
      return null;
    }
  }
  final url = vs['wasm_url'];
  if (url is! String || url.isEmpty) return null;
  final full = url.startsWith('http') ? url : 'https://$_vsDataHost/${url.replaceFirst(RegExp(r'^/+'), '')}';
  try {
    final r = await fetchRaw(full, headers: headers, timeout: const Duration(seconds: 9));
    if (r.statusCode < 200 || r.statusCode >= 300 || r.bodyBytes.isEmpty) return null;
    return r.bodyBytes;
  } catch (_) {
    return null;
  }
}

/// The API answer's stream URLs in the clear: already plain, or decrypted with the key
/// from its metadata, else recovered from the WASM module (the scanned pair first, then
/// each block alone, then the zero block against the usual offsets, then every pair).
Future<List<String>> _vsStreamUrls(dynamic json, Map<String, String> headers) async {
  final data = dig(json, ['data']);
  final raw = data is Map ? data['stream_urls'] : null;
  if (raw is List) {
    return [for (final e in raw) if (e is String && e.isNotEmpty) e];
  }
  if (raw is! String || raw.isEmpty) return const [];
  final List<int> cipher;
  try {
    cipher = _vsB64(raw);
  } catch (_) {
    return const [];
  }
  if (cipher.length < 12) return const [];

  for (final path in const [
    ['key'],
    ['decryption_key'],
    ['decryptionKey'],
    ['vs', 'key'],
    ['vs', 'decryption_key'],
    ['vs', 'decryptionKey'],
    ['data', 'key'],
    ['data', 'decryption_key'],
    ['data', 'decryptionKey'],
  ]) {
    final key = _vsKeyBytes(dig(json, path));
    if (key == null) continue;
    final urls = _vsDecryptUrlsWith(cipher, key);
    if (urls != null) return urls;
  }

  final wasm = await _vsWasmBytes(json, headers);
  if (wasm == null) return const [];
  final blocks = _vsDataBlocks(wasm);
  if (blocks.isEmpty) return const [];

  List<String>? tryKey(List<int> key) => _vsDecryptUrlsWith(cipher, key);

  final offsets = _vsKeyOffsets(wasm);
  if (offsets != null) {
    _VsBlock? at(int offset) {
      for (final b in blocks) {
        if (b.offset == offset) return b;
      }
      return null;
    }

    final a = at(offsets.first);
    final b = at(offsets.second);
    if (a != null && b != null) {
      final urls = tryKey(_vsXor(a.bytes, b.bytes));
      if (urls != null) return urls;
    }
  }
  for (final block in blocks) {
    final urls = tryKey(block.bytes);
    if (urls != null) return urls;
  }
  _VsBlock? zero;
  for (final b in blocks) {
    if (b.offset == 0) zero = b;
  }
  if (zero != null) {
    for (final pairOffset in const [512, 768, 2944, 3456, 3584, 3840]) {
      for (final b in blocks) {
        if (b.offset != pairOffset) continue;
        final urls = tryKey(_vsXor(zero.bytes, b.bytes));
        if (urls != null) return urls;
      }
    }
  }
  for (var i = 0; i < blocks.length; i++) {
    for (var j = i + 1; j < blocks.length; j++) {
      final urls = tryKey(_vsXor(blocks[i].bytes, blocks[j].bytes));
      if (urls != null) return urls;
    }
  }
  return const [];
}

Future<dynamic> _vsTryJson(String url, Map<String, String> headers) async {
  try {
    return await fetchJson(url, headers: headers, timeout: const Duration(seconds: 10));
  } catch (_) {
    return null;
  }
}

bool _vsApiOk(dynamic json) {
  if (json is! Map) return false;
  final st = json['status_code'] ?? json['status'];
  if (st == null) return dig(json, ['data', 'stream_urls']) != null;
  return '$st' == '200';
}

/// A stream answer worth decrypting: the API's ok and the URLs actually there. The SDK
/// retries on the data host when either is missing, not only on a bad status.
bool _vsStreamOk(dynamic json) => _vsApiOk(json) && dig(json, ['data', 'stream_urls']) != null;

int _vsLinesOf(String quality) => quality == '4K' ? 2160 : (int.tryParse(quality.replaceAll('p', '')) ?? 0);

/// The ChaCha20 block above, for tests (checked against the RFC 8439 vector there).
@visibleForTesting
Uint8List vidsrcChaChaBlock(List<int> key, List<int> nonce, int counter) => _vsChaChaBlock(key, nonce, counter);

/// [streamJson]'s stream URLs in the clear, for tests (a made-up API answer and WASM
/// module, no network: the module is inline base64 in the answer, as the API sends it).
@visibleForTesting
Future<List<String>> vidsrcStreamUrls(dynamic streamJson, Map<String, String> headers) => _vsStreamUrls(streamJson, headers);

/// Whether [token] is shaped like a minted JWT, for tests.
@visibleForTesting
bool vidsrcLooksJwt(String token) => _vsLooksJwt(token);

/// vidsrcmov.js (vidsrc.sh / vidsrc.mov): the title's playlist URLs from VidSrc's servers,
/// each stamped with its host's token and expanded to its master's qualities.
Future<List<FoundStream>> vidsrcmov(FilmQuery q) async {
  const uaHeaders = {'User-Agent': _vsUa};
  try {
    final isTv = q.hasEpisode;
    final movUrl = isTv ? '$_vsMovBase/embed/tv/${q.id}/${q.season}/${q.episode}' : '$_vsMovBase/embed/movie/${q.id}';
    final movHtml = await fetchText(movUrl, headers: uaHeaders, timeout: const Duration(seconds: 8));

    final shIframeUrl =
        _vsIframeSrc(movHtml) ??
        (isTv ? '$_vsShBase/embed/tv/${q.id}/${q.season}-${q.episode}' : '$_vsShBase/embed/movie/${q.id}/');
    try {
      await fetchText(shIframeUrl, headers: const {'User-Agent': _vsUa, 'Referer': '$_vsMovBase/'}, timeout: const Duration(seconds: 8));
    } catch (_) {}

    final vsSrcUrl = isTv
        ? '$_vsShBase/vs_src.php?type=tv&id=${q.id}&season=${q.season}&episode=${q.episode}'
        : '$_vsShBase/vs_src.php?type=movie&id=${q.id}';
    final vsSrcData = await fetchJson(vsSrcUrl, headers: const {'User-Agent': _vsUa, 'Referer': '$_vsShBase/'}, timeout: const Duration(seconds: 8));
    final landingUrl = dig(vsSrcData, ['src']);
    if (landingUrl is! String || landingUrl.isEmpty) return const [];
    final embedOrigin = Uri.parse(landingUrl).origin;

    final landingHtml = await fetchText(landingUrl, headers: const {'User-Agent': _vsUa, 'Referer': '$_vsShBase/'}, timeout: const Duration(seconds: 8));
    final playerUrl = _vsPlayerPath(landingHtml, embedOrigin);
    if (playerUrl == null) return const [];

    Future<Map<String, dynamic>?> playerConfig() async {
      try {
        final html = await fetchText(playerUrl, headers: {'User-Agent': _vsUa, 'Referer': '$embedOrigin/'}, timeout: const Duration(seconds: 8));
        return _vsExtractConfig(html);
      } catch (_) {
        return null;
      }
    }

    final cfg = await playerConfig();
    if (cfg == null) return const [];

    final apiHeaders = <String, String>{
      'Accept': 'application/json',
      'User-Agent': _vsUa,
      'Origin': embedOrigin,
      'Referer': '$embedOrigin/',
    };

    final streamBase = _vsCfg(cfg, 'streamBase');
    final cfgApi = _vsCfg(cfg, 'api');
    var baseApiUrl = isTv
        ? '${streamBase.isNotEmpty ? streamBase : 'https://$_vsDataHost/api.php?type=tv&tmdb=${q.id}'}&season=${q.season}&episode=${q.episode}&stream_urls'
        : (cfgApi.isNotEmpty ? cfgApi : 'https://$_vsDataHost/api.php?type=movie&tmdb=${q.id}&stream_urls');
    if (!baseApiUrl.contains('stream_urls')) {
      baseApiUrl = '$baseApiUrl${baseApiUrl.contains('?') ? '&' : '?'}stream_urls';
    }

    // The pool host, when the API lives on one: the player page names it, else the
    // metadata call (the same address without stream_urls) does.
    var poolHost = _vsCfg(cfg, 'streamApiHost');
    if (poolHost.isEmpty) {
      final metaUrl = baseApiUrl
          .replaceAll(RegExp(r'&stream_urls(?:=)?(?=&|$)'), '')
          .replaceAll(RegExp(r'\?stream_urls(?:=)?$'), '');
      final metaHost = dig(await _vsTryJson(metaUrl, apiHeaders), ['data', 'stream_urls_api_host']);
      if (metaHost is String) poolHost = metaHost;
    }

    var streamJson = await _vsTryJson(_vsWithApiToken(_vsSwapHost(baseApiUrl, poolHost), _vsCfg(cfg, 'apiToken')), apiHeaders);
    if (!_vsStreamOk(streamJson)) {
      // Once more, on the data host, with a freshly-read token (the pool may be down, or
      // the first token may have aged out between the player page and the API call).
      final fresh = await playerConfig() ?? cfg;
      final fallbackUrl = _vsWithApiToken(_vsSwapHost(baseApiUrl, _vsDataHost), _vsCfg(fresh, 'apiToken'));
      final retry = await _vsTryJson(fallbackUrl, apiHeaders);
      if (retry != null) streamJson = retry;
    }
    if (!_vsStreamOk(streamJson)) return const [];

    var rawStreams = await _vsStreamUrls(streamJson, apiHeaders);
    if (rawStreams.isEmpty) {
      final cast = dig(streamJson, ['data', 'cast_urls']);
      if (cast is List) {
        rawStreams = [for (final e in cast) if (e is String && e.isNotEmpty) e];
      }
    }
    if (rawStreams.isEmpty) return const [];

    final genTokenRaw = dig(streamJson, ['gen_token']);
    final genToken = genTokenRaw is String && genTokenRaw.isNotEmpty ? genTokenRaw : _vsCfg(cfg, 'apiToken');
    final tokenCache = <String, String>{};

    // Minting is rate-limited (429s are routine there), so: a short pause before the
    // first ask and between retries, the bare address first (what the site's player
    // asks for itself), and only a JWT-shaped answer accepted at once — anything
    // plainer is kept merely as a fallback while the other forms are tried.
    Future<String> hostToken(String origin) async {
      final cached = tokenCache[origin];
      if (cached != null) return cached;
      final attempts = <String>[
        '$origin/generate.php',
        if (genToken.isNotEmpty) '$origin/generate.php?api_token=${Uri.encodeQueryComponent(genToken)}',
        '$origin/generate.php?id=${q.id}',
      ];
      var token = '';
      var fallback = '';
      for (var round = 0; round < 3 && token.isEmpty; round++) {
        await Future<void>.delayed(Duration(milliseconds: 800 * (round + 1)));
        for (final url in attempts) {
          try {
            final text = await fetchText(url, headers: apiHeaders, timeout: const Duration(seconds: 6));
            final got = _vsParseToken(text);
            if (_vsLooksJwt(got)) {
              token = got;
              break;
            }
            if (fallback.isEmpty && got.length >= 8 && !got.contains(' ') && !got.contains('<')) fallback = got;
          } catch (_) {}
        }
      }
      if (token.isEmpty) token = fallback;
      tokenCache[origin] = token;
      return token;
    }

    final playbackHeaders = <String, String>{'User-Agent': _vsUa, 'Origin': embedOrigin, 'Referer': '$embedOrigin/'};
    final out = <FoundStream>[];
    final seen = <String>{};
    for (var idx = 0; idx < rawStreams.length; idx++) {
      final rawUrl = rawStreams[idx];
      if (!rawUrl.startsWith('http')) continue;
      String origin;
      try {
        origin = Uri.parse(rawUrl).origin;
      } catch (_) {
        continue;
      }
      final tok = await hostToken(origin);
      var url = _vsApplyToken(rawUrl, tok);
      final type = url.contains('.mp4') ? 'mp4' : (url.contains('.mpd') ? 'dash' : 'hls');
      var quality = 'Auto';
      var qualities = const <({String label, String url})>[];
      if (type == 'hls') {
        // The master's own sizes, offered like other sources' qualities (each stamped
        // with the same host token its master carries).
        try {
          final master = await fetchText(url, headers: playbackHeaders, timeout: const Duration(seconds: 9));
          final variants = hlsVariantsOf(master, url, bandwidth: true);
          if (variants != null && variants.isNotEmpty) {
            final byLabel = <String, ({String label, String url})>{};
            for (final v in variants) {
              byLabel.putIfAbsent(v.quality, () => (label: v.quality, url: _vsApplyToken(v.url, tok)));
            }
            final list = byLabel.values.toList();
            var best = list.first;
            for (final v in list) {
              if (_vsLinesOf(v.label) > _vsLinesOf(best.label)) best = v;
            }
            quality = best.label;
            url = best.url;
            if (list.length > 1) qualities = list;
          }
        } catch (_) {}
      }
      if (!seen.add(url)) continue;
      out.add(
        FoundStream(
          url: url,
          server: 'VidSrc - Server ${idx + 1}',
          quality: quality,
          type: type,
          headers: playbackHeaders,
          qualities: qualities,
          carryToken: true,
        ),
      );
    }
    return out;
  } catch (_) {
    return const [];
  }
}
