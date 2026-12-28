import 'dart:convert';
import 'dart:typed_data';

/// Pure-Dart FIPS 180-4 SHA-256 digest helpers with zero external dependencies.
final Uint32List _sha256K = Uint32List.fromList([
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]);

int _rotr32(int value, int shift) {
  final v = value & 0xFFFFFFFF;
  return ((v >> shift) | (v << (32 - shift))) & 0xFFFFFFFF;
}

/// Computes the lowercase 64-character hex SHA-256 digest of [bytes]
/// using typed [Uint8List]/[Uint32List] buffers to avoid boxed heap allocations.
String sha256Hex(List<int> bytes) {
  final len = bytes.length;
  final paddedLen = ((len + 9 + 63) ~/ 64) * 64;
  final padded = Uint8List(paddedLen);
  if (bytes is Uint8List) {
    padded.setRange(0, len, bytes);
  } else {
    for (var i = 0; i < len; i++) {
      padded[i] = bytes[i] & 0xFF;
    }
  }
  padded[len] = 0x80;

  final bitLength = len * 8;
  final data = ByteData.sublistView(padded);
  data.setUint32(paddedLen - 8, bitLength ~/ 0x100000000, Endian.big);
  data.setUint32(paddedLen - 4, bitLength & 0xFFFFFFFF, Endian.big);

  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  final w = Uint32List(64);
  for (var offset = 0; offset < paddedLen; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = data.getUint32(offset + (i * 4), Endian.big);
    }
    for (var i = 16; i < 64; i++) {
      final w15 = w[i - 15];
      final w2 = w[i - 2];
      final s0 = _rotr32(w15, 7) ^ _rotr32(w15, 18) ^ (w15 >> 3);
      final s1 = _rotr32(w2, 17) ^ _rotr32(w2, 19) ^ (w2 >> 10);
      w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }

    var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
    for (var i = 0; i < 64; i++) {
      final s1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
      final ch = (e & f) ^ ((~e & 0xFFFFFFFF) & g);
      final temp1 = (h + s1 + ch + _sha256K[i] + w[i]) & 0xFFFFFFFF;
      final s0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xFFFFFFFF;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xFFFFFFFF;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xFFFFFFFF;
    }

    h0 = (h0 + a) & 0xFFFFFFFF;
    h1 = (h1 + b) & 0xFFFFFFFF;
    h2 = (h2 + c) & 0xFFFFFFFF;
    h3 = (h3 + d) & 0xFFFFFFFF;
    h4 = (h4 + e) & 0xFFFFFFFF;
    h5 = (h5 + f) & 0xFFFFFFFF;
    h6 = (h6 + g) & 0xFFFFFFFF;
    h7 = (h7 + h) & 0xFFFFFFFF;
  }

  final out = StringBuffer()
    ..write(h0.toRadixString(16).padLeft(8, '0'))
    ..write(h1.toRadixString(16).padLeft(8, '0'))
    ..write(h2.toRadixString(16).padLeft(8, '0'))
    ..write(h3.toRadixString(16).padLeft(8, '0'))
    ..write(h4.toRadixString(16).padLeft(8, '0'))
    ..write(h5.toRadixString(16).padLeft(8, '0'))
    ..write(h6.toRadixString(16).padLeft(8, '0'))
    ..write(h7.toRadixString(16).padLeft(8, '0'));
  return out.toString();
}

/// Computes the lowercase 64-character hex SHA-256 digest of UTF-8 [input].
String sha256String(String input) => sha256Hex(utf8.encode(input));
