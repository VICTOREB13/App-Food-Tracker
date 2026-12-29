import 'dart:io';
import 'dart:isolate';
import 'package:path/path.dart' as path;
import 'package:food_tracker/core/services/ai/sha256_util.dart';

/// Integrity verification and cache hygiene utilities for downloaded APK updates.
class AppUpdateSecurityHelper {
  const AppUpdateSecurityHelper._();

  static final RegExp _sha256HexPattern = RegExp(r'^[a-fA-F0-9]{64}$');
  static final RegExp _leadingV = RegExp(r'^[vV]');
  static final RegExp _leadingDigits = RegExp(r'^\d+');
  static final RegExp _unsafeSlugChars = RegExp(r'[^a-zA-Z0-9._-]+');
  static final RegExp _edgeUnderscores = RegExp(r'^_+|_+$');

  /// Compares SemVer tags including prerelease identifiers (stable > prerelease).
  static bool isVersionNewer(String currentVersion, String latestTag) {
    final cur = _splitSemVer(currentVersion);
    final lat = _splitSemVer(latestTag);
    final len = cur.$1.length > lat.$1.length ? cur.$1.length : lat.$1.length;
    for (int i = 0; i < len; i++) {
      final c = i < cur.$1.length ? cur.$1[i] : 0;
      final l = i < lat.$1.length ? lat.$1[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    if (cur.$2.isEmpty && lat.$2.isEmpty) return false;
    if (cur.$2.isNotEmpty && lat.$2.isEmpty) return true;
    if (cur.$2.isEmpty && lat.$2.isNotEmpty) return false;
    final pLen = cur.$2.length > lat.$2.length ? cur.$2.length : lat.$2.length;
    for (int i = 0; i < pLen; i++) {
      if (i >= cur.$2.length) return true;
      if (i >= lat.$2.length) return false;
      final c = cur.$2[i];
      final l = lat.$2[i];
      final cNum = int.tryParse(c);
      final lNum = int.tryParse(l);
      if (cNum != null && lNum != null) {
        if (lNum != cNum) return lNum > cNum;
      } else if (cNum != null || lNum != null) {
        return cNum != null;
      } else {
        final cmp = l.compareTo(c);
        if (cmp != 0) return cmp > 0;
      }
    }
    return false;
  }

  static (List<int>, List<String>) _splitSemVer(String raw) {
    var text = raw.trim();
    if (text.startsWith('v') || text.startsWith('V')) text = text.substring(1).trim();
    final plusIndex = text.indexOf('+');
    if (plusIndex != -1) text = text.substring(0, plusIndex).trim();
    final dashIndex = text.indexOf('-');
    final pre = dashIndex == -1
        ? const <String>[]
        : text.substring(dashIndex + 1).trim().split('.').where((p) => p.isNotEmpty).toList();
    final coreText = dashIndex == -1 ? text : text.substring(0, dashIndex).trim();
    if (coreText.isEmpty) return ([0, 0, 0], pre);
    final nums = coreText
        .split('.')
        .map((part) => int.tryParse(part) ?? int.parse(_leadingDigits.firstMatch(part)?.group(0) ?? '0'))
        .toList();
    while (nums.length < 3) {
      nums.add(0);
    }
    return (nums, pre);
  }

  /// Builds a deterministic per-ABI APK filename inside the updates cache directory.
  /// Uses `update_v<sanitizedTag>_<sanitizedAbi>.apk` when [assetKey] is non-empty.
  static String buildApkFileName(String versionTag, {String? assetKey}) {
    final sanitizedTag = versionTag
        .trim()
        .replaceFirst(_leadingV, '')
        .replaceAll(_unsafeSlugChars, '_')
        .replaceAll(_edgeUnderscores, '');
    final sanitizedAbi = (assetKey ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(_unsafeSlugChars, '_')
        .replaceAll(_edgeUnderscores, '');
    final tagSlug = sanitizedTag.isEmpty ? 'unknown' : sanitizedTag;
    return sanitizedAbi.isEmpty ? 'update_v$tagSlug.apk' : 'update_v${tagSlug}_$sanitizedAbi.apk';
  }

  /// Normalizes a GitHub asset digest (e.g. `sha256:abc...`) into lowercase 64-char hex.
  static String? normalizeSha256(String? raw) {
    if (raw == null) return null;
    var value = raw.trim().toLowerCase();
    if (value.startsWith('sha256:')) value = value.substring(7).trim();
    return _sha256HexPattern.hasMatch(value) ? value : null;
  }

  /// Computes a file's SHA-256 hex digest inside a background isolate.
  static Future<String> computeFileSha256(File file) {
    final filePath = file.path;
    return Isolate.run(() => sha256FileSync(filePath));
  }

  /// Strictly verifies [apkFile] against [expectedSha256] when non-empty.
  /// Deletes the file and throws [FileSystemException] on invalid digest or mismatch.
  static Future<void> verifyApkIntegrity(File apkFile, String? expectedSha256) async {
    if (expectedSha256 == null || expectedSha256.trim().isEmpty) return;
    final normalized = normalizeSha256(expectedSha256);
    if (normalized == null) {
      if (await apkFile.exists()) await apkFile.delete();
      throw FileSystemException('Invalid expected APK SHA-256 digest format', apkFile.path);
    }
    final actual = await computeFileSha256(apkFile);
    if (actual != normalized) {
      if (await apkFile.exists()) {
        await apkFile.delete();
      }
      throw FileSystemException(
        'APK checksum mismatch (expected $normalized, got $actual)',
        apkFile.path,
      );
    }
  }

  /// Removes stale `.apk` and `.part` files inside [updatesDir], keeping [keepFileName].
  static Future<void> pruneOldApks(Directory updatesDir, {String? keepFileName}) async {
    try {
      if (!await updatesDir.exists()) return;
      await for (final entity in updatesDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = path.basename(entity.path);
        if (keepFileName != null && name == keepFileName) continue;
        if (name.endsWith('.apk') || name.endsWith('.apk.part')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
