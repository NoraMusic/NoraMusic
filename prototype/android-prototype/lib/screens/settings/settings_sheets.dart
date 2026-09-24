import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';

void sheetSrcImport(BuildContext context) {
  showAppSheet(
    context,
    title: '导入自定义源',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetItem(
          icon: AppSvg(
            '<path d="M14 3H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V9l-6-6z"/><path d="M14 3v6h6"/>',
            size: 18,
            color: C.text,
          ),
          label: '本地文件(.js)',
          onTap: () {
            Navigator.of(context).pop();
            toast('选择本地源文件(演示)');
          },
        ),
        SheetItem(
          icon: AppSvg(
            '<path d="M10 13a5 5 0 0 0 7.5.5l3-3a5 5 0 0 0-7-7l-1.7 1.7"/><path d="M14 11a5 5 0 0 0-7.5-.5l-3 3a5 5 0 0 0 7 7l1.7-1.7"/>',
            size: 18,
            color: C.text,
          ),
          label: '在线 URL',
          onTap: () {
            Navigator.of(context).pop();
            toast('输入在线 URL(演示)');
          },
        ),
      ],
    ),
  );
}

void sheetSrcLog(BuildContext context) {
  const logs = [
    '[09:12:04] init: 源脚本加载成功,协议版本校验通过',
    '[09:12:04] init: 声明能力 搜索/歌单/排行/无损',
    '[09:31:47] request: musicSearch「晴天」· 200 · 342ms',
    '[09:33:02] request: getPlayUrl · 302 重定向已跟随 · host 已脱敏',
    '[10:05:19] warn: 排行榜接口偶发超时 · 已自动重试 1 次成功',
  ];
  showAppSheet(
    context,
    title: '运行日志(已脱敏)',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < logs.length; i++)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            decoration: i == logs.length - 1
                ? null
                : BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: C.surfaceBorder,
                        style: BorderStyle.solid,
                      ),
                    ),
                  ),
            child: Text(
              logs[i],
              style: monoTs(11.5, color: C.text2).copyWith(height: 1.55),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            '日志已脱敏:URL 查询参数、令牌与请求头不记录。',
            style: ts(11, color: C.text2),
          ),
        ),
      ],
    ),
  );
}
