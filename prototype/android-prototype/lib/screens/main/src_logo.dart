import 'package:flutter/material.dart';

import '../../widgets/app_svg.dart';

// 音源圆形 logo(原型 PLI_SOURCES / srcLogo,viewBox 0 0 30 30,品牌色与主题无关)
class SrcLogo extends StatelessWidget {
  final String code; // all/kw/kg/tx/wy/mg
  final double size;
  const SrcLogo(this.code, {super.key, this.size = 26});

  @override
  Widget build(BuildContext context) {
    switch (code) {
      case 'kw':
        return _letter(const Color(0xFFFFD100), const Color(0xFFE62117));
      case 'kg':
        return _letter(const Color(0xFF2E6BE6), Colors.white);
      case 'tx':
        return AppSvg(
          '<circle cx="15" cy="15" r="13.5" fill="#31C27C"/>'
          '<path d="M12.5 7.5v9a3.4 3.4 0 1 0 2 3.1V12h3.5v-2.7h-3.5V8z" fill="#FFEB3B"/>',
          size: size,
          viewBox: '0 0 30 30',
        );
      case 'wy':
        return AppSvg(
          '<circle cx="15" cy="15" r="13.5" fill="#EC4141"/>'
          '<path d="M8.5 17.5a6.5 6.5 0 0 1 13 0" fill="none" stroke="#FFFFFF" stroke-width="1.7"/>'
          '<path d="M11.5 17.5a3.5 3.5 0 0 1 7 0" fill="none" stroke="#FFFFFF" stroke-width="1.7"/>'
          '<circle cx="15" cy="18.4" r="1.4" fill="#FFFFFF"/>',
          size: size,
          viewBox: '0 0 30 30',
        );
      case 'mg':
        return AppSvg(
          '<circle cx="15" cy="15" r="13.5" fill="#E60026"/>'
          '<path d="M12.6 8.5v8.2a3.1 3.1 0 1 0 2 2.8V13h3.4v-2.3h-3.4V8.6z" fill="#FFFFFF"/>',
          size: size,
          viewBox: '0 0 30 30',
        );
      default: // all:蓝色网格
        return AppSvg(
          '<circle cx="15" cy="15" r="13.5" fill="#3B82F6"/>'
          '<rect x="9.2" y="9.2" width="4.6" height="4.6" rx="1.2" fill="none" stroke="#FFFFFF" stroke-width="2.2"/>'
          '<rect x="16.2" y="9.2" width="4.6" height="4.6" rx="1.2" fill="none" stroke="#FFFFFF" stroke-width="2.2"/>'
          '<rect x="9.2" y="16.2" width="4.6" height="4.6" rx="1.2" fill="none" stroke="#FFFFFF" stroke-width="2.2"/>'
          '<rect x="16.2" y="16.2" width="4.6" height="4.6" rx="1.2" fill="none" stroke="#FFFFFF" stroke-width="2.2"/>',
          size: size,
          viewBox: '0 0 30 30',
        );
    }
  }

  Widget _letter(Color bg, Color fg) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AppSvg(
            '<circle cx="15" cy="15" r="13.5" fill="#${_hex(bg)}"/>',
            size: size,
            viewBox: '0 0 30 30',
          ),
          Text(
            'K',
            style: TextStyle(
              fontSize: size * 14 / 30,
              fontWeight: FontWeight.w800,
              color: fg,
              height: 1,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }

  static String _hex(Color c) =>
      c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase();
}
