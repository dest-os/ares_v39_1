import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import 'office_service.dart';

/// Bir dosyayı okumanın sonucu: ya ek, ya da kullanıcıya gösterilecek uyarı (ya da ikisi).
class AttachmentReadResult {
  const AttachmentReadResult({this.attachment, this.warning});

  final OfficeAttachment? attachment;
  final String? warning;
}

/// Seçilen dosyalardan yapay zekâya verilecek METİN çıkarır.
///
/// Desteklenenler: düz metin ve kod dosyaları, CSV/JSON/XML/HTML/Markdown,
/// Word (.docx), Excel (.xlsx), PowerPoint (.pptx).
/// Desteklenmeyenler: PDF, görsel, ses/video (içerikleri modele gönderilemez);
/// bunlar için açık uyarı verilir, sessizce boş ek eklenmez.
class AttachmentReader {
  const AttachmentReader();

  /// Bir dosyanın okunacağı en büyük boyut.
  static const int maxBytes = 5 * 1024 * 1024;

  /// Bir ekten saklanacak en çok karakter.
  static const int maxChars = 120000;

  static const Set<String> textExtensions = <String>{
    'txt', 'md', 'markdown', 'csv', 'tsv', 'json', 'jsonl', 'xml', 'html', 'htm', 'css',
    'yaml', 'yml', 'toml', 'ini', 'cfg', 'conf', 'properties', 'env', 'log', 'sql', 'sh',
    'bat', 'ps1', 'dart', 'py', 'js', 'mjs', 'ts', 'tsx', 'jsx', 'java', 'kt', 'kts',
    'swift', 'c', 'h', 'cpp', 'hpp', 'cs', 'go', 'rs', 'rb', 'php', 'lua', 'r', 'gradle',
    'vue', 'svelte', 'tex', 'srt', 'vtt', 'gitignore',
  };

  static const Set<String> imageExtensions = <String>{
    'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'heic', 'heif', 'svg',
  };

  static const Set<String> mediaExtensions = <String>{
    'mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac', 'mp4', 'mkv', 'avi', 'mov', 'webm', '3gp',
  };

  static String extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  Future<AttachmentReadResult> read({required String name, required String path}) async {
    final ext = extensionOf(name);

    if (ext == 'pdf') {
      return AttachmentReadResult(
        warning: '$name: PDF içeriği bu sürümde okunamıyor. PDF\'i Word/metin olarak dışa aktarıp ekleyin ya da metni yapıştırın.',
      );
    }
    if (mediaExtensions.contains(ext)) {
      return AttachmentReadResult(warning: '$name: ses/video dosyalarının içeriği yapay zekâya gönderilemez.');
    }
    if (imageExtensions.contains(ext)) {
      return AttachmentReadResult(
        attachment: OfficeAttachment(name: name, path: path, isImage: true),
        warning: '$name eklendi ama yapay zekâ görseli göremez (görsel çözümleme bu sürümde yok). Görseldeki yazıyı metin olarak eklerseniz kullanılır.',
      );
    }

    try {
      final file = File(path);
      final size = await file.length();
      if (size > maxBytes) {
        return AttachmentReadResult(
          warning: '$name: dosya çok büyük (${(size / 1048576).toStringAsFixed(1)} MB). En çok ${maxBytes ~/ 1048576} MB okunur.',
        );
      }
      final bytes = await file.readAsBytes();

      String text;
      if (ext == 'docx' || ext == 'xlsx' || ext == 'pptx') {
        text = extractOoxml(ext, bytes);
        if (text.trim().isEmpty) {
          return AttachmentReadResult(warning: '$name: dosyadan metin çıkarılamadı (boş ya da bozuk olabilir).');
        }
      } else if (textExtensions.contains(ext) || ext.isEmpty || _looksLikeText(bytes)) {
        if (!_looksLikeText(bytes)) {
          return AttachmentReadResult(warning: '$name: ikili (binary) dosya; metin olarak okunamıyor.');
        }
        text = utf8.decode(bytes, allowMalformed: true);
        if (text.startsWith('\uFEFF')) text = text.substring(1);
      } else {
        return AttachmentReadResult(warning: '$name: bu dosya türü ("$ext") desteklenmiyor.');
      }

      var truncatedNote = '';
      if (text.length > maxChars) {
        truncatedNote = ' (uzun dosya: ilk $maxChars karakter alındı)';
        text = text.substring(0, maxChars);
      }
      return AttachmentReadResult(
        attachment: OfficeAttachment(name: name, path: path, text: text),
        warning: truncatedNote.isEmpty ? null : '$name$truncatedNote',
      );
    } catch (error) {
      return AttachmentReadResult(warning: '$name: dosya okunamadı ($error).');
    }
  }

  /// İlk 4 KB'ta NUL baytı yoksa ve çoğu bayt yazdırılabilirse metin sayılır.
  static bool _looksLikeText(List<int> bytes) {
    final n = bytes.length < 4096 ? bytes.length : 4096;
    if (n == 0) return true;
    var odd = 0;
    for (var i = 0; i < n; i++) {
      final b = bytes[i];
      if (b == 0) return false;
      if (b < 9 || (b > 13 && b < 32)) odd++;
    }
    return odd * 20 < n;
  }

  /// Word/Excel/PowerPoint dosyasındaki metni çıkarır (biçim korunmaz).
  static String extractOoxml(String ext, List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);

    String? readEntry(String entry) {
      final f = archive.findFile(entry);
      if (f == null) return null;
      return utf8.decode(f.content as List<int>, allowMalformed: true);
    }

    if (ext == 'docx') {
      final xml = readEntry('word/document.xml');
      if (xml == null) return '';
      final prepared = xml
          .replaceAll('</w:p>', '\n')
          .replaceAll('</w:tc>', '\t')
          .replaceAll('</w:tr>', '\n')
          .replaceAll(RegExp(r'<w:tab\s*/>'), '\t')
          .replaceAll(RegExp(r'<w:br\s*/?>'), '\n');
      return _tidy(_stripTags(prepared));
    }

    if (ext == 'pptx') {
      final slides = archive.files
          .where((f) => f.isFile && RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(f.name))
          .toList()
        ..sort((a, b) => _num(a.name).compareTo(_num(b.name)));
      final out = StringBuffer();
      var i = 1;
      for (final f in slides) {
        final xml = utf8.decode(f.content as List<int>, allowMalformed: true);
        out.writeln('--- Slayt $i ---');
        out.writeln(_stripTags(xml.replaceAll('</a:p>', '\n')));
        i++;
      }
      return _tidy(out.toString());
    }

    // xlsx
    final shared = <String>[];
    final sharedXml = readEntry('xl/sharedStrings.xml');
    if (sharedXml != null) {
      for (final m in RegExp(r'<si>(.*?)</si>', dotAll: true).allMatches(sharedXml)) {
        final parts = RegExp(r'<t[^>]*>(.*?)</t>', dotAll: true)
            .allMatches(m.group(1) ?? '')
            .map((t) => _decodeEntities(t.group(1) ?? ''))
            .join();
        shared.add(parts);
      }
    }
    final sheets = archive.files
        .where((f) => f.isFile && RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(f.name))
        .toList()
      ..sort((a, b) => _num(a.name).compareTo(_num(b.name)));
    final out = StringBuffer();
    var sheetNo = 1;
    for (final sheet in sheets) {
      final xml = utf8.decode(sheet.content as List<int>, allowMalformed: true);
      out.writeln('--- Sayfa $sheetNo ---');
      var rows = 0;
      for (final row in RegExp(r'<row[^>]*>(.*?)</row>', dotAll: true).allMatches(xml)) {
        if (rows++ >= 5000) {
          out.writeln('… (satırlar kısaltıldı)');
          break;
        }
        final cells = <String>[];
        for (final c in RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(row.group(1) ?? '')) {
          final attrs = c.group(1) ?? '';
          final inner = c.group(2) ?? '';
          final type = RegExp(r't="(\w+)"').firstMatch(attrs)?.group(1) ?? '';
          String value;
          if (type == 'inlineStr') {
            value = _decodeEntities(RegExp(r'<t[^>]*>(.*?)</t>', dotAll: true).firstMatch(inner)?.group(1) ?? '');
          } else {
            final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(inner)?.group(1) ?? '';
            if (type == 's') {
              final index = int.tryParse(v) ?? -1;
              value = index >= 0 && index < shared.length ? shared[index] : '';
            } else {
              value = _decodeEntities(v);
            }
          }
          cells.add(value);
        }
        if (cells.any((c) => c.isNotEmpty)) out.writeln(cells.join('\t'));
      }
      sheetNo++;
    }
    return _tidy(out.toString());
  }

  static int _num(String name) => int.tryParse(RegExp(r'(\d+)\.xml$').firstMatch(name)?.group(1) ?? '') ?? 0;

  static String _stripTags(String xml) => _decodeEntities(xml.replaceAll(RegExp(r'<[^>]+>'), ''));

  static String _decodeEntities(String s) {
    return s
        .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
        .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)))
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');
  }

  static String _tidy(String s) => s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}
