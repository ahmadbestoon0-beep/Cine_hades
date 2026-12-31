// "Sync with an existing subtitle" (lib/data/subtitles/ref_sync.dart) and the cue
// reading behind it: a file in use timed against a reference subtitle — by their
// matching lines (a plain shift, a frame-rate slide), or by their timings alone when
// the files share no words (another language), and the refusals (a different title,
// too little evidence) that must leave the timing alone.
import 'dart:math' show Random;

import 'package:flutter_test/flutter_test.dart';
import 'package:vyse_tv/data/subtitles/ref_sync.dart';
import 'package:vyse_tv/screens/player/subtitle_sync_panel.dart' show parseCues;

typedef _Cue = (double, double, String);

/// A film's lines: one every 3 seconds, numbered so each is unique, with a repeated
/// line every thirteenth.
List<_Cue> _film(int n) {
  var t = 4.0;
  final out = <_Cue>[];
  for (var i = 0; i < n; i++) {
    out.add((t, t + 2.0, i % 13 == 12 ? 'Yes.' : 'Line number $i goes here now'));
    t += 3.0;
  }
  return out;
}

List<_Cue> _moved(List<_Cue> cues, double Function(double start) map) => [
      for (final c in cues) (map(c.$1), map(c.$2), c.$3),
    ];

/// A film's lines at irregular starts (a regular grid would be useless for judging the
/// timing fit: any whole-grid shift lines up just as well). Spacings follow the
/// auto-sync suite's filmLines, so its proven fits/unclear shapes carry over.
List<_Cue> _irregularFilm(int seed, {String words = 'Line', double until = 7200}) {
  final rnd = Random(seed);
  final out = <_Cue>[];
  var t = 4.0;
  while (t < until) {
    final d = 1 + rnd.nextDouble() * 2.5;
    out.add((t, t + d, '$words ${out.length}'));
    t += d + const [.1, .2, .4, .8, 1.5, 3, 6][rnd.nextInt(7)];
  }
  return out;
}

void main() {
  group('syncWithReference', () {
    final film = _film(300);

    test('a constant shift is found exactly', () {
      final result = syncWithReference(_moved(film, (s) => s + 3.7), film);
      expect(result, isNotNull);
      expect(result!.drift, isFalse);
      expect(result.offset, closeTo(-3.7, 0.01));
      expect(result.matched, greaterThan(250));
      // the current file's line lands on the reference's time
      expect(result.map.filmAt(film[100].$1 + 3.7), closeTo(film[100].$1, 0.01));
    });

    test('a frame-rate slide becomes a speed, right to the end of the film', () {
      // the file in use was timed at 25 fps against a 23.976 film (plus a 2 s head start)
      final result = syncWithReference(_moved(film, (s) => s * (25 / 23.976) + 2.0), film);
      expect(result, isNotNull);
      expect(result!.drift, isTrue);
      expect(result.map.parts.single.$2, closeTo(23.976 / 25, 0.002));
      final late = film[280];
      expect(result.map.filmAt(late.$1 * (25 / 23.976) + 2.0), closeTo(late.$1, 0.5));
    });

    test('lines the other file words differently, or lacks, do not derail it', () {
      final current = <_Cue>[
        for (var i = 0; i < film.length; i++)
          if (i % 10 != 0)
            (
              film[i].$1 + 12.4,
              film[i].$2 + 12.4,
              i % 3 == 0 ? film[i].$3.replaceAll('number', 'no.') : film[i].$3,
            ),
      ];
      final result = syncWithReference(current, film);
      expect(result, isNotNull);
      expect(result!.offset, closeTo(-12.4, 0.01));
    });

    test('another language’s lines still sync, by timing alone', () {
      // the same dialogue at the same moments, timed 12.4 s later and in words the
      // reference does not contain at all: no line can be paired by its words, so the
      // timings carry it — and only the timings move.
      final reference = _irregularFilm(31);
      final current = [
        for (var i = 0; i < reference.length; i++) (reference[i].$1 + 12.4, reference[i].$2 + 12.4, 'Completely other words $i'),
      ];
      final result = syncWithReference(current, reference);
      expect(result, isNotNull);
      final early = reference[100];
      expect(result!.map.filmAt(early.$1 + 12.4), closeTo(early.$1, .5), reason: 'the map moves the line onto the reference’s time');
      final late = reference[reference.length - 20];
      expect(result.map.filmAt(late.$1 + 12.4), closeTo(late.$1, .5));
      expect(result.matched, greaterThan(reference.length ~/ 2));
    });

    test('a file timed independently, line by line, still syncs by rhythm', () {
      // another language, another translator: the same dialogue, but every line's
      // start was placed by hand up to 0.6 s away from where the reference puts it —
      // too loose for the close timings fit, so the rhythm fit has to carry it.
      final reference = _irregularFilm(41);
      final rnd = Random(7);
      final current = [
        for (var i = 0; i < reference.length; i++)
          (reference[i].$1 + 12.4 + (rnd.nextDouble() * 2 - 1) * .6, reference[i].$2 + 12.4, 'Completely other words $i'),
      ];
      final result = syncWithReference(current, reference);
      expect(result, isNotNull);
      final mid = reference[reference.length ~/ 2];
      expect(result!.map.filmAt(mid.$1 + 12.4), closeTo(mid.$1, 1.2));
      final late = reference[reference.length - 20];
      expect(result.map.filmAt(late.$1 + 12.4), closeTo(late.$1, 1.2));
    });

    test('a different title does not sync even by rhythm', () {
      final reference = _irregularFilm(41);
      final current = _irregularFilm(43, words: 'Other');
      expect(syncWithReference(current, reference), isNull);
    });

    test('a different title’s lines match nothing and change nothing', () {
      // another film entirely: other words, other timings (the auto-sync suite’s
      // unclear shape: two different Random films, one as each side).
      final reference = _irregularFilm(36);
      final current = _irregularFilm(37, words: 'Other');
      expect(syncWithReference(current, reference), isNull);
    });

    test('too few lines is too little evidence', () {
      final few = _film(4);
      expect(syncWithReference(_moved(few, (s) => s + 5), few), isNull);
    });
  });

  group('normalizeCueText', () {
    test('tags, sounds, speaker labels and punctuation go; the words stay, in any script', () {
      expect(normalizeCueText('<i>MARIA:</i> [door creaks] Hello, World!'), 'hello world');
      expect(normalizeCueText('- {\\an8}Bonjour... ça va ?'), 'bonjour ça va');
      expect(normalizeCueText('مرحبا بالعالم!'), contains('مرحبا'));
    });
  });

  group('parseCues', () {
    test('reads ASS/SSA dialogue lines, commas and all', () {
      final cues = parseCues('''
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:01.00,0:00:03.50,Default,,0,0,0,,{\\pos(10,10)}Hello, there\\Nworld
Dialogue: 0,0:00:04.00,0:00:06.00,Default,,0,0,0,,Second line
''');
      expect(cues, hasLength(2));
      expect(cues[0].start, 1.0);
      expect(cues[0].end, 3.5);
      expect(cues[0].text, 'Hello, there world');
      expect(cues[1].text, 'Second line');
    });

    test('still reads SRT', () {
      final cues = parseCues('1\n00:00:01,000 --> 00:00:02,000\nPlain line\n');
      expect(cues, hasLength(1));
      expect(cues.single.text, 'Plain line');
    });
  });
}
