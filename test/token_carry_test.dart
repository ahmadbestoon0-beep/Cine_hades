// The token-carrying pieces of VidSrc playback: the probe's carried token
// (film_sources.dart withCarriedToken, used by _hlsAnswers) and the relay's
// JPEG-picture piece count (stream_proxy.dart photoBytes, the SDK's rule).
import 'package:flutter_test/flutter_test.dart';
import 'package:vyse_tv/data/playback/stream_proxy.dart';
import 'package:vyse_tv/data/sources/film_sources/film_sources.dart';

void main() {
  group('withCarriedToken', () {
    test('carries the token onto a bare address', () {
      expect(withCarriedToken('https://a.b.co/v/1/index.m3u8', 'tok'), 'https://a.b.co/v/1/index.m3u8?token=tok');
      expect(withCarriedToken('https://a.b.co/v/1/seg.ts?x=1', 'tok'), 'https://a.b.co/v/1/seg.ts?x=1&token=tok');
    });

    test('leaves an address that has its own token alone', () {
      expect(withCarriedToken('https://a.b.co/v.m3u8?token=own', 'tok'), 'https://a.b.co/v.m3u8?token=own');
      expect(withCarriedToken('https://a.b.co/v.m3u8?x=1&token=own', 'tok'), 'https://a.b.co/v.m3u8?x=1&token=own');
    });

    test('no token, no change', () {
      expect(withCarriedToken('https://a.b.co/v.m3u8', null), 'https://a.b.co/v.m3u8');
      expect(withCarriedToken('https://a.b.co/v.m3u8', ''), 'https://a.b.co/v.m3u8');
    });
  });

  group('photoBytes', () {
    // /staticp/<a>/<b>/<22 chars>-<hex>.jpg: the cut is the hex value less the
    // head of the first block, as the SDK counts it.
    final a = '0' * 7 + 'a' * 25;
    final b = 'b' * 32;
    final name = 'c' * 22;

    test('counts the picture bytes the address carries', () {
      expect(StreamProxy.photoBytes('https://cdn.example.com/staticp/$a/$b/$name-f4240.jpg'), 1000000);
      expect(StreamProxy.photoBytes('https://cdn.example.com/staticp/$a/$b/$name-f4240.jpg?token=x'), 1000000);
    });

    test('other addresses are not picture pieces', () {
      expect(StreamProxy.photoBytes('https://cdn.example.com/v/seg1.ts'), 0);
      expect(StreamProxy.photoBytes('https://cdn.example.com/staticp/$a/$b/$name-f4240.png'), 0);
      // a head that already runs past the end value counts nothing
      final bigHead = 'f' * 32;
      expect(StreamProxy.photoBytes('https://cdn.example.com/staticp/$bigHead/$b/$name-1.jpg'), 0);
      expect(StreamProxy.photoBytes(''), 0);
    });
  });
}
