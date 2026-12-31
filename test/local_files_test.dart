// The Local tab's file list logic: which names count as videos, how a file name becomes its
// title, and the saved list round-tripping through JSON. Pure logic — no picker, no player.

import 'package:flutter_test/flutter_test.dart';
import 'package:vyse_tv/screens/local/local_page.dart';

void main() {
  group('isVideoPath', () {
    test('accepts the usual video extensions, any case', () {
      for (final p in ['/m/Interstellar.mkv', '/m/a.MP4', 'x.webm', 'y.mov', 'z.m4v', 'w.avi']) {
        expect(isVideoPath(p), isTrue, reason: p);
      }
    });
    test('rejects subtitles, pictures and extensionless names', () {
      for (final p in ['/m/subs.srt', '/m/poster.jpg', '/m/noext', '/m/readme.txt']) {
        expect(isVideoPath(p), isFalse, reason: p);
      }
    });
  });

  group('localTitleOf', () {
    test('drops the extension and turns separators into spaces', () {
      expect(localTitleOf('Interstellar.2014.1080p.WEB-DL.mkv'), 'Interstellar 2014 1080p WEB-DL');
      expect(localTitleOf('My_Movie.mp4'), 'My Movie');
      expect(localTitleOf('plain name'), 'plain name');
    });
  });

  group('localSizeLabel', () {
    test('formats bytes', () {
      expect(localSizeLabel(0), '');
      expect(localSizeLabel(512), '512 B');
      expect(localSizeLabel(1536), '1.5 KB');
      expect(localSizeLabel(2 * 1024 * 1024 * 1024), '2.0 GB');
    });
  });

  group('localStoredName', () {
    test('keeps a free name, suffixes a taken one', () {
      expect(localStoredName('a.mkv', {'b.mkv'}), 'a.mkv');
      expect(localStoredName('a.mkv', {'a.mkv'}), 'a (1).mkv');
      expect(localStoredName('a.mkv', {'a.mkv', 'a (1).mkv'}), 'a (2).mkv');
      expect(localStoredName('noext', {'noext'}), 'noext (1)');
    });
  });

  group('saved list', () {
    test('round-trips through JSON, resume included', () {
      const files = [
        LocalVideoFile(path: '/m/a.mkv', name: 'a.mkv', size: 10, addedMs: 5, posMs: 123000),
        LocalVideoFile(path: '/m/b.mp4', name: 'b.mp4'),
      ];
      final back = parseLocalFiles(encodeLocalFiles(files));
      expect(back, hasLength(2));
      expect(back.first.path, '/m/a.mkv');
      expect(back.first.posMs, 123000);
      expect(back.last.posMs, 0);
    });
    test('junk in, nothing out', () {
      expect(parseLocalFiles('not json'), isEmpty);
      expect(parseLocalFiles('{"a":1}'), isEmpty);
      expect(parseLocalFiles('[{"x":1}, 42, null]'), isEmpty);
      expect(parseLocalFiles('[]'), isEmpty);
    });
    test('folder and extension come from the path', () {
      const f = LocalVideoFile(path: '/storage/emulated/0/Movies/Interstellar.mkv', name: 'Interstellar.mkv');
      expect(f.ext, 'mkv');
      expect(f.folder, 'Movies');
      expect(f.title, 'Interstellar');
    });
  });
}
