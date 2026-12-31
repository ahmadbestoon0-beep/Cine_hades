// The Local tab: video files on this device, played in Cinehades's own player.
//
// Files are added with the system picker (or a folder, where the platform offers one) and kept
// as paths on this device only. Tapping one opens the player on the file itself, resumes where
// it left off here, and the player's local-subtitle picker works on it like on any download.
//
// On iOS and Android the picker does not hand over the file in Files/SAF: it copies the pick
// into a temp folder the OS may purge, so a kept path there would point at nothing later (and
// FileType.media on iOS is the photo picker, which hands back no path for Files videos at
// all). There the pick is made with the document picker and copied into the app's own
// documents (local_videos/), which only the app can purge. On desktop the picker returns the
// real path, and it is kept as it is — no second copy of a 40 GB remux.

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/layout.dart';
import '../../core/theme.dart';
import '../../data/app_settings.dart';
import '../../data/playback/outside_play.dart' show DirectPlayback;
import '../../widgets/common.dart';
import '../../widgets/section_chrome.dart';
import '../search/open_link.dart' show playDirect;

/// File extensions the Local tab accepts and the player can open.
const localVideoExts = {
  'mp4', 'mkv', 'webm', 'mov', 'avi', 'm4v', 'mpg', 'mpeg', 'ts', 'm2ts', '3gp', 'wmv', 'flv', 'ogv', 'asf', 'vob',
};

/// Whether [path]'s extension is a video one the player can open.
bool isVideoPath(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0) return false;
  return localVideoExts.contains(path.substring(dot + 1).toLowerCase());
}

/// [name] as a title: no extension, dots and underscores as spaces.
String localTitleOf(String name) {
  var n = name;
  final dot = n.lastIndexOf('.');
  if (dot > 0 && n.length - dot <= 5) n = n.substring(0, dot);
  n = n.replaceAll(RegExp(r'[._]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return n.isEmpty ? name : n;
}

/// The name [name] is stored under in the app's own local_videos folder: itself, or
/// 'name (1).mkv', 'name (2).mkv'… when a different file already has it ([taken] = the
/// names already there).
String localStoredName(String name, Set<String> taken) {
  if (!taken.contains(name)) return name;
  final dot = name.lastIndexOf('.');
  final stem = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  var n = 1;
  var cand = '$stem ($n)$ext';
  while (taken.contains(cand)) {
    cand = '$stem (${++n})$ext';
  }
  return cand;
}

/// '1.4 GB' for a byte count ('' for unknown).
String localSizeLabel(int bytes) {
  if (bytes <= 0) return '';
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var v = bytes / 1024;
  var u = 0;
  while (v >= 1024 && u < units.length - 1) {
    v /= 1024;
    u++;
  }
  return '${v.toStringAsFixed(v >= 100 ? 0 : 1)} ${units[u]}';
}

/// One video file on this device, as the Local tab keeps it.
class LocalVideoFile {
  const LocalVideoFile({required this.path, required this.name, this.size = 0, this.addedMs = 0, this.posMs = 0});

  final String path;
  final String name;
  final int size;
  final int addedMs;

  /// Where playback here reached, in milliseconds (0 = from the start).
  final int posMs;

  String get title => localTitleOf(name);

  String get ext {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  /// The folder it lives in, for the line under its name.
  String get folder {
    final cut = path.lastIndexOf(RegExp(r'[\\/]'));
    if (cut <= 0) return '';
    final dir = path.substring(0, cut);
    final inner = dir.lastIndexOf(RegExp(r'[\\/]'));
    return inner < 0 ? dir : dir.substring(inner + 1);
  }

  LocalVideoFile copyWith({int? posMs}) =>
      LocalVideoFile(path: path, name: name, size: size, addedMs: addedMs, posMs: posMs ?? this.posMs);

  Map<String, Object?> toJson() => {'p': path, 'n': name, 's': size, 'a': addedMs, if (posMs > 0) 'r': posMs};

  static LocalVideoFile? fromJson(Object? j) {
    if (j is! Map) return null;
    final path = '${j['p'] ?? ''}'.trim();
    final name = '${j['n'] ?? ''}'.trim();
    if (path.isEmpty || name.isEmpty) return null;
    int numOf(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    return LocalVideoFile(path: path, name: name, size: numOf(j['s']), addedMs: numOf(j['a']), posMs: numOf(j['r']));
  }
}

/// The saved list, as [AppSettings.localFiles] holds it.
List<LocalVideoFile> parseLocalFiles(String raw) {
  try {
    final j = json.decode(raw);
    if (j is! List) return const [];
    return [for (final one in j) if (LocalVideoFile.fromJson(one) case final f?) f];
  } catch (_) {
    return const [];
  }
}

/// [files] as the saved list.
String encodeLocalFiles(List<LocalVideoFile> files) => json.encode([for (final f in files) f.toJson()]);

class LocalPage extends StatefulWidget {
  const LocalPage({super.key});

  @override
  State<LocalPage> createState() => _LocalPageState();
}

class _LocalPageState extends State<LocalPage> {
  final _query = TextEditingController();

  List<LocalVideoFile> _files = const [];
  final _missing = <String>{};
  String _q = '';
  bool _importing = false; // copying picked videos into the app (iOS/Android)

  @override
  void initState() {
    super.initState();
    _files = parseLocalFiles(AppSettings.localFiles.value);
    _missing.addAll([for (final f in _files) if (!_exists(f.path)) f.path]);
    _query.addListener(_typed);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  static bool _exists(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  void _typed() {
    final q = _query.text.trim().toLowerCase();
    if (q != _q) setState(() => _q = q);
  }

  void _save() => AppSettings.localFiles.set(encodeLocalFiles(_files));

  bool _shown(LocalVideoFile f) => _q.isEmpty || f.name.toLowerCase().contains(_q) || f.path.toLowerCase().contains(_q);

  LocalVideoFile _entryFor(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    var size = 0;
    try {
      size = File(path).lengthSync();
    } catch (_) {}
    return LocalVideoFile(path: path, name: name, size: size, addedMs: DateTime.now().millisecondsSinceEpoch);
  }

  /// Adds [paths] (newest first), skipping ones already here and non-videos.
  void _addMany(List<String> paths) {
    final have = {for (final f in _files) f.path};
    final fresh = <LocalVideoFile>[];
    for (final p in paths) {
      if (p.isEmpty || have.contains(p) || !isVideoPath(p)) continue;
      have.add(p);
      fresh.add(_entryFor(p));
    }
    if (fresh.isEmpty) {
      showToast(
        context,
        const Text('No playable video files in that selection', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        icon: Icons.error_outline_rounded,
      );
      return;
    }
    setState(() {
      _files = [...fresh, ..._files];
      _missing.removeAll([for (final f in fresh) f.path]);
    });
    _save();
    showToast(
      context,
      Text(fresh.length == 1 ? 'Added ${fresh.single.title}' : 'Added ${fresh.length} videos', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      icon: Icons.check_circle_rounded,
    );
  }

  /// The app's own folder for videos picked from Files (iOS) or SAF (Android), where a
  /// picked file is copied so it is still there next launch.
  static Future<Directory> _localStoreDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}local_videos');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Where a picked file lives from now on: itself on desktop (the picker returns the real
  /// path there); a copy inside the app on iOS/Android (the picker's temp copy can be purged
  /// by the OS, and an iOS Files path is outside the sandbox — neither survives a restart).
  /// '' when the pick has no path at all. A non-video keeps its own path here and is
  /// filtered out by [_addMany], never copied.
  Future<String> _keepAfterPick(PlatformFile f) async {
    final path = f.path ?? '';
    if (path.isEmpty) return '';
    final name = f.name.isNotEmpty ? f.name : path.split(RegExp(r'[\\/]')).last;
    if (!isVideoPath(name) && !isVideoPath(path)) return path;
    if (!Platform.isIOS && !Platform.isAndroid) return path;
    try {
      final src = File(path);
      var size = f.size;
      try {
        size = await src.length();
      } catch (_) {}
      // The same file (same name, same size) already kept: keep that copy, add nothing twice.
      if (size > 0) {
        for (final kept in _files) {
          if (kept.name == name && kept.size == size && _exists(kept.path)) return kept.path;
        }
      }
      final dir = await _localStoreDir();
      if (path.startsWith(dir.path)) return path; // already the stored copy
      final taken = <String>{};
      try {
        for (final e in await dir.list().toList()) {
          taken.add(e.path.split(RegExp(r'[\\/]')).last);
        }
      } catch (_) {}
      final dest = File('${dir.path}${Platform.pathSeparator}${localStoredName(name, taken)}');
      await src.copy(dest.path);
      return dest.path;
    } catch (_) {
      return path; // the copy failed: the picker's path may still play this session
    }
  }

  Future<void> _addVideos() async {
    if (_importing) return;
    try {
      // iOS: the document picker (FileType.media there is the photo picker, which returns
      // no path for videos in Files, so nothing could be added). Every file shows and the
      // videos are kept after picking. Elsewhere the picker is restricted to videos.
      final type = Platform.isIOS ? FileType.any : FileType.custom;
      final res = await FilePicker.platform.pickFiles(
        type: type,
        allowedExtensions: type == FileType.custom ? localVideoExts.toList() : null,
        allowMultiple: true,
      );
      if (res == null || res.files.isEmpty || !mounted) return;
      setState(() => _importing = true);
      final paths = <String>[];
      for (final f in res.files) {
        final p = await _keepAfterPick(f);
        if (p.isNotEmpty) paths.add(p);
      }
      if (!mounted) return;
      setState(() => _importing = false);
      _addMany(paths);
    } catch (_) {
      if (mounted) {
        setState(() => _importing = false);
        showToast(
          context,
          Text('The file picker could not be opened here', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          icon: Icons.error_outline_rounded,
        );
      }
    }
  }

  Future<void> _addFolder() async {
    String? dir;
    try {
      dir = await FilePicker.platform.getDirectoryPath();
    } catch (_) {
      dir = null;
    }
    if (!mounted) return;
    if (dir == null || dir.isEmpty) return;
    final d = Directory(dir);
    if (!d.existsSync()) {
      showToast(
        context,
        const Text('That folder is not readable on this device. Add videos one by one instead.', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        icon: Icons.error_outline_rounded,
      );
      return;
    }
    final paths = <String>[];
    try {
      for (final e in d.listSync(followLinks: false)) {
        if (e is File && isVideoPath(e.path)) paths.add(e.path);
        if (paths.length >= 500) break;
      }
    } catch (_) {}
    if (paths.isEmpty) {
      showToast(
        context,
        const Text('No playable video files in that folder', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        icon: Icons.error_outline_rounded,
      );
      return;
    }
    _addMany(paths);
  }

  void _remember(String path, int posMs) {
    final at = _files.indexWhere((f) => f.path == path);
    if (at < 0 || (_files[at].posMs - posMs).abs() < 1000) return;
    setState(() => _files = [..._files]..[at] = _files[at].copyWith(posMs: posMs));
    _save();
  }

  Future<void> _play(LocalVideoFile file) async {
    if (!_exists(file.path)) {
      setState(() => _missing.add(file.path));
      showToast(
        context,
        Text('${file.title} is no longer reachable on this device. Remove it and add it again.', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        icon: Icons.error_outline_rounded,
      );
      return;
    }
    final resume = file.posMs > 5000 ? Duration(milliseconds: file.posMs) : null;
    await playDirect(
      context,
      DirectPlayback(
        title: file.title,
        url: file.path,
        hls: false,
        label: 'Local',
        note: file.folder.isEmpty ? 'From this device' : 'From this device · ${file.folder}',
        resumeAt: resume,
        downloadable: false,
        onProgress: (p, dur) => _remember(file.path, p.inMilliseconds),
      ),
    );
  }

  void _remove(LocalVideoFile file) {
    setState(() {
      _files = [for (final f in _files) if (f.path != file.path) f];
      _missing.remove(file.path);
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final phone = Layout.isPhone(context);
    final top = Layout.topChrome(context) + (phone ? 12 : 34);
    final files = [for (final f in _files) if (_shown(f)) f];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.fromLTRB(phone ? 16 : Layout.inset(context), top, phone ? 16 : 40, 40),
        children: [
          SectionHeader(
            title: 'Local',
            subtitle: _files.isEmpty
                ? 'Movies and episodes on this device, played in Cinehades'
                : '${_files.length} ${_files.length == 1 ? 'video' : 'videos'} on this device',
            // No "Add folder" on iOS: the document picker there has no folder picking
            // (getDirectoryPath answers nothing), so it would only ever fail.
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (!Platform.isIOS) ...[
                PillButton(label: 'Add folder', icon: Icons.create_new_folder_rounded, onTap: _importing ? () {} : _addFolder),
                const SizedBox(width: 8),
              ],
              PillButton(label: 'Add videos', icon: Icons.add_rounded, primary: true, onTap: _importing ? () {} : _addVideos),
            ]),
          ),
          if (_importing)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(children: [
                SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: VyseColors.accent)),
                const SizedBox(width: 10),
                Text('Copying videos into Cinehades…', style: TextStyle(fontSize: 13, color: VyseColors.textDim)),
              ]),
            ),
          if (_files.isNotEmpty) ...[
            const SizedBox(height: 18),
            VyseSearchField(controller: _query, hint: 'Search in Local…'),
            const SizedBox(height: 18),
          ],
          if (_files.isEmpty)
            Column(children: [
              const EmptyState(
                icon: Icons.folder_open_rounded,
                title: 'No local videos yet',
                body: 'Add movie or episode files from this device and they play right here, in Cinehades\'s player.',
              ),
              PillButton(label: 'Add videos', icon: Icons.add_rounded, primary: true, onTap: _importing ? () {} : _addVideos),
            ])
          else if (files.isEmpty)
            EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Nothing matches “$_q”',
              body: 'Try another word, or clear the search.',
            )
          else
            for (final f in files) _LocalRow(file: f, missing: _missing.contains(f.path), onTap: () => _play(f), onRemove: () => _remove(f)),
        ],
      ),
    );
  }
}

class _LocalRow extends StatelessWidget {
  const _LocalRow({required this.file, required this.missing, required this.onTap, required this.onRemove});

  final LocalVideoFile file;
  final bool missing;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final details = [
      if (file.ext.isNotEmpty) file.ext.toUpperCase(),
      if (file.size > 0) localSizeLabel(file.size),
      if (file.folder.isNotEmpty) file.folder,
      if (file.posMs > 5000) 'resume ${_mmss(file.posMs)}',
      if (missing) 'missing',
    ].join(' · ');
    return Row(children: [
      Expanded(
        child: Pressable(
          onTap: onTap,
          tooltip: missing ? file.name : 'Play ${file.title}',
          focusRadius: 16,
          builder: (context, hovered, pressed) => AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: VyseColors.ink.withValues(alpha: hovered ? .09 : .045),
              border: Border.all(color: VyseColors.ink.withValues(alpha: hovered ? .22 : .09)),
            ),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  color: VyseColors.ink.withValues(alpha: .07),
                  border: Border.all(color: VyseColors.ink.withValues(alpha: .10)),
                ),
                child: Icon(
                  Icons.play_circle_fill_rounded,
                  size: 21,
                  color: missing ? VyseColors.textDim : VyseColors.accent,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    file.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: VyseColors.textDim),
                    ),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
      Pressable(
        onTap: onRemove,
        tooltip: 'Remove ${file.title}',
        focusRadius: 12,
        builder: (context, hovered, pressed) => Container(
          width: 36,
          height: 36,
          margin: const EdgeInsets.only(left: 4, bottom: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            color: VyseColors.ink.withValues(alpha: hovered ? .09 : .045),
            border: Border.all(color: VyseColors.ink.withValues(alpha: hovered ? .22 : .09)),
          ),
          child: Icon(Icons.delete_outline_rounded, size: 17, color: VyseColors.textDim),
        ),
      ),
    ]);
  }

  static String _mmss(int ms) {
    final s = ms ~/ 1000;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}
