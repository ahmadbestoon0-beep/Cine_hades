// "Sync with an existing subtitle" (lib/data/subtitles/ref_sync.dart) and the cue
// reading behind it: a file in use timed against a reference subtitle from their
// matching lines — a plain shift, a frame-rate slide, and the refusals (another
// language's lines, too little evidence) that must leave the timing alone.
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

    test('another language’s lines match nothing and change nothing', () {
      final current = [
        for (var i = 0; i < film.length; i++) (film[i].$1, film[i].$2, 'Completely other words $i'),
      ];
      expect(syncWithReference(current, film), isNull);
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
