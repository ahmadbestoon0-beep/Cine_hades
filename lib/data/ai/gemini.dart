import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'gemini_keys.dart';

/// The models Cinehades Intelligence offers, by the names they are picked with.
const geminiModels = ['gemini-helium', 'gemini-4-hydrogen', 'gemini-3.8-flash'];

/// What a picked name falls back to when Google has not opened that exact model yet:
/// the nearest working Flash models, so a chat never dead-ends on a name. The picked
/// name is always tried first, and the one that answered is remembered for the chat.
const _fallbackModels = ['gemini-2.5-flash', 'gemini-2.0-flash'];

const _host = 'generativelanguage.googleapis.com';

class GeminiHttpException implements Exception {
  const GeminiHttpException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

class GeminiCancelled implements Exception {
  const GeminiCancelled();
  @override
  String toString() => 'Stopped';
}

/// Gemini, talked to the way AI Studio talks to it: streamed answers, files uploaded
/// through the Files API, and your keys taken round-robin — a key that is rate-limited
/// (429), refused (403) or has run out steps aside, the next one answers, and requests
/// are paced so a burst never burns through a minute's allowance at once.
abstract final class GeminiClient {
  static final _http = http.Client();
  static int _keyCursor = 0;
  static DateTime? _lastCall;

  /// The model that last answered for each picked name, so a fallback is asked directly
  /// next time instead of being discovered again on every message.
  static final _working = <String, String>{};

  /// The next key in the pool (the key itself, never shown anywhere).
  static String nextKey() {
    final ks = GeminiKeys.keys.value;
    final k = ks[_keyCursor % ks.length];
    _keyCursor++;
    return k;
  }

  /// Pace: at least ~0.9s between requests app-wide, the way AI Studio spaces them,
  /// so a fast conversation stays inside a free key's per-minute allowance for far longer.
  static Future<void> _pace() async {
    final last = _lastCall;
    if (last != null) {
      const minGap = Duration(milliseconds: 900);
      final gap = DateTime.now().difference(last);
      if (gap < minGap) await Future.delayed(minGap - gap);
    }
    _lastCall = DateTime.now();
  }

  /// Whether [key] is accepted (the models list is the cheapest question there is).
  static Future<bool> checkKey(String key) async {
    try {
      final r = await _http
          .get(Uri.https(_host, '/v1beta/models'), headers: {'x-goog-api-key': key})
          .timeout(const Duration(seconds: 15));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static String mimeOf(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'mp4' => 'video/mp4',
      'mov' => 'video/quicktime',
      'webm' => 'video/webm',
      'mp3' => 'audio/mpeg',
      'wav' => 'audio/wav',
      'pdf' => 'application/pdf',
      'txt' => 'text/plain',
      'md' => 'text/markdown',
      'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      _ => 'application/octet-stream',
    };
  }

  static String _problem(int status, String body) {
    try {
      final e = (jsonDecode(body) as Map<String, dynamic>)['error'] as Map<String, dynamic>?;
      final m = e?['message'] as String?;
      if (m != null && m.isNotEmpty) return m;
    } catch (_) {}
    return switch (status) {
      400 => 'Gemini could not read that request (400).',
      401 || 403 => 'That API key was refused (403). Check it in Profile → Sources.',
      404 => 'That model is not available for this key (404).',
      429 => 'Rate limit reached on this key (429).',
      _ => 'Gemini answered $status.',
    };
  }

  /// Uploads [bytes] through the Files API (resumable) and waits until Gemini can read
  /// it. Returns the file's URI for a `file_data` part.
  static Future<String> upload(String key, List<int> bytes, String mime, String displayName) async {
    final start = await _http
        .post(
          Uri.https(_host, '/upload/v1beta/files'),
          headers: {
            'x-goog-api-key': key,
            'X-Goog-Upload-Command': 'start',
            'X-Goog-Upload-Header-Content-Length': '${bytes.length}',
            'X-Goog-Upload-Header-Content-Type': mime,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'file': {'display_name': displayName}
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (start.statusCode != 200) throw GeminiHttpException(start.statusCode, _problem(start.statusCode, start.body));
    final url = start.headers['x-goog-upload-url'];
    if (url == null) throw const GeminiHttpException(0, 'Gemini did not give an upload address.');
    final up = await _http
        .post(
          Uri.parse(url),
          headers: {
            'Content-Type': mime,
            'Content-Length': '${bytes.length}',
            'X-Goog-Upload-Command': 'upload, finalize',
            'X-Goog-Upload-Offset': '0',
          },
          body: bytes,
        )
        .timeout(const Duration(minutes: 5));
    if (up.statusCode != 200) throw GeminiHttpException(up.statusCode, _problem(up.statusCode, up.body));
    final file = (jsonDecode(up.body) as Map<String, dynamic>)['file'] as Map<String, dynamic>;
    final name = file['name'] as String;
    final uri = file['uri'] as String;
    for (var i = 0; i < 45; i++) {
      final st = await _http
          .get(Uri.https(_host, '/v1beta/$name'), headers: {'x-goog-api-key': key})
          .timeout(const Duration(seconds: 20));
      if (st.statusCode != 200) break;
      final f = (jsonDecode(st.body) as Map<String, dynamic>)['file'] as Map<String, dynamic>?;
      if (f?['state'] == 'ACTIVE') break;
      if (f?['state'] == 'FAILED') throw const GeminiHttpException(0, 'Gemini could not process that file.');
      await Future.delayed(const Duration(seconds: 2));
    }
    return uri;
  }

  /// Streams one answer: [contents] is Gemini's own shape (`[{role, parts}]`), each
  /// chunk calls [onText] with everything so far. Keys and models rotate as needed;
  /// [cancelled] returning true stops the stream (the Stop button).
  static Future<String> streamChat({
    required String chosenModel,
    required List<Map<String, dynamic>> contents,
    String? systemInstruction,
    double temperature = 0.7,
    required void Function(String fullText) onText,
    void Function(String status)? onStatus,
    bool Function()? cancelled,
  }) async {
    final keys = GeminiKeys.keys.value;
    if (keys.isEmpty) throw const GeminiHttpException(0, 'Add a Gemini API key in Profile → Sources first.');
    final models = <String>[
      if (_working[chosenModel] case final w?) w else chosenModel,
      chosenModel,
      ..._fallbackModels,
    ].fold(<String>[], (acc, m) => acc.contains(m) ? acc : [...acc, m]);
    var lastError = '';
    for (final model in models) {
      for (var attempt = 0; attempt < keys.length; attempt++) {
        if (cancelled?.call() == true) throw const GeminiCancelled();
        final key = nextKey();
        await _pace();
        try {
          final text = await _streamOnce(
            key,
            model,
            contents,
            systemInstruction: systemInstruction,
            temperature: temperature,
            onText: onText,
            cancelled: cancelled,
          );
          _working[chosenModel] = model;
          return text;
        } on GeminiCancelled {
          rethrow;
        } on GeminiHttpException catch (e) {
          lastError = e.message;
          if (e.status == 429) {
            onStatus?.call('Rate limit on that key — switching to another key…');
            await Future.delayed(Duration(seconds: math.min(2 * (attempt + 1), 8)));
            continue;
          }
          if (e.status == 403) {
            onStatus?.call('A key was refused — switching to another key…');
            continue;
          }
          if (e.status == 400 || e.status == 404) {
            onStatus?.call('Trying another model…');
            break; // next model
          }
          rethrow;
        }
      }
    }
    throw GeminiHttpException(0, lastError.isEmpty ? 'Gemini did not answer. Try again.' : lastError);
  }

  static Future<String> _streamOnce(
    String key,
    String model,
    List<Map<String, dynamic>> contents, {
    String? systemInstruction,
    required double temperature,
    required void Function(String fullText) onText,
    bool Function()? cancelled,
  }) async {
    final req = http.Request('POST', Uri.https(_host, '/v1beta/models/$model:streamGenerateContent', {'alt': 'sse'}));
    req.headers['x-goog-api-key'] = key;
    req.headers['Content-Type'] = 'application/json';
    req.body = jsonEncode({
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction.trim()}
          ]
        },
      'contents': contents,
      'generationConfig': {'temperature': temperature, 'maxOutputTokens': 16384},
    });
    final res = await _http.send(req).timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) {
      throw GeminiHttpException(res.statusCode, _problem(res.statusCode, await res.stream.bytesToString()));
    }
    final out = StringBuffer();
    var rest = '';
    await for (final chunk in res.stream.transform(utf8.decoder)) {
      if (cancelled?.call() == true) throw const GeminiCancelled();
      rest += chunk;
      final lines = rest.split('\n');
      rest = lines.removeLast();
      for (final line in lines) {
        final t = line.trim();
        if (!t.startsWith('data:')) continue;
        final payload = t.substring(5).trim();
        if (payload.isEmpty || payload == '[DONE]') continue;
        try {
          final j = jsonDecode(payload) as Map<String, dynamic>;
          final candidates = j['candidates'] as List?;
          final first = (candidates != null && candidates.isNotEmpty) ? candidates.first as Map<String, dynamic> : null;
          final parts = ((first?['content'] as Map<String, dynamic>?)?['parts'] as List?)?.cast<Map<String, dynamic>>();
          for (final p in parts ?? const <Map<String, dynamic>>[]) {
            final text = p['text'] as String?;
            if (text != null) out.write(text);
          }
          onText(out.toString());
        } catch (_) {
          // a partial line or a keep-alive: the next chunk completes it
        }
      }
    }
    return out.toString();
  }
}
