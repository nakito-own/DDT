import 'dart:convert';
import 'dart:typed_data';

/// Builds a single-sheet `.xlsx` workbook. Values are text cells.
Uint8List buildXlsxWorkbook({
  required String sheetName,
  required List<String> headers,
  required List<List<String>> rows,
}) {
  final safeName = _sheetName(sheetName);
  final lastColumn = headers.isEmpty ? 'A' : _columnLetter(headers.length - 1);
  final lastRow = rows.length + 1;
  final sheet = StringBuffer()
    ..write(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<dimension ref="A1:$lastColumn$lastRow"/>'
      '<sheetViews><sheetView workbookViewId="0"/></sheetViews>',
    );
  if (headers.isNotEmpty) {
    sheet.write('<cols>');
    for (var index = 0; index < headers.length; index++) {
      final width = (headers[index].length + 6).clamp(14, 42);
      final column = index + 1;
      sheet.write(
        '<col min="$column" max="$column" width="$width" customWidth="1"/>',
      );
    }
    sheet.write('</cols>');
  }
  sheet.write('<sheetData>');
  sheet.write(_rowXml(1, headers, header: true));
  for (var index = 0; index < rows.length; index++) {
    sheet.write(_rowXml(index + 2, rows[index], header: false));
  }
  sheet.write('</sheetData></worksheet>');

  return _zipStored({
    '[Content_Types].xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>',
    '_rels/.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
    'xl/workbook.xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="${_xmlAttr(safeName)}" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>',
    'xl/_rels/workbook.xml.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
    'xl/styles.xml': _stylesXml,
    'xl/worksheets/sheet1.xml': sheet.toString(),
  });
}

const _stylesXml =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<fonts count="2">'
    '<font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><name val="Calibri"/></font>'
    '</fonts>'
    '<fills count="2">'
    '<fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '</fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="2">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
    '</cellXfs>'
    '</styleSheet>';

String _rowXml(int rowNumber, List<String> values, {required bool header}) {
  final buffer = StringBuffer('<row r="$rowNumber">');
  for (var index = 0; index < values.length; index++) {
    final ref = '${_columnLetter(index)}$rowNumber';
    final style = header ? ' s="1"' : '';
    buffer.write(
      '<c r="$ref" t="inlineStr"$style><is><t xml:space="preserve">${_xmlText(values[index])}</t></is></c>',
    );
  }
  buffer.write('</row>');
  return buffer.toString();
}

String _columnLetter(int index) {
  var n = index + 1;
  final chars = <int>[];
  while (n > 0) {
    final rem = (n - 1) % 26;
    chars.add(65 + rem);
    n = (n - 1) ~/ 26;
  }
  return String.fromCharCodes(chars.reversed);
}

String _sheetName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim();
  if (cleaned.isEmpty) return 'Задачи';
  return cleaned.length <= 31 ? cleaned : cleaned.substring(0, 31);
}

String _xmlText(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    final allowed =
        rune == 0x9 ||
        rune == 0xA ||
        rune == 0xD ||
        (rune >= 0x20 && rune != 0xFFFE && rune != 0xFFFF);
    if (!allowed) continue;
    switch (rune) {
      case 0x26:
        buffer.write('&amp;');
      case 0x3C:
        buffer.write('&lt;');
      case 0x3E:
        buffer.write('&gt;');
      default:
        buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

String _xmlAttr(String value) => _xmlText(value).replaceAll('"', '&quot;');

Uint8List _zipStored(Map<String, String> files) {
  final locals = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  var offset = 0;
  for (final entry in files.entries) {
    final name = utf8.encode(entry.key);
    final data = utf8.encode(entry.value);
    final crc = _crc32(data);
    final local = BytesBuilder(copy: false);
    _writeLocalHeader(local, name: name, data: data, crc: crc);
    final localBytes = local.toBytes();
    locals.add(localBytes);
    _writeCentralHeader(
      central,
      name: name,
      dataLength: data.length,
      crc: crc,
      offset: offset,
    );
    offset += localBytes.length;
  }
  final centralBytes = central.toBytes();
  final output = BytesBuilder(copy: false)
    ..add(locals.toBytes())
    ..add(centralBytes);
  _writeEnd(
    output,
    count: files.length,
    centralSize: centralBytes.length,
    centralOffset: offset,
  );
  return output.toBytes();
}

void _writeLocalHeader(
  BytesBuilder out, {
  required List<int> name,
  required List<int> data,
  required int crc,
}) {
  final header = ByteData(30);
  header.setUint32(0, 0x04034b50, Endian.little);
  header.setUint16(4, 20, Endian.little);
  header.setUint16(6, 0, Endian.little);
  header.setUint16(8, 0, Endian.little);
  header.setUint16(10, _dosTime, Endian.little);
  header.setUint16(12, _dosDate, Endian.little);
  header.setUint32(14, crc, Endian.little);
  header.setUint32(18, data.length, Endian.little);
  header.setUint32(22, data.length, Endian.little);
  header.setUint16(26, name.length, Endian.little);
  header.setUint16(28, 0, Endian.little);
  out
    ..add(header.buffer.asUint8List())
    ..add(name)
    ..add(data);
}

void _writeCentralHeader(
  BytesBuilder out, {
  required List<int> name,
  required int dataLength,
  required int crc,
  required int offset,
}) {
  final header = ByteData(46);
  header.setUint32(0, 0x02014b50, Endian.little);
  header.setUint16(4, 20, Endian.little);
  header.setUint16(6, 20, Endian.little);
  header.setUint16(8, 0, Endian.little);
  header.setUint16(10, 0, Endian.little);
  header.setUint16(12, _dosTime, Endian.little);
  header.setUint16(14, _dosDate, Endian.little);
  header.setUint32(16, crc, Endian.little);
  header.setUint32(20, dataLength, Endian.little);
  header.setUint32(24, dataLength, Endian.little);
  header.setUint16(28, name.length, Endian.little);
  header.setUint16(30, 0, Endian.little);
  header.setUint16(32, 0, Endian.little);
  header.setUint16(34, 0, Endian.little);
  header.setUint16(36, 0, Endian.little);
  header.setUint32(38, 0, Endian.little);
  header.setUint32(42, offset, Endian.little);
  out
    ..add(header.buffer.asUint8List())
    ..add(name);
}

void _writeEnd(
  BytesBuilder out, {
  required int count,
  required int centralSize,
  required int centralOffset,
}) {
  final header = ByteData(22);
  header.setUint32(0, 0x06054b50, Endian.little);
  header.setUint16(4, 0, Endian.little);
  header.setUint16(6, 0, Endian.little);
  header.setUint16(8, count, Endian.little);
  header.setUint16(10, count, Endian.little);
  header.setUint32(12, centralSize, Endian.little);
  header.setUint32(16, centralOffset, Endian.little);
  header.setUint16(20, 0, Endian.little);
  out.add(header.buffer.asUint8List());
}

const int _dosTime = 12 << 11;
const int _dosDate = (46 << 9) | (12 << 5) | 11;

int _crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final byte in data) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      final mask = -(crc & 1);
      crc = ((crc >> 1) ^ (0xEDB88320 & mask)) & 0xFFFFFFFF;
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
