import 'dart:isolate';
import 'package:flutter/foundation.dart' show immutable;

/// Semantic section classification for Keep-a-Changelog headings (EN/ES).
enum ChangelogSectionKind { added, changed, fixed, removed, security, other }

/// Inline formatting token extracted from `**bold**` and `` `code` `` spans.
@immutable
class ChangelogTextToken {
  final String text;
  final bool bold;
  final bool code;
  const ChangelogTextToken({required this.text, this.bold = false, this.code = false});
}

/// Bullet entry within a changelog section, supporting up to 2 indent levels.
@immutable
class ChangelogItem {
  final String text;
  final int indentLevel;
  const ChangelogItem({required this.text, this.indentLevel = 0});
}

/// Parsed markdown section grouping related release items.
@immutable
class ChangelogSection {
  final ChangelogSectionKind kind;
  final String title;
  final List<ChangelogItem> items;
  const ChangelogSection({required this.kind, required this.title, required this.items});
}

/// Technical binary verification metadata extracted from release notes.
@immutable
class ReleaseBinaryMeta {
  final String? sha256;
  final String? apkSizeLabel;
  final String? fileName;
  final String? rawTechnicalMarkdown;

  const ReleaseBinaryMeta({this.sha256, this.apkSizeLabel, this.fileName, this.rawTechnicalMarkdown});

  bool get hasAny =>
      (sha256 != null && sha256!.isNotEmpty) ||
      (apkSizeLabel != null && apkSizeLabel!.isNotEmpty) ||
      (fileName != null && fileName!.isNotEmpty) ||
      (rawTechnicalMarkdown != null && rawTechnicalMarkdown!.isNotEmpty);
}

/// Structured representation of a GitHub Release markdown body.
@immutable
class ParsedChangelog {
  final List<ChangelogSection> sections;
  final List<String> introLines;
  final ReleaseBinaryMeta? binaryMeta;

  const ParsedChangelog({required this.sections, this.introLines = const [], this.binaryMeta});

  bool get hasContent => sections.isNotEmpty || introLines.isNotEmpty;
}

/// Deterministic parser for Keep-a-Changelog markdown and release checksums.
class ChangelogParser {
  ChangelogParser._();

  static final RegExp _summaryTag = RegExp(r'<summary\b[^>]*>[\s\S]*?</summary>', caseSensitive: false);
  static final RegExp _sha256 = RegExp(r'\b([a-fA-F0-9]{64})\b');
  static final RegExp _apkFile = RegExp(r'`([^`\r\n]+\.apk)`', caseSensitive: false);
  static final RegExp _apkSize = RegExp(r'\b(\d+(?:\.\d+)?\s*(?:MB|KB|GB))\b', caseSensitive: false);
  static final RegExp _sectionHeading = RegExp(r'^#{2,3}\s+(.+)$');
  static final RegExp _bulletLine = RegExp(r'^([ \t]*)[-*]\s+(.+)$');
  static final RegExp _leadingNoise = RegExp(r'^[^a-zA-Z0-9áéíóúüñÁÉÍÓÚÜÑ]+');
  static final RegExp _legacyFooter = RegExp(
    r'^[>\s*#]*[^a-zA-Z0-9áéíóúüñÁÉÍÓÚÜÑ]*(?:Quality Gate\s*&\s*Verificación de Binarios|'
    r'Integridad del Paquete de Instalación|Para verificar la autenticidad del binario)',
    caseSensitive: false,
  );
  static final RegExp _inlineToken = RegExp(r'\*\*([^*\n]+)\*\*|`([^`\n]+)`');
  static final RegExp _inlineCode = RegExp(r'`([^`\n]+)`');

  /// Parses raw GitHub release markdown inside a background isolate to avoid UI jank.
  static Future<ParsedChangelog> parseAsync(String rawMarkdown) {
    if (rawMarkdown.length < 512) {
      return Future.value(parse(rawMarkdown));
    }
    return Isolate.run(() => parse(rawMarkdown));
  }

  /// Parses raw GitHub release markdown into structured sections and metadata.
  static ParsedChangelog parse(String rawMarkdown) {
    final normalized = rawMarkdown.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (normalized.isEmpty) return const ParsedChangelog(sections: []);

    final technicalParts = <String>[];
    final withoutDetails = _extractDetailsBlocks(normalized, technicalParts);
    final bodyLines = _stripLegacyFooter(withoutDetails.split('\n'), technicalParts);
    final tableRows = bodyLines.where((line) {
      final lower = line.toLowerCase();
      return line.contains('|') && (lower.contains('sha-256') || lower.contains('.apk'));
    }).join('\n');

    final technicalText = technicalParts.join('\n\n').trim();
    final meta = _extractBinaryMeta(technicalText, tableRows);

    final introLines = <String>[];
    final sections = <ChangelogSection>[];
    ChangelogSectionKind? currentKind;
    String currentTitle = '';
    var currentItems = <ChangelogItem>[];

    void flushSection() {
      final kind = currentKind;
      if (kind != null && currentItems.isNotEmpty) {
        sections.add(ChangelogSection(kind: kind, title: currentTitle, items: List.unmodifiable(currentItems)));
      }
      currentItems = <ChangelogItem>[];
    }

    for (final rawLine in bodyLines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty || trimmed == '---' || trimmed == '#' || trimmed.startsWith('# ')) continue;

      final headingMatch = _sectionHeading.firstMatch(trimmed);
      if (headingMatch != null) {
        flushSection();
        currentTitle = headingMatch.group(1)!.trim();
        currentKind = _classifySection(currentTitle);
        continue;
      }

      final bulletMatch = _bulletLine.firstMatch(rawLine);
      if (bulletMatch != null) {
        if (currentKind == null) {
          currentKind = ChangelogSectionKind.other;
          currentTitle = '';
        }
        final spaces = bulletMatch.group(1)!.replaceAll('\t', '  ').length;
        currentItems.add(ChangelogItem(text: bulletMatch.group(2)!.trim(), indentLevel: (spaces ~/ 2).clamp(0, 2)));
        continue;
      }

      if (currentKind != null && currentItems.isNotEmpty) {
        final last = currentItems.removeLast();
        currentItems.add(ChangelogItem(text: '${last.text} $trimmed', indentLevel: last.indentLevel));
      } else if (currentKind == null) {
        introLines.add(trimmed);
      } else {
        currentItems.add(ChangelogItem(text: trimmed));
      }
    }

    flushSection();
    return ParsedChangelog(
      sections: List.unmodifiable(sections),
      introLines: List.unmodifiable(introLines),
      binaryMeta: meta.hasAny ? meta : null,
    );
  }

  /// Returns `true` when [text] contains inline bold or code markdown markers.
  static bool hasInlineMarkup(String text) => text.contains('**') || text.contains('`');

  /// Tokenizes inline `**bold**` and `` `code` `` spans (including code in bold).
  static List<ChangelogTextToken> parseInlineTokens(String text) {
    if (text.isEmpty) return const [];
    if (!hasInlineMarkup(text)) return [ChangelogTextToken(text: text)];

    final tokens = <ChangelogTextToken>[];
    var lastEnd = 0;
    for (final match in _inlineToken.allMatches(text)) {
      if (match.start > lastEnd) tokens.add(ChangelogTextToken(text: text.substring(lastEnd, match.start)));
      final boldText = match.group(1);
      final codeText = match.group(2);
      if (boldText != null) {
        _appendCodeTokens(tokens, boldText, bold: true);
      } else if (codeText != null) {
        tokens.add(ChangelogTextToken(text: codeText, code: true));
      }
      lastEnd = match.end;
    }
    if (lastEnd < text.length) tokens.add(ChangelogTextToken(text: text.substring(lastEnd)));
    return tokens;
  }

  static void _appendCodeTokens(List<ChangelogTextToken> out, String text, {required bool bold}) {
    var lastEnd = 0;
    for (final match in _inlineCode.allMatches(text)) {
      if (match.start > lastEnd) {
        out.add(ChangelogTextToken(text: text.substring(lastEnd, match.start), bold: bold));
      }
      out.add(ChangelogTextToken(text: match.group(1)!, bold: bold, code: true));
      lastEnd = match.end;
    }
    if (lastEnd < text.length) out.add(ChangelogTextToken(text: text.substring(lastEnd), bold: bold));
  }

  static String _extractDetailsBlocks(String input, List<String> technical) {
    final lower = input.toLowerCase();
    final buffer = StringBuffer();
    var cursor = 0;
    while (cursor < input.length) {
      final start = lower.indexOf('<details', cursor);
      if (start == -1) {
        buffer.write(input.substring(cursor));
        break;
      }
      final openEnd = lower.indexOf('>', start);
      final close = lower.indexOf('</details>', start);
      if (openEnd == -1 || close == -1 || close < openEnd) {
        buffer.write(input.substring(cursor));
        break;
      }
      buffer.write(input.substring(cursor, start));
      buffer.write('\n');
      final inner = input.substring(openEnd + 1, close).replaceAll(_summaryTag, '').trim();
      if (inner.isNotEmpty) technical.add(inner);
      cursor = close + '</details>'.length;
    }
    return buffer.toString();
  }

  static List<String> _stripLegacyFooter(List<String> lines, List<String> technical) {
    for (var i = 0; i < lines.length; i++) {
      if (!_legacyFooter.hasMatch(lines[i].trim())) continue;
      var cutIndex = i;
      while (cutIndex > 0 && lines[cutIndex - 1].trim().isEmpty) {
        cutIndex--;
      }
      if (cutIndex > 0 && lines[cutIndex - 1].trim() == '---') cutIndex--;
      final footerText = lines.sublist(i).join('\n').trim();
      if (footerText.isNotEmpty) technical.add(footerText);
      return lines.sublist(0, cutIndex);
    }
    return lines;
  }

  static ReleaseBinaryMeta _extractBinaryMeta(String technicalText, String tableFallback) {
    final source = technicalText.isNotEmpty ? technicalText : tableFallback;
    return ReleaseBinaryMeta(
      sha256: _sha256.firstMatch(source)?.group(1) ?? _sha256.firstMatch(tableFallback)?.group(1),
      fileName: _apkFile.firstMatch(source)?.group(1) ?? _apkFile.firstMatch(tableFallback)?.group(1),
      apkSizeLabel: _apkSize.firstMatch(source)?.group(1) ?? _apkSize.firstMatch(tableFallback)?.group(1),
      rawTechnicalMarkdown: technicalText.isNotEmpty ? technicalText : null,
    );
  }

  static ChangelogSectionKind _classifySection(String heading) {
    final cleaned = heading.replaceFirst(_leadingNoise, '').trim().toLowerCase();
    bool hits(List<String> kws) => kws.any((kw) =>
        cleaned == kw || cleaned.startsWith('$kw ') || cleaned.startsWith('$kw:') ||
        cleaned.startsWith('$kw(') || cleaned.startsWith('$kw-'));
    if (hits(const ['added', 'añadido', 'anadido', 'agregado', 'novedades', 'new'])) return ChangelogSectionKind.added;
    if (hits(const ['changed', 'cambiado', 'mejoras', 'modificado', 'updated', 'improved'])) return ChangelogSectionKind.changed;
    if (hits(const ['fixed', 'corregido', 'correcciones', 'bugfix', 'bug fixes'])) return ChangelogSectionKind.fixed;
    if (hits(const ['removed', 'eliminado', 'deprecated', 'obsoleto'])) return ChangelogSectionKind.removed;
    if (hits(const ['security', 'seguridad'])) return ChangelogSectionKind.security;
    return ChangelogSectionKind.other;
  }
}
