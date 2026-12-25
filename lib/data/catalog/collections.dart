import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:collection/collection.dart';
import 'package:uuid/uuid.dart';

import 'tmdb.dart';

/// Who can open a collection from its share code: [private] makes none (sharing is off),
/// [unlisted] and [public] both let the code be imported (CineHades has no public directory to
/// browse, so the two look the same today; [public] is there for when one exists).
enum CollectionVisibility { private, unlisted, public }

extension CollectionVisibilityLabel on CollectionVisibility {
  String get label => switch (this) {
    CollectionVisibility.private => 'Private',
    CollectionVisibility.unlisted => 'Unlisted',
    CollectionVisibility.public => 'Public',
  };

  String get blurb => switch (this) {
    CollectionVisibility.private => 'Only you. Sharing is off.',
    CollectionVisibility.unlisted => 'Anyone with the share code can import a copy.',
    CollectionVisibility.public => 'Anyone with the share code can import a copy (CineHades has no public directory yet).',
  };
}

/// One of your collections: a titled, ordered set of films and shows, with its own cover,
/// description and visibility. [items] keeps the order you put them in (drag to reorder).
class Collection {
  const Collection({
    required this.id,
    required this.title,
    this.description = '',
    this.visibility = CollectionVisibility.private,
    this.coverPath,
    this.items = const [],
    required this.created,
    required this.updated,
  });

  /// Never shown; never reused, even if the collection is deleted.
  final String id;
  final String title;
  final String description;
  final CollectionVisibility visibility;

  /// A custom cover picked from this device's photos. It lives only on this device (see
  /// [Collections.syncSnapshot]): another of your devices, or someone who imports this
  /// collection's share code, sees the poster collage instead.
  final String? coverPath;

  final List<Media> items;
  final DateTime created;
  final DateTime updated;

  Collection copyWith({
    String? title,
    String? description,
    CollectionVisibility? visibility,
    Object? coverPath = _unset,
    List<Media>? items,
    DateTime? updated,
  }) => Collection(
    id: id,
    title: title ?? this.title,
    description: description ?? this.description,
    visibility: visibility ?? this.visibility,
    coverPath: identical(coverPath, _unset) ? this.coverPath : coverPath as String?,
    items: items ?? this.items,
    created: created,
    updated: updated ?? this.updated,
  );
}

const _unset = Object();

/// Your collections: stored on this device, synced (titles, order, items — not the custom cover
/// image's bytes) to your other devices on the same account, same as My List.
class Collections {
  static final list = ValueNotifier<List<Collection>>(const []);
  static const _key = 'collections.v1';
  static const _uuid = Uuid();
  static SharedPreferences? _prefs;

  static Future<void> initialize() async {
    final p = _prefs = await SharedPreferences.getInstance();
    try {
      final raw = p.getString(_key);
      if (raw == null) return;
      final all = (json.decode(raw) as List).cast<Map<String, dynamic>>();
      list.value = [for (final j in all) ?_fromJson(j)]..sort((a, b) => a.created.compareTo(b.created));
    } catch (_) {}
  }

  static Future<void> _persist() async {
    final p = _prefs;
    if (p == null) return;
    await p.setString(_key, json.encode([for (final c in list.value) _toJson(c)]));
  }

  static Collection? of(String id) => list.value.where((c) => c.id == id).firstOrNull;

  // ── making and changing ──

  static Future<Collection> create({required String title, String description = '', CollectionVisibility visibility = CollectionVisibility.private}) async {
    final now = DateTime.now();
    final c = Collection(id: _uuid.v4(), title: title.trim(), description: description.trim(), visibility: visibility, created: now, updated: now);
    list.value = [...list.value, c];
    await _persist();
    return c;
  }

  static Future<void> _update(String id, Collection Function(Collection c) change) async {
    final at = list.value.indexWhere((c) => c.id == id);
    if (at < 0) return;
    final next = [...list.value];
    next[at] = change(next[at]).copyWith(updated: DateTime.now());
    list.value = next;
    await _persist();
  }

  static Future<void> rename(String id, {required String title, required String description}) =>
      _update(id, (c) => c.copyWith(title: title.trim(), description: description.trim()));

  static Future<void> setVisibility(String id, CollectionVisibility v) => _update(id, (c) => c.copyWith(visibility: v));

  static Future<void> reorder(String id, int oldIndex, int newIndex) => _update(id, (c) {
    final items = [...c.items];
    if (newIndex > oldIndex) newIndex -= 1;
    final m = items.removeAt(oldIndex);
    items.insert(newIndex, m);
    return c.copyWith(items: items);
  });

  static Future<void> addMedia(String id, Media media) => _update(id, (c) {
    if (c.items.any((m) => m.key == media.key)) return c;
    return c.copyWith(items: [...c.items, media]);
  });

  static Future<void> removeMedia(String id, String mediaKey) => _update(id, (c) => c.copyWith(items: c.items.where((m) => m.key != mediaKey).toList()));

  static Future<void> delete(String id) async {
    final gone = of(id);
    list.value = list.value.where((c) => c.id != id).toList();
    await _persist();
    final path = gone?.coverPath;
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }

  /// Copies [source] (a file picked on this device) in as the collection's custom cover,
  /// replacing any earlier one. Stays only on this device — see [Collection.coverPath].
  static Future<void> setCover(String id, File source) async {
    final dir = await getApplicationDocumentsDirectory();
    final covers = Directory('${dir.path}/collection_covers')..createSync(recursive: true);
    final dest = File('${covers.path}/$id${_ext(source.path)}');
    await source.copy(dest.path);
    final old = of(id)?.coverPath;
    await _update(id, (c) => c.copyWith(coverPath: dest.path));
    if (old != null && old != dest.path) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
  }

  static Future<void> clearCover(String id) async {
    final old = of(id)?.coverPath;
    await _update(id, (c) => c.copyWith(coverPath: null));
    if (old != null) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
  }

  static String _ext(String path) {
    final dot = path.lastIndexOf('.');
    return dot < 0 ? '.jpg' : path.substring(dot);
  }

  // ── share codes: a collection's title, description, visibility and items, as text ──

  /// A pastable code for [id] (null if it doesn't exist, or it's private). The custom cover's
  /// picture never travels in it — only CineHades data does.
  static String? exportCode(String id) {
    final c = of(id);
    if (c == null || c.visibility == CollectionVisibility.private) return null;
    final body = json.encode({
      'title': c.title,
      'description': c.description,
      'items': [for (final m in c.items) _mediaJson(m)],
    });
    return 'cinehades-collection:${base64Url.encode(utf8.encode(body))}';
  }

  /// Makes a new collection of your own from a code someone shared. Throws [FormatException] on
  /// anything that isn't one of these codes.
  static Future<Collection> importCode(String code) async {
    final raw = code.trim();
    const prefix = 'cinehades-collection:';
    if (!raw.startsWith(prefix)) throw const FormatException("That doesn't look like a CineHades collection code.");
    final body = json.decode(utf8.decode(base64Url.decode(raw.substring(prefix.length)))) as Map<String, dynamic>;
    final now = DateTime.now();
    final c = Collection(
      id: _uuid.v4(),
      title: (body['title'] as String?)?.trim().isNotEmpty == true ? body['title'] as String : 'Imported collection',
      description: (body['description'] as String?) ?? '',
      items: [for (final j in (body['items'] as List).cast<Map<String, dynamic>>()) ?_mediaFromJson(j)],
      created: now,
      updated: now,
    );
    list.value = [...list.value, c];
    await _persist();
    return c;
  }

  // ── json ──

  static Map<String, dynamic> _mediaJson(Media m) => {
    'id': m.id,
    'title': m.title,
    'tv': m.isTv,
    'overview': m.overview,
    'poster_path': m.posterPath,
    'backdrop_path': m.backdropPath,
    'vote_average': m.rating,
    'genre_ids': m.genreIds,
    'popularity': m.popularity,
    'vote_count': m.voteCount,
    'date': m.date.isNotEmpty ? m.date : (m.year ?? ''),
    if (m.anime) 'anime': true,
    ...m.addonFields,
  };

  static Media? _mediaFromJson(Map<String, dynamic> j) {
    try {
      final tv = j['tv'] as bool;
      final date = (j['date'] ?? '') as String;
      return Media.fromJson({...j, tv ? 'first_air_date' : 'release_date': date}, tv: tv);
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> _toJson(Collection c) => {
    'id': c.id,
    'title': c.title,
    'description': c.description,
    'visibility': c.visibility.name,
    'cover': c.coverPath,
    'items': [for (final m in c.items) _mediaJson(m)],
    'created': c.created.millisecondsSinceEpoch,
    'updated': c.updated.millisecondsSinceEpoch,
  };

  static Collection? _fromJson(Map<String, dynamic> j) {
    try {
      return Collection(
        id: j['id'] as String,
        title: j['title'] as String,
        description: (j['description'] as String?) ?? '',
        visibility: CollectionVisibility.values.firstWhere((v) => v.name == j['visibility'], orElse: () => CollectionVisibility.private),
        coverPath: j['cover'] as String?,
        items: [for (final m in (j['items'] as List).cast<Map<String, dynamic>>()) ?_mediaFromJson(m)],
        created: DateTime.fromMillisecondsSinceEpoch((j['created'] as num).toInt()),
        updated: DateTime.fromMillisecondsSinceEpoch((j['updated'] as num).toInt()),
      );
    } catch (_) {
      return null;
    }
  }

  // ── account sync: title, description, visibility, order and items — never the cover picture,
  // which is a file only this device has (a synced device shows the poster collage instead) ──

  static Future<Map<String, Map<String, dynamic>>> syncSnapshot() async {
    final j = <String, Map<String, dynamic>>{};
    for (final c in list.value) {
      final m = _toJson(c);
      m.remove('cover');
      j[c.id] = m;
    }
    return j;
  }

  static Future<void> syncApply(String key, Map<String, dynamic>? data) async {
    final mine = of(key)?.coverPath;
    final others = list.value.where((c) => c.id != key).toList();
    if (data == null) {
      list.value = others;
    } else {
      final incoming = _fromJson({...data, 'id': key, 'cover': mine});
      if (incoming != null) list.value = [...others, incoming]..sort((a, b) => a.created.compareTo(b.created));
    }
    await _persist();
  }
}
