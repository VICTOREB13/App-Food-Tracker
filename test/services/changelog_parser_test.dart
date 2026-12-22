import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/platform/changelog_parser.dart';

void main() {
  group('ChangelogParser.parse', () {
    const sampleSha =
        'a1b2c3d4e5f60718293a4b5c6d7e8f90123456789abcdef0123456789abcdef0';

    test('returns empty ParsedChangelog for blank input', () {
      final parsed = ChangelogParser.parse('   \r\n\t  ');
      expect(parsed.hasContent, isFalse);
      expect(parsed.sections, isEmpty);
      expect(parsed.introLines, isEmpty);
      expect(parsed.binaryMeta, isNull);
    });

    test('classifies EN and ES Keep-a-Changelog headings with emojis', () {
      const markdown = '''
# v1.6.0

Introducción breve.

## 🚀 Novedades
- Soporte multiidioma

### Changed
- Mejora de contraste

### Corregido
- Error de cálculo

### Removed
- Dependencia antigua

### Seguridad
- Validación de hash

### Notas internas
- Detalle adicional
''';
      final parsed = ChangelogParser.parse(markdown);

      expect(parsed.introLines, equals(['Introducción breve.']));
      expect(parsed.sections.length, equals(6));
      expect(parsed.sections[0].kind, equals(ChangelogSectionKind.added));
      expect(parsed.sections[0].title, equals('🚀 Novedades'));
      expect(parsed.sections[1].kind, equals(ChangelogSectionKind.changed));
      expect(parsed.sections[2].kind, equals(ChangelogSectionKind.fixed));
      expect(parsed.sections[3].kind, equals(ChangelogSectionKind.removed));
      expect(parsed.sections[4].kind, equals(ChangelogSectionKind.security));
      expect(parsed.sections[5].kind, equals(ChangelogSectionKind.other));
      expect(parsed.sections[5].title, equals('Notas internas'));
    });

    test('parses nested bullets up to level 2 and merges continuation lines', () {
      const markdown = '''
### Added
- Primer elemento
  segunda línea continua
  - Nivel uno
    - Nivel dos
      - Nivel tres limitado
* Asterisco válido
''';
      final parsed = ChangelogParser.parse(markdown);
      final items = parsed.sections.single.items;

      expect(items.length, equals(5));
      expect(items[0].text, equals('Primer elemento segunda línea continua'));
      expect(items[0].indentLevel, equals(0));
      expect(items[1].indentLevel, equals(1));
      expect(items[2].indentLevel, equals(2));
      expect(items[3].indentLevel, equals(2));
      expect(items[4].text, equals('Asterisco válido'));
      expect(items[4].indentLevel, equals(0));
    });

    test('extracts details technical block and strips it from user body', () {
      const markdown = '''
# v1.7.0

### Added
- Timeline de novedades

<details>
<summary>Detalles técnicos y verificación SHA-256</summary>

| Archivo | Tamaño | SHA-256 Checksum |
|---|---|---|
| `Food-Tracker.apk` | 42.3 MB | `$sampleSha` |

</details>
''';
      final parsed = ChangelogParser.parse(markdown);

      expect(parsed.sections.length, equals(1));
      expect(parsed.sections.single.items.single.text, equals('Timeline de novedades'));
      expect(parsed.binaryMeta, isNotNull);
      expect(parsed.binaryMeta!.sha256, equals(sampleSha));
      expect(parsed.binaryMeta!.fileName, equals('Food-Tracker.apk'));
      expect(parsed.binaryMeta!.apkSizeLabel, equals('42.3 MB'));
    });

    test('strips legacy unwrapped release footer into binaryMeta', () {
      const markdown = '''
# v1.5.4

### Fixed
- Corrección de red

---

### 🛡️ Quality Gate & Verificación de Binarios

| Métrica | Estado |
|---|---|
| Quality Gate | PASS |

### 📦 Integridad del Paquete de Instalación

| Archivo | Tamaño | SHA-256 Checksum |
|---|---|---|
| `Victor-Engineer-Food-Tracker-Android.apk` | 38.7 MB | `$sampleSha` |

> *Para verificar la autenticidad del binario:*
> `sha256sum Victor-Engineer-Food-Tracker-Android.apk`
''';
      final parsed = ChangelogParser.parse(markdown);

      expect(parsed.sections.length, equals(1));
      expect(parsed.sections.single.kind, equals(ChangelogSectionKind.fixed));
      expect(parsed.binaryMeta, isNotNull);
      expect(parsed.binaryMeta!.sha256, equals(sampleSha));
      expect(
        parsed.binaryMeta!.fileName,
        equals('Victor-Engineer-Food-Tracker-Android.apk'),
      );
      expect(parsed.binaryMeta!.apkSizeLabel, equals('38.7 MB'));
    });

    test('groups bare bullets without heading under other section', () {
      final parsed = ChangelogParser.parse('- Cambio suelto\n- Otro cambio');
      expect(parsed.sections.length, equals(1));
      expect(parsed.sections.single.kind, equals(ChangelogSectionKind.other));
      expect(parsed.sections.single.title, isEmpty);
      expect(parsed.sections.single.items.length, equals(2));
    });
  });

  group('ChangelogParser.parseInlineTokens', () {
    test('detects inline markup presence accurately', () {
      expect(ChangelogParser.hasInlineMarkup('Texto plano'), isFalse);
      expect(ChangelogParser.hasInlineMarkup('Texto **negrita**'), isTrue);
      expect(ChangelogParser.hasInlineMarkup('Archivo `app.apk`'), isTrue);
    });

    test('tokenizes bold, code, and code nested inside bold', () {
      final tokens = ChangelogParser.parseInlineTokens(
        'Nuevo **motor `Allo` rápido** con `SQLite`',
      );
      expect(tokens.length, equals(6));
      expect(tokens[0].text, equals('Nuevo '));
      expect(tokens[0].bold, isFalse);
      expect(tokens[1].text, equals('motor '));
      expect(tokens[1].bold, isTrue);
      expect(tokens[2].text, equals('Allo'));
      expect(tokens[2].bold, isTrue);
      expect(tokens[2].code, isTrue);
      expect(tokens[3].text, equals(' rápido'));
      expect(tokens[3].bold, isTrue);
      expect(tokens[4].text, equals(' con '));
      expect(tokens[5].text, equals('SQLite'));
      expect(tokens[5].code, isTrue);
    });

    test('leaves unclosed markers as plain text and handles empty input', () {
      expect(ChangelogParser.parseInlineTokens(''), isEmpty);
      final tokens = ChangelogParser.parseInlineTokens('Sin cierre **texto');
      expect(tokens.length, equals(1));
      expect(tokens.single.text, equals('Sin cierre **texto'));
      expect(tokens.single.bold, isFalse);
    });
  });
}
