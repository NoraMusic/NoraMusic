String audioExtension(List<int> bytes) {
  bool starts(String value, [int offset = 0]) =>
      bytes.length >= offset + value.length &&
      value.codeUnits.indexed.every(
        (entry) => bytes[offset + entry.$1] == entry.$2,
      );
  if (starts('fLaC')) return 'flac';
  if (starts('OggS')) return 'ogg';
  if (starts('RIFF') && starts('WAVE', 8)) return 'wav';
  if (starts('ftyp', 4)) return 'm4a';
  if (starts('ID3')) return 'mp3';
  if (bytes.length >= 4 && bytes[0] == 0xff && bytes[1] & 0xe0 == 0xe0) {
    return bytes[1] & 0x16 == 0x10 ? 'aac' : 'mp3';
  }
  throw const FormatException('Unsupported audio container');
}
