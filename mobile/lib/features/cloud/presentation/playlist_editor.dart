import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/cloud/presentation/action_page.dart';

/// 歌单编辑对话框。playlist 为空表示新建歌单，否则以传入歌单为草稿编辑。
class PlaylistEditor extends StatefulWidget {
  /// playlist 是本地或云端歌单的 Map 快照；不传则进入新建模式。
  const PlaylistEditor({super.key, this.playlist});
  final Map<String, dynamic>? playlist;
  @override
  State<PlaylistEditor> createState() => _PlaylistEditorState();
}

/// 歌单编辑的脏状态载体：标题、描述与曲目列表只在内存中修改，
/// 保存校验通过后通过 Navigator.pop 交给调用方，编辑器本身不写仓库。
class _PlaylistEditorState extends State<PlaylistEditor> {
  late final title = TextEditingController(
    text: widget.playlist?['title'] as String?,
  );
  late final description = TextEditingController(
    text: widget.playlist?['description'] as String?,
  );
  late final entries = (widget.playlist?['entries'] as List? ?? [])
      .map((entry) => Map<String, dynamic>.from(entry as Map))
      .toList();
  String? error;

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    super.dispose();
  }

  /// 弹出单曲录入对话框；按 trackKey 去重，重复时保留草稿并提示错误。
  Future<void> addTrack() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _TrackEditor(),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (entries.any((e) => e['trackKey'] == result['trackKey'])) {
        error = '此歌曲已在歌单中';
      } else {
        entries.add(result);
        error = null;
      }
    });
  }

  /// 保存前按当前顺序重算 position，并复用 CloudRepository 的校验规则；
  /// 校验失败留在草稿中行内报错，成功才把结果 pop 给调用方。
  void save() {
    final result = {
      'id': widget.playlist?['id'] ?? const Uuid().v4(),
      'title': title.text.trim(),
      'description': description.text,
      'version': widget.playlist?['version'] ?? 0,
      'entries': [
        for (var i = 0; i < entries.length; i++) {...entries[i], 'position': i},
      ],
    };
    try {
      CloudRepository.validatePlaylist(result);
      Navigator.pop(context, result);
    } catch (e) {
      setState(() => error = failureText(e));
    }
  }

  @override
  Widget build(BuildContext context) => NoraGlassDialog(
    maxWidth: 480,
    title: Text(widget.playlist == null ? '新建歌单' : '编辑歌单'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            serviceField(title, '歌单名称'),
            serviceField(description, '描述', lines: 2),
            if (error != null) Text(error!),
            for (var i = 0; i < entries.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entries[i]['snapshot']['title'] as String),
                subtitle: Text(
                  (entries[i]['snapshot']['artistNames'] as List).join(' / '),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '上移',
                      onPressed: i == 0
                          ? null
                          : () => setState(() {
                              final entry = entries.removeAt(i);
                              entries.insert(i - 1, entry);
                            }),
                      icon: const Icon(Icons.arrow_upward),
                    ),
                    IconButton(
                      tooltip: '移除歌曲',
                      onPressed: () => setState(() => entries.removeAt(i)),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                  ],
                ),
              ),
            TextButton.icon(
              onPressed: entries.length >= 500 ? null : addTrack,
              icon: const Icon(Icons.add),
              label: const Text('添加歌曲'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(onPressed: save, child: const Text('保存')),
    ],
  );
}

/// 手动录入单曲信息的对话框，产出与歌单 entry 兼容的 Map 结构。
class _TrackEditor extends StatefulWidget {
  const _TrackEditor();
  @override
  State<_TrackEditor> createState() => _TrackEditorState();
}

/// 单曲录入表单状态；构造 SharedTrackSnapshot 失败（平台码或歌曲 ID 非法）时行内报错。
class _TrackEditorState extends State<_TrackEditor> {
  final source = TextEditingController();
  final id = TextEditingController();
  final title = TextEditingController();
  final artist = TextEditingController();
  String? error;
  @override
  void dispose() {
    for (final controller in [source, id, title, artist]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NoraGlassDialog(
    title: const Text('歌曲信息'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          serviceField(source, '平台代码'),
          serviceField(id, '歌曲 ID'),
          serviceField(title, '歌名'),
          serviceField(artist, '歌手'),
          if (error != null) Text(error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () {
          try {
            final snapshot = SharedTrackSnapshot(
              key: SongKey(
                sourceCode: SourceCode(source.text.trim()),
                remoteSongId: id.text.trim(),
              ),
              title: title.text.trim(),
              artistNames: [artist.text.trim()],
            );
            Navigator.pop(context, {
              'id': const Uuid().v4(),
              'trackKey': snapshot.key.toString(),
              'snapshot': snapshot.toJson(),
            });
          } catch (_) {
            setState(() => error = '请填写有效的平台、歌曲 ID、歌名与歌手');
          }
        },
        child: const Text('添加'),
      ),
    ],
  );
}
