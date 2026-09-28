import 'dart:convert';

/// Kuwo search uses JSON with single-quoted strings. Normalize only string
/// delimiters, then let the standard JSON parser validate the entire document.
/// Never evaluate a provider response as JavaScript.
Map<String, dynamic> decodeKwObject(String body) {
  try {
    return _object(jsonDecode(body));
  } on FormatException {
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

Map<String, dynamic> _object(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Expected catalog object');
  }
  return value;
}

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
