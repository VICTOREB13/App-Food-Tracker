import 'package:flutter/foundation.dart';

/// Immutable metadata for a single APK release asset keyed by ABI variant.
@immutable
class ApkAsset {
  static final RegExp sha256HexPattern = RegExp(r'^[a-f0-9]{64}$');

  /// Normalized ABI key: `'universal'`, `'arm64-v8a'`, `'armeabi-v7a'`, or `'x86_64'`.
  final String abiKey;

  /// Original asset filename reported by GitHub Releases.
  final String name;

  /// Direct browser download URL for this APK binary.
  final String downloadUrl;

  /// Size of the APK binary in bytes, if reported.
  final int? sizeBytes;

  /// Optional lowercase 64-character SHA-256 hex digest.
  final String? sha256;

  const ApkAsset({
    required this.abiKey,
    required this.name,
    required this.downloadUrl,
    this.sizeBytes,
    this.sha256,
  });

  bool get isUniversal => abiKey == 'universal';

  /// Human-readable ABI label for UI badges.
  String get displayAbi => isUniversal ? 'Universal' : abiKey;

  /// Normalizes a raw digest string (e.g. `sha256:abc...`) into lowercase 64-char hex.
  static String? parseDigest(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    if (s.isEmpty) return null;
    final clean = s.startsWith('sha256:') ? s.substring(7).trim() : s;
    return sha256HexPattern.hasMatch(clean) ? clean : null;
  }

  factory ApkAsset.fromJson(Map<String, dynamic> json, {String? fallbackAbiKey}) {
    final rawSize = json['size_bytes'] ?? json['size'];
    final size = rawSize is int ? rawSize : (rawSize is num ? rawSize.toInt() : null);
    return ApkAsset(
      abiKey: ((json['abi_key'] as String?) ?? fallbackAbiKey ?? 'universal').trim().toLowerCase(),
      name: (json['name'] as String?)?.trim() ?? '',
      downloadUrl: ((json['download_url'] ?? json['browser_download_url']) as String?)?.trim() ?? '',
      sizeBytes: size,
      sha256: parseDigest(json['sha256'] ?? json['digest']),
    );
  }

  Map<String, dynamic> toJson() => {
        'abi_key': abiKey,
        'name': name,
        'download_url': downloadUrl,
        'size_bytes': sizeBytes,
        if (sha256 != null) 'sha256': sha256,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ApkAsset &&
          runtimeType == other.runtimeType &&
          abiKey == other.abiKey &&
          name == other.name &&
          downloadUrl == other.downloadUrl &&
          sizeBytes == other.sizeBytes &&
          sha256 == other.sha256;

  @override
  int get hashCode => Object.hash(abiKey, name, downloadUrl, sizeBytes, sha256);

  @override
  String toString() => 'ApkAsset(abiKey: $abiKey, name: $name)';
}
