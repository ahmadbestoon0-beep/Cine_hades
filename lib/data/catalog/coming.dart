import '../anime/anilist.dart';
import 'discover.dart' show discoverGenres;
import 'tmdb.dart';
import 'unreleased.dart';

/// One thing still to come: a film, a series or an anime, with the day it lands.
/// What the Coming Soon tab counts down to (to the second, from that day's midnight).
class ComingItem {
  const ComingItem({
    required this.title,
    required this.date,
    required this.kindLabel,
    this.poster,
    this.backdrop,
    this.genres = const [],
    this.overview = '',
    this.media,
    this.anime,
  });

  final String title;
  final DateTime date;
  final String kindLabel; // Movie | Series | Anime
  final String? poster;
  final String? backdrop;
  final List<String> genres;
  final String overview;
  final Media? media;
  final Anime? anime;

  bool get isAnime => anime != null;
}

/// The Coming Soon tab's lists (Movies / TV Shows from TMDB, Anime from AniList):
/// everything dated from today on, soonest first, a few pages deep so its search has
/// something to search. A title already out never appears.
abstract final class Coming {
  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static List<String> _genreNames(Media m, {int max = 3}) {
    final out = <String>[];
    for (final id in m.genreIds) {
      for (final g in discoverGenres) {
        if (g.idFor(tv: m.isTv) == id && !out.contains(g.name)) out.add(g.name);
      }
      if (out.length >= max) break;
    }
    return out;
  }

  static ComingItem _fromMedia(Media m) {
    final d = DateTime.tryParse(m.date.length >= 10 ? m.date.substring(0, 10) : m.date);
    return ComingItem(
      title: m.title,
      date: d ?? DateTime.now(),
      kindLabel: m.kind,
      poster: m.poster(),
      backdrop: m.backdrop(),
      genres: _genreNames(m),
      overview: m.overview,
      media: m,
    );
  }

  static Future<List<ComingItem>> _tmdb({required bool tv}) async {
    final today = _ymd(DateTime.now());
    final out = <ComingItem>[];
    for (var p = 1; p <= 3; p++) {
      final page = await Tmdb.list(
        tv ? '/discover/tv' : '/discover/movie',
        tv: tv,
        query: {
          if (tv) 'first_air_date.gte': today else 'primary_release_date.gte': today,
          'sort_by': tv ? 'first_air_date.asc' : 'primary_release_date.asc',
          'include_adult': 'false',
          'vote_count.gte': '3',
          'page': '$p',
        },
      );
      out.addAll([for (final m in page) if (Unreleased.notOut(m)) _fromMedia(m)]);
      if (page.length < 20) break;
    }
    out.sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  static Future<List<ComingItem>> movies() => _tmdb(tv: false);
  static Future<List<ComingItem>> shows() => _tmdb(tv: true);

  static Future<List<ComingItem>> anime() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final out = <ComingItem>[];
    final seen = <int>{};
    for (var p = 1; p <= 2; p++) {
      final r = await AniList.browse(
        const AnimeQuery(statuses: {'NOT_YET_RELEASED'}, sort: AnimeSort.popular),
        page: p,
      );
      for (final a in r.items) {
        final started = a.started;
        if (started == null || !seen.add(a.id)) continue;
        final day = DateTime(started.year, started.month, started.day);
        if (day.isBefore(today)) continue;
        out.add(ComingItem(
          title: a.title,
          date: day,
          kindLabel: 'Anime',
          poster: a.cover,
          backdrop: a.banner ?? a.cover,
          genres: a.genres.take(3).toList(),
          overview: a.description,
          anime: a,
        ));
      }
      if (!r.hasMore) break;
    }
    out.sort((a, b) => a.date.compareTo(b.date));
    return out.take(80).toList();
  }
}
