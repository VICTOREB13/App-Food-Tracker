import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';

void main() {
  group('sha256_util (typed buffer FIPS 180-4 parity)', () {
    test('matches NIST SHA-256 test vectors for empty string and abc', () {
      expect(
        sha256String(''),
        equals('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'),
      );
      expect(
        sha256String('abc'),
        equals('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'),
      );
    });

    test('matches known multi-block and padding-boundary vectors', () {
      expect(
        sha256String('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        equals('248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1'),
      );
      // 112 bytes: spans two 64-byte blocks cleanly.
      expect(
        sha256String(
          'abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmno'
          'ijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu',
        ),
        equals('cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1'),
      );
    });

    test('produces identical digest for Uint8List and boxed List<int> across block sizes', () {
      for (final length in [0, 1, 55, 56, 63, 64, 65, 119, 128, 257]) {
        final boxed = List<int>.generate(length, (i) => (i * 37) & 0xFF);
        final typed = Uint8List.fromList(boxed);
        expect(sha256Hex(typed), equals(sha256Hex(boxed)));
      }
    });

    test('matches sha256String for UTF-8 encoded multi-byte input', () {
      const sample = 'Pollo a la plancha con arroz — 650 kcal';
      expect(sha256Hex(utf8.encode(sample)), equals(sha256String(sample)));
    });
  });
}
