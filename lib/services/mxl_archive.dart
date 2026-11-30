import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../app/l10n.dart';

class MxlZipEntry {
  final String filename;
  final int compressionMethod;
  final Uint8List _compressed;

  MxlZipEntry._(this.filename, this.compressionMethod, this._compressed);

  Uint8List readBytes() {
    return switch (compressionMethod) {
      ZipFile.zipCompressionStore => _compressed,
      ZipFile.zipCompressionDeflate => ZLibDecoder().decodeBytes(
        _compressed,
        raw: true,
      ),
      ZipFile.zipCompressionBZip2 => BZip2Decoder().decodeBytes(_compressed),
      _ => throw FormatException(L10n.noMusicXmlInMxl()),
    };
  }
}

/// Read the central directory without opening entries through the ZIP
/// library's password-capable decoder. Inflate only the XML the caller selects.
Map<String, MxlZipEntry> readMxlArchive(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final stream = _centralDirectory(bytes, data);
  final entries = <String, MxlZipEntry>{};
  try {
    while (!stream.isEOS) {
      final signature = stream.readUint32();
      if (signature == 0x05054b50) {
        // An optional digital signature is the final central-directory record.
        final length = stream.readUint16();
        if (length == stream.length) break;
      }
      if (signature != ZipFileHeader.signature) {
        throw FormatException(L10n.noMusicXmlInMxl());
      }
      // Omit fileBytes so the library parses only the central header and its
      // ZIP64 fields. Local payloads stay untouched until after validation.
      final header = ZipFileHeader()..read(stream);
      final offset = header.localHeaderOffset;
      if (offset < 0 ||
          offset > bytes.length - 30 ||
          data.getUint32(offset, Endian.little) != ZipFile.zipSignature) {
        throw FormatException(L10n.noMusicXmlInMxl());
      }
      final localFlags = data.getUint16(offset + 6, Endian.little);
      final localMethod = data.getUint16(offset + 8, Endian.little);
      // ZIP encryption flags are bits 0, 6 and 13. WinZip AES uses method 99.
      const encryptionFlags = 0x0001 | 0x0040 | 0x2000;
      if (((header.generalPurposeBitFlag | localFlags) & encryptionFlags) !=
              0 ||
          header.compressionMethod == 99 ||
          localMethod == 99) {
        throw FormatException(L10n.encryptedMxl);
      }
      final nameLength = data.getUint16(offset + 26, Endian.little);
      final extraLength = data.getUint16(offset + 28, Endian.little);
      final start = offset + 30 + nameLength + extraLength;
      if (header.compressionMethod != localMethod ||
          header.compressedSize < 0 ||
          start > bytes.length - header.compressedSize) {
        throw FormatException(L10n.noMusicXmlInMxl());
      }
      final name = header.filename;
      if (!name.endsWith('/') && !name.endsWith(r'\')) {
        entries.putIfAbsent(
          name,
          () => MxlZipEntry._(
            name,
            localMethod,
            Uint8List.sublistView(bytes, start, start + header.compressedSize),
          ),
        );
      }
    }
  } on RangeError {
    throw FormatException(L10n.noMusicXmlInMxl());
  }
  return entries;
}

InputMemoryStream _centralDirectory(Uint8List bytes, ByteData data) {
  // The end record is 22 bytes followed by up to 65,535 comment bytes.
  final last = bytes.length - 22;
  final first = math.max(0, last - 0xffff);
  for (var end = last; end >= first; end--) {
    if (data.getUint32(end, Endian.little) != ZipDirectory.eocdSignature ||
        end + 22 + data.getUint16(end + 20, Endian.little) != bytes.length) {
      continue;
    }
    var size = data.getUint32(end + 12, Endian.little);
    var offset = data.getUint32(end + 16, Endian.little);
    final locator = end - ZipDirectory.zip64EocdLocatorSize;
    if (locator >= 0 &&
        data.getUint32(locator, Endian.little) ==
            ZipDirectory.zip64EocdLocatorSignature) {
      final record = data.getUint64(locator + 8, Endian.little);
      if (record < 0 ||
          record > locator - ZipDirectory.zip64EocdSize ||
          data.getUint32(record, Endian.little) !=
              ZipDirectory.zip64EocdSignature) {
        throw FormatException(L10n.noMusicXmlInMxl());
      }
      size = data.getUint64(record + 40, Endian.little);
      offset = data.getUint64(record + 48, Endian.little);
    }
    if (offset < 0 || size < 0 || offset > end - size) break;
    return InputMemoryStream(bytes, offset: offset, length: size);
  }
  throw FormatException(L10n.noMusicXmlInMxl());
}
