import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/together/presentation/chat_components.dart';

/// 聊天消息状态管理（简化版，不使用 Family）
/// 每个房间的消息存储在独立的 Map 中
class ChatMessagesNotifier extends Notifier<Map<String, List<ChatMessage>>> {
  @override
  Map<String, List<ChatMessage>> build() => {};

  List<ChatMessage> getMessages(String roomId) {
    return state[roomId] ?? [];
  }

  /// 添加文字消息
  void addTextMessage(String roomId, String senderName, String content) {
    final messages = getMessages(roomId);
    state = {
      ...state,
      roomId: [
        ...messages,
        ChatMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          senderName: senderName,
          type: ChatMessageType.text,
          content: content,
          timestamp: DateTime.now(),
        ),
      ],
    };
  }

  /// 添加语音消息
  void addVoiceMessage(
      String roomId, String senderName, String voiceUrl, int durationSeconds) {
    final messages = getMessages(roomId);
    state = {
      ...state,
      roomId: [
        ...messages,
        ChatMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          senderName: senderName,
          type: ChatMessageType.voice,
          content: voiceUrl,
          timestamp: DateTime.now(),
          durationSeconds: durationSeconds,
        ),
      ],
    };
  }

  /// 添加表情包消息
  void addStickerMessage(String roomId, String senderName, String stickerUrl) {
    final messages = getMessages(roomId);
    state = {
      ...state,
      roomId: [
        ...messages,
        ChatMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          senderName: senderName,
          type: ChatMessageType.sticker,
          content: stickerUrl,
          timestamp: DateTime.now(),
        ),
      ],
    };
  }

  /// 清空某个房间的消息
  void clear(String roomId) {
    state = {...state, roomId: []};
  }

  /// 从现有消息加载（用于从服务器同步）
  void loadMessages(String roomId, List<ChatMessage> messages) {
    state = {...state, roomId: messages};
  }
}

/// 聊天消息提供者
final chatMessagesProvider =
    NotifierProvider<ChatMessagesNotifier, Map<String, List<ChatMessage>>>(
  ChatMessagesNotifier.new,
);

/// 语音播放状态
class VoicePlaybackState {
  final String? playingMessageId;
  final bool isPlaying;

  const VoicePlaybackState({
    this.playingMessageId,
    this.isPlaying = false,
  });

  VoicePlaybackState copyWith({
    String? playingMessageId,
    bool? isPlaying,
  }) {
    return VoicePlaybackState(
      playingMessageId: playingMessageId ?? this.playingMessageId,
      isPlaying: isPlaying ?? this.isPlaying,
    );
  }
}

/// 语音播放状态管理
class VoicePlaybackNotifier extends Notifier<VoicePlaybackState> {
  @override
  VoicePlaybackState build() => const VoicePlaybackState();

  /// 开始播放
  void play(String messageId) {
    state = VoicePlaybackState(
      playingMessageId: messageId,
      isPlaying: true,
    );
  }

  /// 暂停播放
  void pause() {
    state = state.copyWith(isPlaying: false);
  }

  /// 停止播放
  void stop() {
    state = const VoicePlaybackState();
  }

  /// 切换播放状态
  void toggle(String messageId) {
    if (state.playingMessageId == messageId && state.isPlaying) {
      pause();
    } else {
      play(messageId);
    }
  }
}

/// 语音播放状态提供者
final voicePlaybackProvider =
    NotifierProvider<VoicePlaybackNotifier, VoicePlaybackState>(
  VoicePlaybackNotifier.new,
);

/// 表情包收藏状态
class FavoriteStickersNotifier extends Notifier<List<String>> {
  @override
  List<String> build() => [];

  /// 添加收藏
  void add(String stickerUrl) {
    if (!state.contains(stickerUrl)) {
      state = [...state, stickerUrl];
    }
  }

  /// 移除收藏
  void remove(String stickerUrl) {
    state = state.where((url) => url != stickerUrl).toList();
  }

  /// 检查是否已收藏
  bool isFavorite(String stickerUrl) {
    return state.contains(stickerUrl);
  }
}

/// 表情包收藏提供者
final favoriteStickersProvider =
    NotifierProvider<FavoriteStickersNotifier, List<String>>(
  FavoriteStickersNotifier.new,
);
