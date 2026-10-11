/// 根据文件头部字节（魔数）识别音频容器格式，返回小写扩展名。
///
/// 不信任文件后缀：下载或标签写入后仅读取前 16 字节即可确认真实格式，
/// 无法识别时抛出 [FormatException]，防止损坏或伪装文件入库。
String audioExtension(List<int> bytes) {
  // 判断 bytes 从 offset 起是否以指定 ASCII 前缀开头。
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
  // 无 ID3 头时按裸帧同步字区分：MPEG-4 AAC 帧的 profile 位与 MP3 不同。
  if (bytes.length >= 4 && bytes[0] == 0xff && bytes[1] & 0xe0 == 0xe0) {
    return bytes[1] & 0x16 == 0x10 ? 'aac' : 'mp3';
  }
  throw const FormatException('Unsupported audio container');
}
