// VidSrc's decryption, without the network: the ChaCha20 block against the RFC 8439
// vector, a key handed over in the API metadata, and a key recovered from a made-up WASM
// module (two 32-byte data blocks at the offsets its bytecode reads, XORed — the real
// layout, with a decoy block alongside). The ciphertexts were made with the reference
// ChaCha20 (counter from 0, 12-byte nonce prefix). The live chain is in
// vyla_sources_test.dart under VYSE_LIVE_SOURCES=1.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vyse_tv/data/sources/film_sources/vidsrc.dart';

String _hex(List<int> bytes) => [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join('');

List<int> _uleb(int n) {
  final out = <int>[];
  var v = n;
  do {
    var b = v & 0x7f;
    v >>= 7;
    if (v > 0) b |= 0x80;
    out.add(b);
  } while (v > 0);
  return out;
}

List<int> _section(int id, List<int> body) => [id, ..._uleb(body.length), ...body];

List<int> _segment(int offset, List<int> bytes) => [0, 0x41, ..._uleb(offset), 0x0b, ..._uleb(bytes.length), ...bytes];

/// A module whose code reads 32 bytes at 0 and 32 at 512 and XORs them (the pattern the
/// key recovery scans for), with those blocks and a decoy in its data section.
List<int> _wasmWithKey() {
  final a = List<int>.filled(32, 0xAA);
  final b = List<int>.filled(32, 0xBB);
  final decoy = List<int>.filled(64, 0xCC);
  const code = [0x01, 0x41, 0x00, 0x28, 0x02, 0x00, 0x41, 0x80, 0x04, 0x28, 0x02, 0x00, 0x73, 0x0b];
  return [
    0, 0x61, 0x73, 0x6d, 1, 0, 0, 0,
    ..._section(10, code),
    ..._section(11, [..._uleb(3), ..._segment(0, a), ..._segment(512, b), ..._segment(1024, decoy)]),
  ];
}

void main() {
  test('the ChaCha20 block is the RFC 8439 one', () {
    final key = [for (var i = 0; i < 32; i++) i];
    final nonce = [0x00, 0x00, 0x00, 0x09, 0x00, 0x00, 0x00, 0x4a, 0x00, 0x00, 0x00, 0x00];
    expect(
      _hex(vidsrcChaChaBlock(key, nonce, 1)),
      '10f1e7e4d13b5915500fdd1fa32071c4c7d1f4c733c068030422aa9ac3d46c4ed2826446079faa0914c2'
      'd705d98b02a2b5129cd1de164eb9cbd083e8a2503c4e',
    );
  });

  test('a key in the metadata opens the stream URLs', () async {
    final urls = await vidsrcStreamUrls({
      'key': '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
      'data': {
        'stream_urls':
            'AAECAwQFBgcICQoLeE6FYbKxe7JcXO7dDQyntPa+tqe184TAygK0MucPpkG9i+4V/u8DX+6XfmISR1JpZ2DOenx02ZfhO2e7FzU=',
      },
    }, const {});
    expect(urls, ['https://example.com/master.m3u8', 'https://example.com/other.m3u8']);
  });

  test('the key is recovered from the WASM module when the metadata has none', () async {
    final urls = await vidsrcStreamUrls({
      'data': {
        'stream_urls':
            'AAECAwQFBgcICQoLUGtNLkZn1Ncmwg3balekW11pwUMb8KNN5FZfF4RWvif+y3ahSxYQwjiNdA5t7qxNOqJAt/CPUNEYshdg1k0=',
      },
      'vs': {'wasm': base64.encode(_wasmWithKey())},
    }, const {});
    expect(urls, ['https://example.com/master.m3u8', 'https://example.com/other.m3u8']);
  });

  test('a wrong key and no module give nothing, and plain answers pass through', () async {
    expect(
      await vidsrcStreamUrls({
        'key': '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
        'data': {
          'stream_urls':
              'AAECAwQFBgcICQoLGrJxnMAm9mHZchw/wzZI4oNuMDVUsWbZWXOjgEmEQ+2EXAlH2PAIltCqqhzwyFMqJD3iM+1FOX0vjHCgqyw=',
        },
      }, const {}),
      isEmpty,
    );
    expect(
      await vidsrcStreamUrls({
        'data': {
          'stream_urls': ['https://example.com/plain.m3u8'],
        },
      }, const {}),
      ['https://example.com/plain.m3u8'],
    );
  });

  test('only a JWT-shaped answer counts as a minted token', () {
    expect(vidsrcLooksJwt('eyJ.${'a' * 100}.${'b' * 60}'), isTrue);
    expect(vidsrcLooksJwt('a plain apology from a rate limiter'), isFalse);
    expect(vidsrcLooksJwt('<html><body>blocked</body></html>'), isFalse);
    expect(vidsrcLooksJwt('eyJ.short'), isFalse);
  });
}
