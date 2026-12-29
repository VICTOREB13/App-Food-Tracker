import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// CI architecture guard enforcing hexagonal inward dependencies and VSA slice boundaries.
void main() {
  final directivePattern = RegExp(
    r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );

  String normalizePosix(String path) => p.posix.normalize(path.replaceAll('\\', '/'));

  String? resolveTargetPath(String fromRelPath, String uri) {
    if (uri.startsWith('package:food_tracker/')) {
      return normalizePosix('lib/${uri.substring('package:food_tracker/'.length)}');
    }
    if (uri.startsWith('dart:') || uri.startsWith('package:')) {
      return null;
    }
    return normalizePosix(p.posix.join(p.posix.dirname(fromRelPath), uri));
  }

  List<File> collectLibDartFiles() {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue, reason: 'Expected lib/ directory at repo root');
    return libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }

  test('lib/core/ never imports or exports lib/features/', () {
    final violations = <String>[];

    for (final file in collectLibDartFiles()) {
      final relPath = normalizePosix(p.relative(file.path));
      if (!relPath.startsWith('lib/core/')) continue;

      final content = file.readAsStringSync();
      for (final match in directivePattern.allMatches(content)) {
        final uri = match.group(1)!;
        final target = resolveTargetPath(relPath, uri);
        if (target != null && target.startsWith('lib/features/')) {
          violations.add('$relPath -> $uri');
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason: 'Hexagonal inward rule violated (lib/core/ -> lib/features/):\n${violations.join('\n')}',
    );
  });

  test('cross-slice imports under lib/features/ target only public <slice>.dart barrels', () {
    final violations = <String>[];
    final slicePattern = RegExp(r'^lib/features/([^/]+)/');

    for (final file in collectLibDartFiles()) {
      final relPath = normalizePosix(p.relative(file.path));
      final sourceMatch = slicePattern.firstMatch(relPath);
      if (sourceMatch == null) continue;
      final sourceSlice = sourceMatch.group(1)!;

      final content = file.readAsStringSync();
      for (final match in directivePattern.allMatches(content)) {
        final uri = match.group(1)!;
        final target = resolveTargetPath(relPath, uri);
        if (target == null) continue;

        final targetMatch = slicePattern.firstMatch(target);
        if (targetMatch == null) continue;
        final targetSlice = targetMatch.group(1)!;
        if (targetSlice == sourceSlice) continue;

        final expectedBarrel = 'lib/features/$targetSlice/$targetSlice.dart';
        if (target != expectedBarrel) {
          violations.add('$relPath -> $uri (expected $expectedBarrel or lib/core/...)');
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason: 'VSA slice boundary violated (lateral internal imports):\n${violations.join('\n')}',
    );
  });
}
