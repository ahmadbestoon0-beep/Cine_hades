import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'gemini.dart';
import 'gemini_keys.dart';

/// A file or picture sent with a message, kept in the app's own documents so the
/// history still shows it after a restart.
class ChatAttachment {
  const ChatAttachment({required this.path, required this.name, required this.mime});
  final String path;
  final String name;
  final String mime;
  bool get isImage => mime.startsWith('image/');

  Map<String, dynamic> toJson() => {'p': path, 'n': name, 'm': mime};
  factory ChatAttachment.fromJson(Map<String, dynamic> j) =>
      ChatAttachment(path: j['p'] as String? ?? '', name: j['n'] as String? ?? 'file', mime: j['m'] as String? ?? 'application/octet-stream');
}

class ChatMessage {
  ChatMessage({
    required this.role,
    this.text = '',
    List<ChatAttachment>? attachments,
    this.streaming = false,
    this.error,
    this.thoughts = '',
    List<GeminiSource>? sources,
  })  : attachments = attachments ?? [],
        sources = sources ?? [];
  final String role; // 'user' | 'model'
  String text;
  final List<ChatAttachment> attachments;
  bool streaming;

  /// The model's thought summary for this answer (shown collapsed, AI-Studio style).
  String thoughts;

  /// Web sources a grounded answer leaned on, in citation order.
  List<GeminiSource> sources;

  /// Set when this answer failed (shown under the bubble, nothing hidden).
  String? error;

  Map<String, dynamic> toJson() => {
        'r': role,
        't': error != null ? text : text,
        if (error != null) 'e': error,
        'a': [for (final a in attachments) a.toJson()],
        if (thoughts.isNotEmpty) 'th': thoughts,
        if (sources.isNotEmpty)
          'src': [for (final s in sources) [s.title, s.uri]],
      };
  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        role: j['r'] as String? ?? 'user',
        text: j['t'] as String? ?? '',
        error: j['e'] as String?,
        attachments: [for (final a in (j['a'] as List?)?.cast<Map<String, dynamic>>() ?? const []) ChatAttachment.fromJson(a)],
        thoughts: j['th'] as String? ?? '',
        sources: [
          for (final s in (j['src'] as List?) ?? const [])
            if (s is List && s.length >= 2) GeminiSource(title: '${s[0]}', uri: '${s[1]}'),
        ],
      );
}

class ChatThread {
  ChatThread({
    required this.id,
    this.title = 'New chat',
    this.model = 'gemini-helium',
    this.system = '',
    this.temperature = 0.7,
    this.thinking = 'DEFAULT',
    this.useSearch = false,
    this.useUrlContext = false,
    this.useCodeExecution = false,
    List<ChatMessage>? messages,
    DateTime? updatedAt,
  })  : messages = messages ?? [],
        updatedAt = updatedAt ?? DateTime.now();

  final String id;
  String title;
  String model;
  String system;
  double temperature;

  /// 'DEFAULT' (the model's own level is used) or an uppercase thinking level:
  /// MINIMAL/LOW/MEDIUM/HIGH/XHIGH, valid only where the model accepts it.
  String thinking;
  bool useSearch;
  bool useUrlContext;
  bool useCodeExecution;
  final List<ChatMessage> messages;
  DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'model': model,
        'system': system,
        'temp': temperature,
        'think': thinking,
        'gsearch': useSearch,
        'gurl': useUrlContext,
        'gcode': useCodeExecution,
        'at': updatedAt.millisecondsSinceEpoch,
        'm': [for (final m in messages) m.toJson()],
      };
  factory ChatThread.fromJson(Map<String, dynamic> j) => ChatThread(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'New chat',
        model: j['model'] as String? ?? 'gemini-helium',
        system: j['system'] as String? ?? '',
        temperature: (j['temp'] as num?)?.toDouble() ?? 0.7,
        thinking: j['think'] as String? ?? 'DEFAULT',
        useSearch: j['gsearch'] as bool? ?? false,
        useUrlContext: j['gurl'] as bool? ?? false,
        useCodeExecution: j['gcode'] as bool? ?? false,
        messages: [for (final m in (j['m'] as List?)?.cast<Map<String, dynamic>>() ?? const []) ChatMessage.fromJson(m)],
        updatedAt: DateTime.fromMillisecondsSinceEpoch((j['at'] as num?)?.toInt() ?? 0),
      );
}

/// Cinehades Intelligence's memory: every chat, kept on this device, and the one
/// service that talks to Gemini. It lives outside any page on purpose — switching
/// tabs (or apps) never stops an answer that is on its way; the page only watches.
abstract final class ChatStore {
  static const _prefsKey = 'intel.chats.v1';
  static const _instrKey = 'intel.instructions.v1';
  static const _uuid = Uuid();

  /// Fires whenever threads change (a chunk landed, a chat opened…): pages rebuild.
  static final ValueNotifier<int> tick = ValueNotifier(0);

  static List<ChatThread> threads = [];
  static ChatThread? current;

  /// An answer is being written right now (any thread): the input shows Stop instead.
  static bool busy = false;

  /// What Gemini is doing meanwhile ("Rate limit on that key — switching…"), or null.
  static String? statusLine;

  /// System instructions the reader saved once, to reuse in any chat.
  static List<String> savedInstructions = [];

  static bool _cancelled = false;
  static DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<void> initialize() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        threads = [for (final j in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) ChatThread.fromJson(j)]
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      }
    } catch (_) {}
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_instrKey);
      if (raw != null && raw.isNotEmpty) savedInstructions = (jsonDecode(raw) as List).cast<String>();
    } catch (_) {}
    tick.value++;
  }

  static Future<void> addSavedInstruction(String text) async {
    final t = text.trim();
    if (t.isEmpty || savedInstructions.contains(t)) return;
    savedInstructions = [t, ...savedInstructions];
    await _saveInstructions();
  }

  static Future<void> removeSavedInstruction(String text) async {
    savedInstructions = [for (final s in savedInstructions) if (s != text) s];
    await _saveInstructions();
  }

  static Future<void> _saveInstructions() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_instrKey, jsonEncode(savedInstructions));
    } catch (_) {}
  }

  /// Saves now (settings edits call this; answers save themselves on landing).
  static Future<void> persist() => _save(force: true);

  static Future<void> _save({bool force = false}) async {
    final now = DateTime.now();
    if (!force && now.difference(_lastSave) < const Duration(seconds: 2)) return;
    _lastSave = now;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_prefsKey, jsonEncode([for (final t in threads) t.toJson()]));
    } catch (_) {}
  }

  static void _touch(ChatThread t) {
    t.updatedAt = DateTime.now();
    threads = [t, for (final o in threads) if (o.id != t.id) o];
  }

  static ChatThread newChat() {
    final t = ChatThread(id: _uuid.v4());
    threads = [t, ...threads];
    current = t;
    tick.value++;
    _save(force: true);
    return t;
  }

  static void open(ChatThread t) {
    current = t;
    tick.value++;
  }

  static Future<void> delete(String id) async {
    threads = [for (final t in threads) if (t.id != id) t];
    if (current?.id == id) current = threads.isEmpty ? null : threads.first;
    tick.value++;
    await _save(force: true);
  }

  /// Copies picked files into the app's documents (pickers hand out cache paths that
  /// the system may clear), and returns their kept copies.
  static Future<List<ChatAttachment>> keep(List<(String, String)> picked) async {
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/intelligence/attachments');
    if (!await dir.exists()) await dir.create(recursive: true);
    final out = <ChatAttachment>[];
    for (final (path, name) in picked) {
      try {
        final ext = name.contains('.') ? '.${name.split('.').last}' : '';
        final kept = File('${dir.path}/${DateTime.now().microsecondsSinceEpoch}_${_uuid.v4().substring(0, 8)}$ext');
        await File(path).copy(kept.path);
        out.add(ChatAttachment(path: kept.path, name: name, mime: GeminiClient.mimeOf(name)));
      } catch (_) {}
    }
    return out;
  }

  static const _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  /// Pins a long piece of pasted text as a file (the composer's paste box):
  /// the chat stays light however much was pasted, and Gemini reads the file.
  static Future<ChatAttachment> keepText(String text) async {
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/intelligence/attachments');
    if (!await dir.exists()) await dir.create(recursive: true);
    final now = DateTime.now();
    final stamp = now.toIso8601String().substring(0, 19).replaceAll(RegExp(r'[:T]'), '-');
    final file = File('${dir.path}/paste-$stamp.txt');
    await file.writeAsString(text, encoding: utf8, flush: true);
    return ChatAttachment(
        path: file.path, name: 'Paste ${_monthNames[now.month - 1]} ${now.day}, ${now.year}', mime: 'text/plain');
  }

  /// Rough token count for a text file (about 4 characters per token), for
  /// the paste box subtitle. Null for pictures and binaries.
  static Future<int?> tokenEstimate(ChatAttachment a) async {
    if (a.isImage) return null;
    if (!a.mime.startsWith('text/') && a.mime != 'application/json') return null;
    try {
      final f = File(a.path);
      if (!await f.exists()) return null;
      final len = await f.length();
      if (len == 0) return null;
      if (len > 8 * 1024 * 1024) return (len / 4).ceil();
      final text = utf8.decode(await f.readAsBytes(), allowMalformed: true);
      return (text.length / 4).ceil();
    } catch (_) {
      return null;
    }
  }

  static void cancel() {
    _cancelled = true;
  }

  /// Asks again from the last thing the reader said: drops the trailing
  /// answer (and the user turn under it) and sends that turn afresh.
  static Future<void> retryLast(ChatThread thread) async {
    if (busy) return;
    while (thread.messages.isNotEmpty && thread.messages.last.role != 'user') {
      thread.messages.removeLast();
    }
    if (thread.messages.isEmpty) return;
    final lastUser = thread.messages.removeLast();
    _touch(thread);
    tick.value++;
    await _save(force: true);
    await send(thread, lastUser.text, lastUser.attachments);
  }

  /// Sends [text] (and [attachments]) in [thread] and streams the answer into it.
  /// Runs to its end even if the chat page is closed meanwhile.
  static Future<void> send(ChatThread thread, String text, List<ChatAttachment> attachments) async {
    if (busy || GeminiKeys.keys.value.isEmpty) return;
    busy = true;
    _cancelled = false;
    statusLine = null;
    final user = ChatMessage(role: 'user', text: text.trim(), attachments: attachments);
    thread.messages.add(user);
    final answer = ChatMessage(role: 'model', streaming: true);
    thread.messages.add(answer);
    final typed = text.trim();
    if (thread.messages.where((m) => m.role == 'user').length == 1 && typed.isNotEmpty) {
      final first = typed.split('\n').first;
      thread.title = first.length > 44 ? '${first.substring(0, 44)}…' : first;
    }
    _touch(thread);
    tick.value++;

    try {
      final contents = await _contents(thread);
      // One automatic resume: if the connection drops mid-answer (app backgrounded,
      // network switched), the answer is asked again into the same bubble.
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final full = await GeminiClient.streamChat(
            chosenModel: thread.model,
            contents: contents,
            systemInstruction: thread.system,
            temperature: thread.temperature,
            thinkingLevel: thinkingLevelsFor(thread.model).contains(thread.thinking) ? thread.thinking : null,
            useSearch: thread.useSearch,
            useUrlContext: thread.useUrlContext,
            useCodeExecution: thread.useCodeExecution,
            onText: (t) {
              answer.text = t;
              _touch(thread);
              tick.value++;
              _save();
            },
            onThoughts: (t) {
              answer.thoughts = t;
              _touch(thread);
              tick.value++;
              _save();
            },
            onSources: (s) {
              answer.sources = List<GeminiSource>.from(s);
              _touch(thread);
              tick.value++;
              _save();
            },
            onStatus: (s) {
              statusLine = s;
              tick.value++;
            },
            cancelled: () => _cancelled,
          );
          answer.text = full;
          statusLine = null;
          break;
        } on GeminiCancelled {
          rethrow;
        } catch (e) {
          if (attempt == 1 || _cancelled) rethrow;
          statusLine = 'Connection hiccup — resuming…';
          tick.value++;
          await Future.delayed(const Duration(seconds: 2));
        }
      }
    } on GeminiCancelled {
      if (answer.text.isEmpty) answer.text = 'Stopped.';
    } catch (e) {
      answer.error = switch (e) {
        SocketException() => 'Connection lost. Check your network, then send again — your messages are kept.',
        _ => e is GeminiHttpException ? e.message : 'Something went wrong (${e.runtimeType}). Try again.',
      };
      if (answer.text.isEmpty) answer.text = 'Something went wrong.';
    } finally {
      answer.streaming = false;
      busy = false;
      statusLine = null;
      _touch(thread);
      tick.value++;
      await _save(force: true);
    }
  }

  /// Uploads through the Files API, walking the key pool until one key's
  /// project takes the file.
  static Future<String> _uploadWithKeys(List<int> bytes, ChatAttachment a) async {
    final keys = GeminiKeys.keys.value;
    Object? lastError;
    for (var i = 0; i < (keys.isEmpty ? 1 : keys.length); i++) {
      try {
        return await GeminiClient.upload(GeminiClient.nextKey(), bytes, a.mime, a.name);
      } catch (e) {
        lastError = e;
      }
    }
    throw lastError ?? const GeminiHttpException(0, 'That file could not be uploaded.');
  }

  /// This thread as Gemini reads it: words travel as words (text files are
  /// inlined, no Files API round trip), small pictures inline, and the rest
  /// (video, audio, documents) uploaded through the Files API first.
  static Future<List<Map<String, dynamic>>> _contents(ChatThread thread) async {
    final out = <Map<String, dynamic>>[];
    for (final m in thread.messages) {
      if (m.streaming) continue;
      final parts = <Map<String, dynamic>>[];
      for (final a in m.attachments) {
        final file = File(a.path);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        final isText = a.mime.startsWith('text/') || a.mime == 'application/json';
        if (isText && bytes.length <= 4 * 1024 * 1024) {
          // Words travel as words: a subtitle or a pasted page is simply part
          // of the message, readable by every key, with no upload to fail.
          final text = utf8.decode(bytes, allowMalformed: true);
          parts.add({'text': '--- file: ${a.name} ---\n$text\n--- end of ${a.name} ---'});
        } else if (a.isImage && bytes.length <= 18 * 1024 * 1024) {
          parts.add({
            'inline_data': {'mime_type': a.mime, 'data': base64Encode(bytes)}
          });
        } else {
          final uri = await _uploadWithKeys(bytes, a);
          parts.add({
            'file_data': {'file_uri': uri, 'mime_type': a.mime}
          });
        }
      }
      if (m.text.isNotEmpty || parts.isEmpty) parts.add({'text': m.text});
      out.add({
        'role': m.role == 'model' ? 'model' : 'user',
        'parts': parts,
      });
    }
    return out;
  }

  static const _saveDirKey = 'intel.saveDir.v1';

  /// The app's own exports folder (visible on Android, desktop and in the
  /// iOS Files app under this app, thanks to UIFileSharingEnabled).
  static Future<Directory> _docsExportsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory('${docs.path}/intelligence');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Where saved answers go so they can be found again. Everywhere the app
  /// folder is fine — except iOS, where people look in Files locations they
  /// chose themselves: there the reader picks a folder once (remembered).
  static Future<Directory> _exportsDir() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return _docsExportsDir();
    try {
      final prefs = await SharedPreferences.getInstance();
      var picked = prefs.getString(_saveDirKey);
      picked ??= await FilePicker.platform.getDirectoryPath(dialogTitle: 'Choose where saved answers go');
      if (picked != null && picked.isNotEmpty) {
        await prefs.setString(_saveDirKey, picked);
        final d = Directory('$picked/intelligence');
        if (!await d.exists()) await d.create(recursive: true);
        return d;
      }
    } catch (_) {}
    return _docsExportsDir();
  }

  /// Writes one answer to a text file in Intelligence exports — only ever when the
  /// reader taps Save on it, never on its own. Returns the file (for the toast).
  static Future<File> saveToFile(ChatThread thread, ChatMessage m, {String ext = 'md'}) async {
    final safe = thread.title.replaceAll(RegExp(r'[^\w\- ]+'), '').trim().replaceAll(' ', '-').toLowerCase();
    final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceAll(RegExp(r'[:T]'), '-');
    // Markdown keeps the chat title header; text and subtitles are the words
    // alone, UTF-8, exactly as the model wrote them.
    final body = ext == 'md' ? '# ${thread.title}\n\n${m.text}\n' : '${m.text}\n';
    File target(Directory dir) => File('${dir.path}/${safe.isEmpty ? 'chat' : safe}-$stamp.$ext');
    final file = target(await _exportsDir());
    try {
      await file.writeAsString(body, encoding: utf8, flush: true);
      return file;
    } catch (_) {
      // A remembered iOS folder can lose access between launches: forget it
      // and land in the app folder instead of failing the save.
      try {
        final p = await SharedPreferences.getInstance();
        await p.remove(_saveDirKey);
      } catch (_) {}
      final fallback = target(await _docsExportsDir());
      await fallback.writeAsString(body, encoding: utf8, flush: true);
      return fallback;
    }
  }
}

