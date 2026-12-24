import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/application/office/attachment_reader.dart';

List<int> _zip(Map<String, String> files) {
  final archive = Archive();
  files.forEach((name, content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return ZipEncoder().encode(archive)!;
}

void main() {
  test('docx: paragraflar ve varlık kodları doğru çıkarılır', () {
    final bytes = _zip(<String, String>{
      'word/document.xml':
          '<w:document><w:body><w:p><w:r><w:t>Merhaba &amp; dünya</w:t></w:r></w:p>'
              '<w:p><w:r><w:t>İkinci satır</w:t></w:r></w:p></w:body></w:document>',
    });
    final text = AttachmentReader.extractOoxml('docx', bytes);
    expect(text, contains('Merhaba & dünya'));
    expect(text, contains('İkinci satır'));
    expect(text.split('\n').length, greaterThanOrEqualTo(2));
  });

  test('xlsx: ortak metinler ve sayılar satır satır birleşir', () {
    final bytes = _zip(<String, String>{
      'xl/sharedStrings.xml': '<sst><si><t>Ad</t></si><si><t>Tutar</t></si><si><t>Ali</t></si></sst>',
      'xl/worksheets/sheet1.xml': '<worksheet><sheetData>'
          '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row>'
          '<row r="2"><c r="A2" t="s"><v>2</v></c><c r="B2"><v>150</v></c></row>'
          '</sheetData></worksheet>',
    });
    final text = AttachmentReader.extractOoxml('xlsx', bytes);
    expect(text, contains('Ad\tTutar'));
    expect(text, contains('Ali\t150'));
  });

  test('pptx: slayt metinleri sırayla gelir', () {
    final bytes = _zip(<String, String>{
      'ppt/slides/slide2.xml': '<p><a:p><a:t>İkinci</a:t></a:p></p>',
      'ppt/slides/slide1.xml': '<p><a:p><a:t>Birinci</a:t></a:p></p>',
    });
    final text = AttachmentReader.extractOoxml('pptx', bytes);
    expect(text.indexOf('Birinci'), lessThan(text.indexOf('İkinci')));
  });

  test('düz metin okunur, PDF ve görsel için açık uyarı verilir', () async {
    final dir = await Directory.systemTemp.createTemp('ares_attach');
    final txt = File('${dir.path}/not.txt')..writeAsStringSync('selam dünya');
    final reader = const AttachmentReader();

    final ok = await reader.read(name: 'not.txt', path: txt.path);
    expect(ok.attachment?.text, 'selam dünya');

    final pdf = await reader.read(name: 'a.pdf', path: txt.path);
    expect(pdf.attachment, isNull);
    expect(pdf.warning, contains('PDF'));

    final img = await reader.read(name: 'a.png', path: txt.path);
    expect(img.attachment?.isImage, isTrue);
    expect(img.warning, isNotNull);

    await dir.delete(recursive: true);
  });
}
