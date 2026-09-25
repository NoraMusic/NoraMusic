import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/cloud/presentation/action_page.dart';

class PlaylistEditor extends StatefulWidget {
  const PlaylistEditor({super.key, this.playlist});
  final Map<String, dynamic>? playlist;
  @override
  State<PlaylistEditor> createState() => _PlaylistEditorState();
}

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
  Widget build(BuildContext context) => AlertDialog(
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

class _TrackEditor extends StatefulWidget {
  const _TrackEditor();
  @override
  State<_TrackEditor> createState() => _TrackEditorState();
}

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
  Widget build(BuildContext context) => AlertDialog(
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
