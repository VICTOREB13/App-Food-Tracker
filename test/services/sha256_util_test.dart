import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';

void main() {
  group('SHA-256 pure-Dart utility tests', () {
    test('matches official NIST FIPS 180-4 test vectors', () {
      expect(
        sha256String(''),
        equals('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'),
      );
      expect(
        sha256String('abc'),
        equals('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'),
      );
      expect(
        sha256String('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        equals('248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1'),
      );
    });

    test('handles binary bytes and UTF-8 multibyte text', () {
      expect(
        sha256Hex(const [0x00, 0x01, 0x02, 0xFF, 0x80, 0x7F]),
        equals('76d3f9e801976304b3d22e470369c39a1b01b044016366d49222f641c66f7176'),
      );
      expect(
        sha256String('Comida casera: plátano y café'),
        equals('3deddda625445b0b5946893cfa0079946fbb1495105818a9bcce4ca51adb0673'),
      );
    });

    test('handles block padding boundaries (55, 56, and 64 bytes)', () {
      expect(
        sha256String('a' * 55),
        equals('9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318'),
      );
      expect(
        sha256String('a' * 56),
        equals('b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a'),
      );
      expect(
        sha256String('a' * 64),
        equals('ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb'),
      );
    });
  });
}
