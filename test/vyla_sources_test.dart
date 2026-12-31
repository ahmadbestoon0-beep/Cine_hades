// The sources ported from the Vyla SDK: the 17 of 11 Dec 2026, plus the 16 added
// 29 Dec 2026 in the SDK 1.46 re-scrape (lib/data/sources/film_sources/vyla146.dart
// and plyx in scrapers.dart).
//
// With VYSE_LIVE_SOURCES=1 each source is asked for a film and an episode:
//   $env:VYSE_LIVE_SOURCES=1; flutter test test/vyla_sources_test.dart
//   $env:VYSE_LIVE_SOURCES=1; $env:VYSE_ONLY="bikiniflix,vidy"; flutter test test/vyla_sources_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vyse_tv/data/net.dart';
import 'package:vyse_tv/data/playback/stream_proxy.dart';
import 'package:vyse_tv/data/sources/film_sources/film_sources.dart';

void main() {
  group('live (VYSE_LIVE_SOURCES=1)', () {
    final live = Platform.environment['VYSE_LIVE_SOURCES'] == '1';
    const added = [
      'bikiniflix', '4movies', 'hdhub', 'cinezo', 'cyneva', 'streamlyfun',
      'reeflix', 'play4u', 'cinemaos', 'vidy', 'xpass', 'fusionmovies',
      'hicine', '4khdhub', 'vegamovies', 'subsl', 'tattooin',
      // SDK 1.46 refresh (29 Dec 2026)
      '02movie', 'hyper', 'flaxmovies', 'vidrift', 'vpn84', 'stardusty',
      'radicalmovies', 'nhdapi', 'aether', 'fmovies4u', 'vidprime',
      'movienerds', 'plyx', 'chillflix', 'cinevu', 'tungtube',
      // VidSrc (vidsrcmov.js): ported in vidsrc.dart with the ChaCha20 key recovered
      // from its WASM module rather than by running the module.
      'vidsrcmov',
    ];
    final only = Platform.environment['VYSE_ONLY']?.split(',');
    for (final id in added.where((id) => only == null || only.contains(id))) {
      for (final (what, tmdb, tv) in [('Interstellar', 157336, false), ('Breaking Bad S1E1', 1396, true)]) {
        test('$id plays $what', () async {
          final source = filmSources.firstWhere((s) => s.id == id, orElse: () => throw StateError('source "$id" not in filmSources'));
          final session = FilmSession(tmdbId: tmdb, isTv: tv, season: tv ? 1 : null, episode: tv ? 1 : null, order: [source]);
          final t = Stopwatch()..start();
          final hit = await session.firstHit(stop: () => false);
          final links = session.sources.single.links;
          final ms = t.elapsedMilliseconds;
          // ignore: avoid_print
          print('$id $what: ${links.length} links in ${ms}ms; '
              '${hit == null ? 'none played' : 'plays ${hit.stream!.url.length > 100 ? '${hit.stream!.url.substring(0, 100)}…' : hit.stream!.url}'}');
          expect(hit, isNotNull, reason: '$id returned no playable stream for $what in ${ms}ms');
        }, skip: live ? null : 'set VYSE_LIVE_SOURCES=1', timeout: const Timeout(Duration(seconds: 30)));
      }
    }
  });
}
