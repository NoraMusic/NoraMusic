import 'package:flutter/material.dart';

Color hexColor(String hex) {
  var h = hex.replaceAll('#', '');
  if (h.length == 6) h = 'FF$h';
  return Color(int.parse(h, radix: 16));
}

class Song {
  final String remoteId;
  final String title;
  final String artist;
  final String album;
  final int duration; // 秒
  final String source; // kw/kg/tx/wy/mg/local
  final List<Color> cover; // 双色渐变
  final String? coverAsset; // assets 下的真实封面

  const Song({
    required String id,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.source,
    required this.cover,
    this.coverAsset,
  }) : remoteId = id;

  String get id => '$source:$remoteId';

  String get durationText {
    final m = duration ~/ 60, s = duration % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

enum PlaybackMode { sequential, shuffle, repeatOne, repeatAll }

class PlaybackContext {
  final String id;
  final String title;
  final List<String> songIds;
  final int currentIndex;
  final PlaybackMode mode;

  PlaybackContext({
    required this.id,
    required this.title,
    required Iterable<String> songIds,
    this.currentIndex = -1,
    this.mode = PlaybackMode.sequential,
  }) : songIds = List.unmodifiable(songIds);

  PlaybackContext copyWith({
    Iterable<String>? songIds,
    int? currentIndex,
    PlaybackMode? mode,
  }) => PlaybackContext(
    id: id,
    title: title,
    songIds: songIds ?? this.songIds,
    currentIndex: currentIndex ?? this.currentIndex,
    mode: mode ?? this.mode,
  );
}

class Playlist {
  final String id;
  final String name;
  final String plays;
  final int count;
  final String creator;
  final String desc;
  final String src;
  final List<Color> cover;
  final String? coverAsset;
  final List<String> songIds;

  const Playlist({
    required this.id,
    required this.name,
    this.plays = '',
    this.count = 0,
    this.creator = '',
    this.desc = '',
    this.src = '',
    required this.cover,
    this.coverAsset,
    this.songIds = const [],
  });

  Playlist copyWith({String? name, String? desc, List<String>? songIds}) =>
      Playlist(
        id: id,
        name: name ?? this.name,
        desc: desc ?? this.desc,
        count: songIds?.length ?? count,
        plays: plays,
        creator: creator,
        src: src,
        cover: cover,
        coverAsset: coverAsset,
        songIds: songIds == null ? this.songIds : List.unmodifiable(songIds),
      );
}

class PlaylistTarget {
  final String id;
  final bool isChart;
  final Playlist? snapshot;
  const PlaylistTarget(this.id, {this.isChart = false, this.snapshot});
}

class Chart {
  final String id;
  final String name;
  final String update;
  final String plays;
  final int count;
  final String creator;
  final String desc;
  final String src;
  final List<Color> grad;
  final String? coverAsset;
  final List<String> topIds;
  final List<String> songIds;

  const Chart({
    required this.id,
    required this.name,
    this.update = '',
    this.plays = '',
    this.count = 0,
    this.creator = '',
    this.desc = '',
    this.src = '',
    required this.grad,
    this.coverAsset,
    this.topIds = const [],
    this.songIds = const [],
  });
}

class CommentReply {
  final String user;
  final String text;
  final String time;
  const CommentReply(this.user, this.text, this.time);
}

class Comment {
  final String user;
  final String time;
  final int likes;
  final String text;
  final List<CommentReply> replies;
  const Comment({
    required this.user,
    required this.time,
    required this.likes,
    required this.text,
    this.replies = const [],
  });
}

class Member {
  final String name;
  final Color color;
  final String role; // 房主/管理员/成员
  final bool online;
  const Member(this.name, this.color, this.role, {this.online = true});
}

class ChatMsg {
  final String user;
  final String text;
  final String time;
  final bool self;
  const ChatMsg(this.user, this.text, this.time, {this.self = false});
}

enum DlStatus { downloading, paused, failed, done }

class DownloadTask {
  final String songId;
  final String quality;
  final String size;
  double progress;
  DlStatus status;
  DownloadTask(
    this.songId,
    this.quality,
    this.size,
    this.progress,
    this.status,
  );
}

class LyricLine {
  final int seconds;
  final String text;
  const LyricLine(this.seconds, this.text);
}

class AlbumInfo {
  final String name;
  final int year;
  final List<Color> cover;
  final String artist;
  final String source;

  const AlbumInfo(
    this.name,
    this.year,
    this.cover, {
    this.artist = '',
    this.source = '',
  });

  String get id => '$source:$artist:$name';
}

class Room {
  final String name;
  final String code;
  final int members;
  const Room(this.name, this.code, this.members);
}

class RoomSession {
  final String name;
  final String code;
  final String type;
  final bool needApproval;
  final bool allowInvite;
  final int members;
  final String owner;
  final bool isOwner;

  const RoomSession({
    required this.name,
    required this.code,
    required this.type,
    required this.needApproval,
    required this.allowInvite,
    this.members = 1,
    this.owner = '我',
    this.isOwner = true,
  });

  RoomSession copyWith({String? name, bool? needApproval, bool? allowInvite}) =>
      RoomSession(
        name: name ?? this.name,
        code: code,
        type: type,
        needApproval: type == 'duo'
            ? false
            : (needApproval ?? this.needApproval),
        allowInvite: allowInvite ?? this.allowInvite,
        members: members,
        owner: owner,
        isOwner: isOwner,
      );
}
