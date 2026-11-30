import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/tokens/player_scene_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

// 与原生侧约定的系统 MethodChannel，用于调起原生气泡图片选择器。
const _systemChannel = MethodChannel('noramusic/system');

/// 用户刚选中的背景图片：原始文件名与已读入内存的字节。
/// 立即整体读入是为了在系统临时授权失效前完成校验与落盘。
class _SelectedBackground {
  /// 以文件名和字节内容构造选中结果。
  const _SelectedBackground({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// 字体来源模式：跟随主题或使用用户自定义字体。
enum AppearanceFontMode { theme, custom }

/// 播放页样式模式：跟随主题或强制沉浸式/黑胶/封面聚焦/纯封面。
enum AppearancePlaybackMode { theme, immersive, vinyl, coverFocus, coverOnly }

/// 全屏播放页底部控件的外观。
enum PlaybackControlsStyle { minimal, classic }

/// 背景来源模式：跟随主题或使用用户导入的自定义图片。
enum AppearanceBackgroundMode { theme, custom }

/// 字体来源：云服务器下载或本地导入。
enum AppearanceFontSource { server, local }

/// 一次字体选择的完整描述：来源、展示名、加载族名、文件路径与校验和。
/// 作为持久化单元保存，重启后据此恢复已加载的自定义字体。
@immutable
class AppearanceFontSelection {
  /// 构造字体选择项；[sha256] 可选，用于本地文件完整性校验。
  const AppearanceFontSelection({
    required this.source,
    required this.id,
    required this.name,
    required this.family,
    required this.path,
    this.sha256,
  });

  final AppearanceFontSource source;
  final String id;
  final String name;
  final String family;
  final String path;
  final String? sha256;

  /// 序列化为持久化 JSON；sha256 缺失时不写入字段。
  Map<String, dynamic> toJson() => {
    'source': source.name,
    'id': id,
    'name': name,
    'family': family,
    'path': path,
    if (sha256 != null) 'sha256': sha256,
  };

  /// 从持久化 JSON 容错解析：来源枚举或必填字符串不合法时返回 null，
  /// 让调用方回退到主题字体而不是崩溃。
  static AppearanceFontSelection? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final source = raw['source'];
    if (source is! String ||
        !AppearanceFontSource.values.any((item) => item.name == source)) {
      return null;
    }
    final values = [raw['id'], raw['name'], raw['family'], raw['path']];
    if (values.any((value) => value is! String || value.trim().isEmpty)) {
      return null;
    }
    return AppearanceFontSelection(
      source: AppearanceFontSource.values.byName(source),
      id: raw['id'] as String,
      name: raw['name'] as String,
      family: raw['family'] as String,
      path: raw['path'] as String,
      sha256: raw['sha256'] as String?,
    );
  }
}

/// 外观设置的完整状态：字体、播放页样式、背景图片及加载/错误等瞬态。
@immutable
class AppearanceSettings {
  /// 以主题默认为基线构造外观设置，可覆盖各选项与瞬态字段。
  const AppearanceSettings({
    this.fontMode = AppearanceFontMode.theme,
    this.font,
    this.localFonts = const [],
    this.playbackMode = AppearancePlaybackMode.theme,
    this.playbackControlsStyle = PlaybackControlsStyle.minimal,
    this.backgroundMode = AppearanceBackgroundMode.theme,
    this.backgroundPath,
    this.loading = false,
    this.downloadProgress,
    this.error,
  });

  final AppearanceFontMode fontMode;
  final AppearanceFontSelection? font;

  /// 本地导入的字体保留为一份安装索引：切换字体时不删除之前的文件，
  /// 用户离线时也能重新选择已导入的字体。
  final List<AppearanceFontSelection> localFonts;
  final AppearancePlaybackMode playbackMode;
  final PlaybackControlsStyle playbackControlsStyle;
  final AppearanceBackgroundMode backgroundMode;
  final String? backgroundPath;
  final bool loading;
  final DownloadProgress? downloadProgress;
  final String? error;

  /// 复制并覆盖字段；可空字段（font/backgroundPath/downloadProgress/error）
  /// 用 [_unset] 哨兵区分"不修改"与"显式置空"。
  AppearanceSettings copyWith({
    AppearanceFontMode? fontMode,
    Object? font = _unset,
    List<AppearanceFontSelection>? localFonts,
    AppearancePlaybackMode? playbackMode,
    PlaybackControlsStyle? playbackControlsStyle,
    AppearanceBackgroundMode? backgroundMode,
    Object? backgroundPath = _unset,
    bool? loading,
    Object? downloadProgress = _unset,
    Object? error = _unset,
  }) => AppearanceSettings(
    fontMode: fontMode ?? this.fontMode,
    font: identical(font, _unset)
        ? this.font
        : font as AppearanceFontSelection?,
    localFonts: localFonts ?? this.localFonts,
    playbackMode: playbackMode ?? this.playbackMode,
    playbackControlsStyle: playbackControlsStyle ?? this.playbackControlsStyle,
    backgroundMode: backgroundMode ?? this.backgroundMode,
    backgroundPath: identical(backgroundPath, _unset)
        ? this.backgroundPath
        : backgroundPath as String?,
    loading: loading ?? this.loading,
    downloadProgress: identical(downloadProgress, _unset)
        ? this.downloadProgress
        : downloadProgress as DownloadProgress?,
    error: identical(error, _unset) ? this.error : error as String?,
  );

  /// 序列化为持久化 JSON；仅写入选择本身，加载/进度/错误等瞬态不落盘。
  Map<String, dynamic> toJson() => {
    'fontMode': fontMode.name,
    if (font != null) 'font': font!.toJson(),
    'localFonts': localFonts.map((item) => item.toJson()).toList(),
    'playbackMode': playbackMode.name,
    'playbackControlsStyle': playbackControlsStyle.name,
    'backgroundMode': backgroundMode.name,
    if (backgroundPath != null) 'backgroundPath': backgroundPath,
  };

  /// 从持久化 JSON 恢复设置：枚举字段解析失败一律回退主题默认值，
  /// 保证旧版本或损坏数据不会阻断界面启动。
  static AppearanceSettings fromJson(Map<String, dynamic> json) {
    AppearanceFontMode parseFontMode() => AppearanceFontMode.values.firstWhere(
      (value) => value.name == json['fontMode'],
      orElse: () => AppearanceFontMode.theme,
    );
    AppearancePlaybackMode parsePlaybackMode() =>
        AppearancePlaybackMode.values.firstWhere(
          (value) => value.name == json['playbackMode'],
          orElse: () => AppearancePlaybackMode.theme,
        );
    AppearanceBackgroundMode parseBackgroundMode() =>
        AppearanceBackgroundMode.values.firstWhere(
          (value) => value.name == json['backgroundMode'],
          orElse: () => AppearanceBackgroundMode.theme,
        );
    final background = json['backgroundPath'];
    final selected = AppearanceFontSelection.fromJson(json['font']);
    final localFonts = <AppearanceFontSelection>[
      for (final raw in (json['localFonts'] as List? ?? const []))
        if (AppearanceFontSelection.fromJson(raw) case final item?)
          if (item.source == AppearanceFontSource.local) item,
    ];
    // 把旧版本单选过的本地字体迁移进安装索引，避免升级后丢失。
    if (selected?.source == AppearanceFontSource.local &&
        !localFonts.any((item) => item.id == selected!.id)) {
      localFonts.insert(0, selected!);
    }
    return AppearanceSettings(
      fontMode: parseFontMode(),
      font: selected,
      localFonts: List.unmodifiable(localFonts),
      playbackMode: parsePlaybackMode(),
      playbackControlsStyle: PlaybackControlsStyle.values.firstWhere(
        (value) => value.name == json['playbackControlsStyle'],
        orElse: () => PlaybackControlsStyle.minimal,
      ),
      backgroundMode: parseBackgroundMode(),
      backgroundPath: background is String && background.isNotEmpty
          ? background
          : null,
    );
  }

  /// copyWith 的"未传值"哨兵，与合法的 null 区分。
  static const Object _unset = Object();
}

/// 云服务器字体列表中的一项：含下载校验所需的 id、哈希、体积与可选直链。
/// [downloaded] 仅用于列表展示，标记该字体是否已在本地缓存。
class ServerFontItem {
  /// 构造服务器字体项。
  const ServerFontItem({
    required this.id,
    required this.name,
    required this.family,
    required this.format,
    required this.sha256,
    required this.sizeBytes,
    this.downloadUrl,
    this.downloaded = false,
  });

  final String id;
  final String name;
  final String family;
  final String format;
  final String sha256;
  final int sizeBytes;
  final String? downloadUrl;
  final bool downloaded;

  /// 严格校验并解析服务器返回的字体项：id/哈希格式、字体类型、体积上限
  /// 以及直链必须为无凭据的 HTTPS 地址，任何不合规都按无效响应处理，
  /// 防止恶意或损坏的列表数据进入下载流程。
  factory ServerFontItem.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final family = json['family'];
    final format = json['format'];
    final hash = json['sha256'];
    final size = json['sizeBytes'];
    final rawDownloadUrl = json['downloadUrl'];
    final parsedDownloadUrl = rawDownloadUrl is String
        ? Uri.tryParse(rawDownloadUrl)
        : null;
    if ([id, name, family, format, hash].any((value) => value is! String) ||
        size is! int ||
        !RegExp(r'^font_[a-zA-Z0-9_-]+$').hasMatch(id as String) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash as String) ||
        !{'ttf', 'otf'}.contains((format as String).toLowerCase()) ||
        size < 1 ||
        size > 32 * 1024 * 1024 ||
        (rawDownloadUrl != null &&
            (parsedDownloadUrl == null ||
                parsedDownloadUrl.scheme != 'https' ||
                parsedDownloadUrl.host.isEmpty ||
                parsedDownloadUrl.userInfo.isNotEmpty))) {
      throw const ServiceFailure('INVALID_RESPONSE');
    }
    return ServerFontItem(
      id: id,
      name: name,
      family: family,
      format: format,
      sha256: hash,
      sizeBytes: size,
      downloadUrl: rawDownloadUrl is String ? rawDownloadUrl : null,
    );
  }

  /// 复制并更新 downloaded 展示标记，其余字段保持不变。
  ServerFontItem copyWith({bool? downloaded}) => ServerFontItem(
    id: id,
    name: name,
    family: family,
    format: format,
    sha256: sha256,
    sizeBytes: sizeBytes,
    downloadUrl: downloadUrl,
    downloaded: downloaded ?? this.downloaded,
  );
}

/// 外观设置控制器的全局 provider。
final appearanceControllerProvider =
    NotifierProvider<AppearanceController, AppearanceSettings>(
      AppearanceController.new,
    );

/// 最终生效主题 provider：在当前主题包基础上叠加个性化（字体/播放样式/背景）
/// 覆盖，界面统一消费这份主题而不是各自拼装。
final appearanceEffectiveThemeProvider = Provider<AppTheme>((ref) {
  final theme = ref.watch(activeThemeProvider);
  final settings = ref.watch(appearanceControllerProvider);
  return theme.copyWithTokens(applyAppearanceOverrides(theme.tokens, settings));
});

/// 把外观设置映射为主题 token 覆盖：自定义字体改写 fontFamily 与排版，
/// 播放样式改写播放场景 token，自定义背景写入背景图 token。
/// 仅覆盖已设置的项，其余保持主题包原值。
NoraThemeTokens applyAppearanceOverrides(
  NoraThemeTokens tokens,
  AppearanceSettings settings,
) {
  var next = tokens;
  if (settings.fontMode == AppearanceFontMode.custom && settings.font != null) {
    final family = settings.font!.family;
    next = next.copyWith(
      fontFamily: family,
      typo: next.typo.withFontFamily(family),
    );
  }
  if (settings.playbackMode != AppearancePlaybackMode.theme) {
    final preset = switch (settings.playbackMode) {
      AppearancePlaybackMode.theme => PlayerPreset.standard,
      AppearancePlaybackMode.immersive => PlayerPreset.immersive,
      AppearancePlaybackMode.vinyl => PlayerPreset.vinyl,
      AppearancePlaybackMode.coverFocus => PlayerPreset.coverFocus,
      AppearancePlaybackMode.coverOnly => PlayerPreset.coverOnly,
    };
    next = next.copyWith(
      player: next.player.copyWith(
        scene: NoraPlayerSceneTokens.forPreset(preset),
      ),
    );
  }
  if (settings.backgroundMode == AppearanceBackgroundMode.custom &&
      settings.backgroundPath != null) {
    next = next.copyWith(
      backgroundImage: 'file://${settings.backgroundPath}',
      backgroundImageOpacity: 0.3,
      backgroundImageBlur: 0,
    );
  }
  return next;
}

/// 纯封面模式没有可用歌曲封面时，临时恢复当前主题的播放场景。
///
/// 这是显示层回退，不会修改已保存的外观选择；下一首有封面时会自动恢复纯封面。
NoraPlayerSceneTokens resolveAppearancePlayerScene({
  required NoraPlayerSceneTokens appearanceScene,
  required NoraPlayerSceneTokens themeScene,
  required bool hasArtwork,
}) {
  if (!hasArtwork && appearanceScene.preset == PlayerPreset.coverOnly) {
    return themeScene;
  }
  return appearanceScene;
}

/// 将“个性化 → 背景图片”转换为播放页可复用的清晰背景规格。
PlayerBackgroundSpec? appearancePersonalizedBackground(
  NoraThemeTokens tokens,
) {
  final image = tokens.backgroundImage;
  if (image == null || image.trim().isEmpty) return null;
  return PlayerBackgroundSpec(
    mode: PlayerBackgroundMode.image,
    backgroundImage: image,
    imageBlur: tokens.backgroundImageBlur,
  );
}

/// AppTheme 的 token 覆盖入口：只换 token 集合，其余主题元信息原样透传。
extension on AppTheme {
  /// 基于当前主题生成仅替换 token 集合的包装主题，其余元信息保持不变。
  AppTheme copyWithTokens(NoraThemeTokens tokens) =>
      _TokenOverrideTheme(this, tokens);
}

/// token 覆盖包装主题：保留基础主题的 id/名称/来源等元数据，
/// 只用覆盖后的 token 构建 ThemeData，避免复制整个主题定义。
class _TokenOverrideTheme implements AppTheme {
  /// 以基础主题与覆盖 token 构造包装主题。
  const _TokenOverrideTheme(this.base, this.tokens);

  final AppTheme base;
  @override
  final NoraThemeTokens tokens;
  @override
  String get id => base.id;
  @override
  String get name => base.name;
  @override
  String get description => base.description;
  @override
  AppThemeSource get source => base.source;

  /// 用覆盖后的 token 直接构建 ThemeData，不再委托基础主题。
  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

/// 外观控制器：负责自定义字体（服务器下载/本地导入）、播放页样式与
/// 背景图片的选择、原子落盘、字体动态加载及设置持久化。
class AppearanceController extends Notifier<AppearanceSettings> {
  late LibraryPersistence _persistence;
  /// 字体下载操作的自增序号：只有最新一次操作才允许改写状态，
  /// 用于丢弃被用户取消或被新选择取代的旧下载结果。
  int _operation = 0;

  /// 从持久化恢复外观设置；若上次选择了自定义字体，异步重新加载字体文件，
  /// 文件缺失或加载失败时静默回退主题字体。
  @override
  AppearanceSettings build() {
    _persistence = ref.read(libraryPersistenceProvider);
    final raw = _persistence.read('appearance-settings');
    final restored = raw == null
        ? const AppearanceSettings()
        : AppearanceSettings.fromJson(raw);
    if (restored.fontMode == AppearanceFontMode.custom &&
        restored.font != null) {
      Future.microtask(() => _restoreFont(restored));
    }
    return restored;
  }

  /// 切换字体模式：回主题模式立即提交；切自定义模式只改状态，
  /// 等选好字体后再落盘，避免持久化"自定义但无字体"的中间态。
  Future<void> setFontMode(AppearanceFontMode mode) async {
    if (mode == AppearanceFontMode.theme) {
      await _commit(state.copyWith(fontMode: mode, error: null));
    } else {
      state = state.copyWith(fontMode: mode, error: null);
      await _persist();
    }
  }

  /// 切换播放页样式模式并提交。
  Future<void> setPlaybackMode(AppearancePlaybackMode mode) =>
      _commit(state.copyWith(playbackMode: mode, error: null));

  /// 切换播放控件外观并提交。
  Future<void> setPlaybackControlsStyle(PlaybackControlsStyle style) =>
      _commit(state.copyWith(playbackControlsStyle: style, error: null));

  /// 切换背景模式：回主题模式立即提交；切自定义背景只改状态，
  /// 等导入图片后再落盘，避免持久化"自定义但无图片"的中间态。
  Future<void> setBackgroundMode(AppearanceBackgroundMode mode) async {
    if (mode == AppearanceBackgroundMode.theme) {
      await _commit(state.copyWith(backgroundMode: mode, error: null));
    } else {
      state = state.copyWith(backgroundMode: mode, error: null);
      await _persist();
    }
  }

  /// 导入背景图片：校验格式后按内容哈希存入应用支持目录并提交设置。
  /// 文件名即哈希，天然去重：同一图片重复导入不会新增文件。
  Future<void> importBackground() async {
    try {
      final selected = await _selectBackground();
      if (selected == null) return;
      final extension = p.extension(selected.name).toLowerCase();
      final bytes = selected.bytes;
      if (!_isSupportedImage(extension, bytes)) {
        state = state.copyWith(error: '请选择有效的 JPG 或 WebP 图片');
        return;
      }
      final hash = sha256.convert(bytes).toString();
      final directory = await _assetDirectory('backgrounds');
      final target = File(p.join(directory.path, '$hash$extension'));
      if (!await target.exists()) await _writeAtomic(target, bytes);
      await _commit(
        state.copyWith(
          backgroundMode: AppearanceBackgroundMode.custom,
          backgroundPath: target.path,
          error: null,
        ),
      );
    } catch (_) {
      state = state.copyWith(error: '背景图片读取或保存失败，请重试');
    }
  }

  /// Android 使用系统照片选择器，授权仅对本次选中的图片有效，
  /// 因此必须在授权失效前读入字节并删除原生导出的临时文件；
  /// 没有原生通道的平台回退到文件选择器，保持相同的按文档授权语义。
  Future<_SelectedBackground?> _selectBackground() async {
    try {
      final raw = await _systemChannel.invokeMethod<Object?>(
        'pickBackgroundImage',
      );
      if (raw == null) {
        return null;
      }
      if (raw is! Map) {
        throw const FormatException('Invalid image picker result');
      }
      final path = raw['path'];
      final name = raw['name'];
      if (path is! String || path.isEmpty) {
        throw const FormatException('Image picker returned no path');
      }
      final file = File(path);
      try {
        return _SelectedBackground(
          name: name is String && name.isNotEmpty ? name : p.basename(path),
          bytes: await file.readAsBytes(),
        );
      } finally {
        if (await file.exists()) await file.delete();
      }
    } on MissingPluginException {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'webp'],
        withReadStream: true,
      );
      if (result == null || result.files.isEmpty) return null;
      final file = result.files.single;
      return _SelectedBackground(
        name: file.name,
        bytes: await _readFile(file, 32 * 1024 * 1024),
      );
    }
  }

  /// 清除自定义背景：先提交回主题模式，再删除之前导入的背景文件，
  /// 顺序保证即使删除失败界面也不会引用失效路径。
  Future<void> clearBackground() async {
    final oldPath = state.backgroundPath;
    await _commit(
      state.copyWith(
        backgroundMode: AppearanceBackgroundMode.theme,
        backgroundPath: null,
        error: null,
      ),
    );
    if (oldPath != null) {
      final file = File(oldPath);
      if (await file.exists()) await file.delete();
    }
  }

  /// 导入本地字体文件：校验 TTF/OTF 魔数后按内容哈希落盘，加入安装索引，
  /// 并立即动态加载、提交为当前字体。同哈希文件复用，不重复写入。
  Future<void> importLocalFont() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf'],
        withReadStream: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final extension = p.extension(file.name).toLowerCase();
      final bytes = await _readFile(file, 32 * 1024 * 1024);
      if (!_isSupportedFont(extension, bytes)) {
        state = state.copyWith(error: '请选择有效的 TTF 或 OTF 字体');
        return;
      }
      final hash = sha256.convert(bytes).toString();
      final directory = await _assetDirectory('fonts');
      final target = File(p.join(directory.path, '$hash$extension'));
      if (!await target.exists()) await _writeAtomic(target, bytes);
      final selection = AppearanceFontSelection(
        source: AppearanceFontSource.local,
        id: 'local_$hash',
        name: p.basenameWithoutExtension(file.name),
        family: 'NoraLocal_${hash.substring(0, 12)}',
        path: target.path,
        sha256: hash,
      );
      final localFonts = [
        selection,
        ...state.localFonts.where((item) => item.id != selection.id),
      ];
      state = state.copyWith(localFonts: localFonts);
      await _loadAndCommitFont(selection);
    } catch (error) {
      state = state.copyWith(error: _message(error));
    }
  }

  /// 下载并应用服务器字体：优先命中本地缓存（校验体积与哈希，损坏则
  /// 删除重下）；[_operation] 序号保证被后续选择取代的旧下载不再写状态。
  Future<void> selectServerFont(ServerFontItem item) async {
    final op = ++_operation;
    state = state.copyWith(loading: true, error: null, downloadProgress: null);
    final call = ServiceCall(timeout: const Duration(seconds: 120));
    try {
      final directory = await _assetDirectory('fonts');
      final target = File(
        p.join(directory.path, '${item.sha256}.${item.format}'),
      );
      List<int> bytes;
      if (await target.exists()) {
        bytes = await target.readAsBytes();
        if (bytes.length != item.sizeBytes ||
            sha256.convert(bytes).toString() != item.sha256) {
          await target.delete();
          bytes = await _downloadServerFont(item, call);
        }
      } else {
        bytes = await _downloadServerFont(item, call);
      }
      if (!await target.exists()) await _writeAtomic(target, bytes);
      if (op != _operation) return;
      await _loadAndCommitFont(
        AppearanceFontSelection(
          source: AppearanceFontSource.server,
          id: item.id,
          name: item.name,
          family: item.family,
          path: target.path,
          sha256: item.sha256,
        ),
      );
    } catch (error) {
      if (op == _operation) {
        state = state.copyWith(loading: false, downloadProgress: null, error: _message(error));
      }
    } finally {
      call.finish();
    }
  }

  /// 从安装索引中选择已导入的本地字体；已是当前字体时直接返回，
  /// 文件被外部删除时提示重新导入而不是静默失败。
  Future<void> selectLocalFont(AppearanceFontSelection selection) async {
    if (state.fontMode == AppearanceFontMode.custom &&
        state.font?.id == selection.id) {
      return;
    }
    if (!await File(selection.path).exists()) {
      state = state.copyWith(error: '本地字体文件不存在，请重新导入');
      return;
    }
    await _loadAndCommitFont(selection);
  }

  /// 下载服务器字体字节：带进度上报、体积上限与 sha256 校验。
  /// 有 HTTPS 直链先走 CDN，失败回退认证下载接口；校验失败按服务失败
  /// 抛出，调用方不落盘，防止损坏或篡改的字体进入本地缓存。
  Future<List<int>> _downloadServerFont(
    ServerFontItem item,
    ServiceCall call,
  ) async {
    final tracker = DownloadProgressTracker(
      item.sizeBytes,
      (progress) => state = state.copyWith(downloadProgress: progress),
    )..restart();
    final cloud = ref.read(cloudRepositoryProvider);
    if (cloud.base == null) {
      tracker.dispose();
      throw const ServiceFailure('CLOUD_NOT_CONFIGURED');
    }
    final access = await _fontAccess(cloud, call);
    dynamic raw;
    final direct = item.downloadUrl;
    if (direct != null) {
      try {
        raw = await cloud.request(
          'GET',
          const [],
          call,
          authenticated: false,
          responseType: ResponseType.bytes,
          maxBytes: item.sizeBytes,
          rawTarget: Uri.parse(direct),
            followRedirects: true,
            onReceiveProgress: (received, _) => tracker.update(received),
        );
      } catch (_) {
        tracker.restart();
        raw = await cloud.request(
          'GET',
          ['fonts', item.id, 'download'],
          call,
          authenticated: access != 'anonymous',
          responseType: ResponseType.bytes,
          maxBytes: item.sizeBytes,
          followRedirects: true,
          onReceiveProgress: (received, _) => tracker.update(received),
        );
      }
    } else {
      raw = await cloud.request(
        'GET',
        ['fonts', item.id, 'download'],
        call,
        authenticated: access != 'anonymous',
        responseType: ResponseType.bytes,
        maxBytes: item.sizeBytes,
        followRedirects: true,
        onReceiveProgress: (received, _) => tracker.update(received),
      );
    }
    final bytes = List<int>.from(raw as List);
    tracker.setPhase(DownloadPhase.verifying);
    if (bytes.length != item.sizeBytes ||
        sha256.convert(bytes).toString() != item.sha256) {
      tracker.dispose();
      throw const ServiceFailure('FONT_CHECKSUM_MISMATCH');
    }
    tracker.dispose();
    return bytes;
  }

  /// 拉取服务器字体列表：逐项核对本地缓存标记已下载状态，
  /// 已下载的排前、其余按名称排序，方便用户避免重复下载。
  Future<List<ServerFontItem>> fetchServerFonts() async {
    final cloud = ref.read(cloudRepositoryProvider);
    final call = ServiceCall();
    try {
      final access = await _fontAccess(cloud, call);
      final raw = object(
        await cloud.request(
          'GET',
          ['fonts'],
          call,
          authenticated: access != 'anonymous',
        ),
      );
      final items = raw['items'];
      if (items is! List) throw const ServiceFailure('INVALID_RESPONSE');
      final serverFonts = [
        for (final value in items) ServerFontItem.fromJson(object(value)),
      ];
      final directory = await _assetDirectory('fonts');
      final decorated = <ServerFontItem>[];
      for (final item in serverFonts) {
        decorated.add(
          item.copyWith(downloaded: await _isCachedFont(item, directory)),
        );
      }
      decorated.sort((a, b) {
        if (a.downloaded != b.downloaded) return a.downloaded ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      return decorated;
    } finally {
      call.finish();
    }
  }

  /// 判断字体文件是否已在本地缓存且完整（体积 + sha256 双重校验），
  /// 只看存在不够，半截写入的文件必须视为未缓存。
  Future<bool> _isCachedFont(ServerFontItem item, Directory directory) async {
    final target = File(
      p.join(directory.path, '${item.sha256}.${item.format}'),
    );
    if (!await target.exists() || await target.length() != item.sizeBytes) {
      return false;
    }
    return sha256.convert(await target.readAsBytes()).toString() == item.sha256;
  }

  /// 查询服务端字体功能的开关与访问级别（匿名/登录），结果决定后续
  /// 请求是否需要携带认证；功能关闭时直接失败，不发起无谓下载。
  Future<String> _fontAccess(CloudRepository cloud, ServiceCall call) async {
    final caps = object(
      await cloud.request('GET', ['capabilities'], call, authenticated: false),
    );
    final fonts = object(caps['fonts']);
    if (fonts['enabled'] != true) throw const ServiceFailure('FONTS_DISABLED');
    final access = fonts['access'];
    if (access is! String || !{'anonymous', 'login'}.contains(access)) {
      throw const ServiceFailure('INVALID_RESPONSE');
    }
    return access;
  }

  /// 启动时恢复上次选择的自定义字体：字体文件不随设置持久化存在，
  /// 加载失败就回退主题字体，保证界面总能渲染。
  Future<void> _restoreFont(AppearanceSettings restored) async {
    final selection = restored.font;
    if (selection == null) return;
    final file = File(selection.path);
    if (!await file.exists()) {
      state = state.copyWith(fontMode: AppearanceFontMode.theme, font: null);
      return;
    }
    try {
      await _loadFont(selection.family, await file.readAsBytes());
    } catch (_) {
      state = state.copyWith(fontMode: AppearanceFontMode.theme, font: null);
    }
  }

  /// 卸载服务器字体：删除两种扩展名的缓存文件；若正被使用则同步
  /// 提交回主题字体，避免设置引用已删除的文件。
  Future<void> uninstallServerFont(ServerFontItem item) async {
    final directory = await _assetDirectory('fonts');
    for (final extension in const ['ttf', 'otf']) {
      final file = File(p.join(directory.path, '${item.sha256}.$extension'));
      if (await file.exists()) await file.delete();
    }
    if (state.font?.id == item.id &&
        state.font?.source == AppearanceFontSource.server) {
      await _commit(
        state.copyWith(
          fontMode: AppearanceFontMode.theme,
          font: null,
          error: null,
        ),
      );
    }
  }

  /// 卸载本地导入字体：删除文件并从安装索引移除；若正被使用则回退
  /// 主题字体，其余情况仅更新索引。
  Future<void> uninstallLocalFont(AppearanceFontSelection selection) async {
    final file = File(selection.path);
    if (await file.exists()) await file.delete();
    final remaining = state.localFonts
        .where((item) => item.id != selection.id)
        .toList(growable: false);
    if (state.font?.id == selection.id &&
        state.font?.source == AppearanceFontSource.local) {
      await _commit(
        state.copyWith(
          fontMode: AppearanceFontMode.theme,
          font: null,
          localFonts: remaining,
          error: null,
        ),
      );
    } else {
      await _commit(state.copyWith(localFonts: remaining, error: null));
    }
  }

  /// 读取字体文件、动态注册字族，成功后才提交为当前字体并落盘；
  /// 先加载后提交可确保持久化设置引用的字体一定可用。
  Future<void> _loadAndCommitFont(AppearanceFontSelection selection) async {
    state = state.copyWith(loading: true, downloadProgress: null, error: null);
    try {
      await _loadFont(
        selection.family,
        await File(selection.path).readAsBytes(),
      );
      await _commit(
        state.copyWith(
          fontMode: AppearanceFontMode.custom,
          font: selection,
          loading: false,
          downloadProgress: null,
          error: null,
        ),
      );
    } catch (error) {
      state = state.copyWith(
        loading: false,
        downloadProgress: null,
        error: _message(error),
      );
    }
  }

  /// 用运行时 FontLoader 把字体字节注册到指定字族名，供主题 fontFamily 引用。
  Future<void> _loadFont(String family, List<int> bytes) async {
    final loader = FontLoader(family);
    loader.addFont(Future.value(Uint8List.fromList(bytes).buffer.asByteData()));
    await loader.load();
  }

  /// 更新状态并持久化，作为所有"提交型"操作的统一出口。
  Future<void> _commit(AppearanceSettings next) async {
    state = next;
    await _persist();
  }

  /// 写回外观设置；使用确认写入以保证落盘成功，失败时提示用户。
  Future<void> _persist() async {
    try {
      await _persistence.writeConfirmed('appearance-settings', state.toJson());
    } catch (_) {
      state = state.copyWith(error: '外观设置保存失败，请重试');
    }
  }

  /// 返回外观资源（字体/背景）在应用支持目录下的子目录并确保存在。
  Future<Directory> _assetDirectory(String name) async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory(p.join(root.path, 'appearance', name));
    await directory.create(recursive: true);
    return directory;
  }

  /// 先写临时文件再原子 rename，避免中断产生半截字体/图片被当作有效缓存。
  Future<void> _writeAtomic(File target, List<int> bytes) async {
    final temporary = File(
      '${target.path}.part-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      await temporary.rename(target.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  /// 从文件选择器读取字节并强制体积上限；优先流式读取以便及时超限中断，
  /// 已整体载入的分支同样校验，防止超大文件耗尽内存。
  Future<Uint8List> _readFile(PlatformFile file, int maxBytes) async {
    if (file.readStream != null) {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in file.readStream!) {
        builder.add(chunk);
        if (builder.length > maxBytes) {
          throw const ServiceFailure('ASSET_SIZE_LIMIT');
        }
      }
      return builder.takeBytes();
    }
    final bytes = file.bytes;
    if (bytes == null || bytes.length > maxBytes) {
      throw const ServiceFailure('ASSET_SIZE_LIMIT');
    }
    return bytes;
  }

  /// 校验图片真实格式：扩展名与文件头魔数（JPEG FFD8FF / WEBP RIFF+WEBP）
  /// 必须同时匹配，防止改名文件混入。
  bool _isSupportedImage(String extension, List<int> bytes) {
    final jpeg = extension == '.jpg' || extension == '.jpeg';
    final validJpeg =
        bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF;
    final validWebp =
        extension == '.webp' &&
        bytes.length >= 12 &&
        ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
        ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP';
    return (jpeg && validJpeg) || validWebp;
  }

  /// 校验字体真实格式：扩展名限定 ttf/otf，且文件头签名（OTTO / 0x00010000 /
  /// true / ttcf）必须匹配，防止改名或损坏的文件进入安装索引。
  bool _isSupportedFont(String extension, List<int> bytes) {
    if (bytes.length < 4 || (extension != '.ttf' && extension != '.otf')) {
      return false;
    }
    final signature = ascii.decode(bytes.sublist(0, 4), allowInvalid: true);
    return extension == '.otf'
        ? signature == 'OTTO'
        : (bytes[0] == 0 && bytes[1] == 1 && bytes[2] == 0 && bytes[3] == 0) ||
              signature == 'true' ||
              signature == 'ttcf';
  }

  /// 把内部服务错误码翻译成面向用户的中文提示；未知错误统一为通用
  /// 字体加载失败文案，不泄漏内部细节。
  String _message(Object error) => switch (error) {
    ServiceFailure(code: final code) => switch (code) {
      'FONT_CHECKSUM_MISMATCH' => '字体校验失败，请重试',
      'ASSET_SIZE_LIMIT' => '文件不能超过 32 MB',
      'NEEDS_LOGIN' => '请先登录云服务器',
      _ => '字体加载失败，请重试',
    },
    _ => '字体加载失败，请重试',
  };
}
