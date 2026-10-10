import 'dart:convert';

/// 酷我搜索接口返回使用单引号字符串的非标准 JSON。这里只归一化字符串定界符，
/// 再交给标准 JSON 解析器校验整个文档；绝不把平台响应当作 JavaScript 执行。
Map<String, dynamic> decodeKwObject(String body) {
  try {
    return _object(jsonDecode(body));
  } on FormatException {
    // 降级路径：手写词法扫描，把单引号字符串改写为合法双引号 JSON，
    // 并转义串内的双引号；其余部分原样保留，最终仍由 jsonDecode 校验。
    final output = StringBuffer();
    var i = 0;
    while (i < body.length) {
      final quote = body[i];
      if (quote != "'" && quote != '"') {
        output.write(body[i++]);
        continue;
      }
      i++;
      final value = StringBuffer();
      var closed = false;
      while (i < body.length) {
        final char = body[i++];
        if (char == quote) {
          closed = true;
          break;
        }
        if (char == r'\') {
          if (i == body.length) throw const FormatException('Invalid escape');
          final escape = body[i++];
          if (escape == "'") {
            value.write("'");
          } else if (escape == '"') {
            value.write(r'\"');
          } else {
            value.write(r'\');
            value.write(escape);
          }
        } else {
          value.write(char == '"' ? r'\"' : char);
        }
      }
      if (!closed) throw const FormatException('Unterminated string');
      output.write('"$value"');
    }
    return _object(jsonDecode(output.toString()));
  }
}

/// 断言解码结果是 JSON 对象，否则抛格式错误。
Map<String, dynamic> _object(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Expected catalog object');
  }
  return value;
}

/// 宽松取文本：仅字符串/数字有效，其余返回空串；统一还原 HTML 实体
/// （含数字/十六进制码点，非法码点替换为 U+FFFD）并去首尾空白。
String kwText(Object? value) {
  if (value is! String && value is! num) return '';
  return value.toString().replaceAllMapped(
    RegExp(r'&(#x[0-9a-fA-F]+|#\d+|amp|quot|apos|nbsp|lt|gt);'),
    (match) {
      final entity = match[1]!;
      if (entity.startsWith('#')) {
        final number = entity.startsWith('#x')
            ? int.tryParse(entity.substring(2), radix: 16)
            : int.tryParse(entity.substring(1));
        if (number == null ||
            number < 0 ||
            number > 0x10ffff ||
            (number >= 0xd800 && number <= 0xdfff)) {
          return '\uFFFD';
        }
        return String.fromCharCode(number);
      }
      return const {
        'amp': '&',
        'quot': '"',
        'apos': "'",
        'nbsp': ' ',
        'lt': '<',
        'gt': '>',
      }[entity]!;
    },
  ).trim();
}
