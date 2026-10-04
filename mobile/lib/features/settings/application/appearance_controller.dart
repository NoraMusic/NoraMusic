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
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/tokens/player_scene_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum AppearanceFontMode { theme, custom }

enum AppearancePlaybackMode { theme, immersive, vinyl, coverFocus, coverOnly }

enum AppearanceBackgroundMode { theme, custom }

enum AppearanceFontSource { server, local }

@immutable
class AppearanceFontSelection {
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

  Map<String, dynamic> toJson() => {
    'source': source.name,
    'id': id,
    'name': name,
    'family': family,
    'path': path,
    if (sha256 != null) 'sha256': sha256,
  };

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

@immutable
class AppearanceSettings {
  const AppearanceSettings({
    this.fontMode = AppearanceFontMode.theme,
    this.font,
    this.playbackMode = AppearancePlaybackMode.theme,
    this.backgroundMode = AppearanceBackgroundMode.theme,
    this.backgroundPath,
    this.loading = false,
    this.error,
  });

  final AppearanceFontMode fontMode;
  final AppearanceFontSelection? font;
  final AppearancePlaybackMode playbackMode;
  final AppearanceBackgroundMode backgroundMode;
  final String? backgroundPath;
  final bool loading;
  final String? error;

  AppearanceSettings copyWith({
    AppearanceFontMode? fontMode,
    Object? font = _unset,
    AppearancePlaybackMode? playbackMode,
    AppearanceBackgroundMode? backgroundMode,
    Object? backgroundPath = _unset,
    bool? loading,
    Object? error = _unset,
  }) => AppearanceSettings(
    fontMode: fontMode ?? this.fontMode,
    font: identical(font, _unset)
        ? this.font
        : font as AppearanceFontSelection?,
    playbackMode: playbackMode ?? this.playbackMode,
    backgroundMode: backgroundMode ?? this.backgroundMode,
    backgroundPath: identical(backgroundPath, _unset)
        ? this.backgroundPath
        : backgroundPath as String?,
    loading: loading ?? this.loading,
    error: identical(error, _unset) ? this.error : error as String?,
  );

  Map<String, dynamic> toJson() => {
    'fontMode': fontMode.name,
    if (font != null) 'font': font!.toJson(),
    'playbackMode': playbackMode.name,
    'backgroundMode': backgroundMode.name,
    if (backgroundPath != null) 'backgroundPath': backgroundPath,
  };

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
    return AppearanceSettings(
      fontMode: parseFontMode(),
      font: AppearanceFontSelection.fromJson(json['font']),
      playbackMode: parsePlaybackMode(),
      backgroundMode: parseBackgroundMode(),
      backgroundPath: background is String && background.isNotEmpty
          ? background
          : null,
    );
  }

  static const Object _unset = Object();
}

class ServerFontItem {
  const ServerFontItem({
    required this.id,
    required this.name,
    required this.family,
    required this.format,
    required this.sha256,
    required this.sizeBytes,
  });

  final String id;
  final String name;
  final String family;
  final String format;
  final String sha256;
  final int sizeBytes;

  factory ServerFontItem.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final family = json['family'];
    final format = json['format'];
    final hash = json['sha256'];
    final size = json['sizeBytes'];
    if ([id, name, family, format, hash].any((value) => value is! String) ||
        size is! int ||
        !RegExp(r'^font_[a-zA-Z0-9_-]+$').hasMatch(id as String) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash as String) ||
        !{'ttf', 'otf'}.contains((format as String).toLowerCase()) ||
        size < 1 ||
        size > 32 * 1024 * 1024) {
      throw const ServiceFailure('INVALID_RESPONSE');
    }
    return ServerFontItem(
      id: id,
      name: name,
      family: family,
      format: format,
      sha256: hash,
      sizeBytes: size,
    );
  }
}

final appearanceControllerProvider =
    NotifierProvider<AppearanceController, AppearanceSettings>(
      AppearanceController.new,
    );

final appearanceEffectiveThemeProvider = Provider<AppTheme>((ref) {
  final theme = ref.watch(activeThemeProvider);
  final settings = ref.watch(appearanceControllerProvider);
  return theme.copyWithTokens(applyAppearanceOverrides(theme.tokens, settings));
});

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

extension on AppTheme {
  AppTheme copyWithTokens(NoraThemeTokens tokens) =>
      _TokenOverrideTheme(this, tokens);
}

class _TokenOverrideTheme implements AppTheme {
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

  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

class AppearanceController extends Notifier<AppearanceSettings> {
  late LibraryPersistence _persistence;
  int _operation = 0;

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

  Future<void> setFontMode(AppearanceFontMode mode) async {
    if (mode == AppearanceFontMode.theme) {
      await _commit(state.copyWith(fontMode: mode, error: null));
    } else {
      state = state.copyWith(fontMode: mode, error: null);
      await _persist();
    }
  }

  Future<void> setPlaybackMode(AppearancePlaybackMode mode) =>
      _commit(state.copyWith(playbackMode: mode, error: null));

  Future<void> setBackgroundMode(AppearanceBackgroundMode mode) async {
    if (mode == AppearanceBackgroundMode.theme) {
      await _commit(state.copyWith(backgroundMode: mode, error: null));
    } else {
      state = state.copyWith(backgroundMode: mode, error: null);
      await _persist();
    }
  }

  Future<void> importBackground() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'webp'],
      withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    final extension = p.extension(file.name).toLowerCase();
    final bytes = await _readFile(file, 32 * 1024 * 1024);
    if (!_isSupportedImage(extension, bytes)) {
      state = state.copyWith(error: '请选择有效的 JPG 或 WebP 图片');
      return;
    }
    final hash = sha256.convert(bytes).toString();
    final directory = await _assetDirectory('backgrounds');
    final target = File(p.join(directory.path, '$hash$extension'));
    try {
      if (!await target.exists()) await _writeAtomic(target, bytes);
      await _commit(
        state.copyWith(
          backgroundMode: AppearanceBackgroundMode.custom,
          backgroundPath: target.path,
          error: null,
        ),
      );
    } catch (_) {
      state = state.copyWith(error: '背景图片保存失败，请重试');
    }
  }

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
      await _loadAndCommitFont(selection);
    } catch (error) {
      state = state.copyWith(error: _message(error));
    }
  }

  Future<void> selectServerFont(ServerFontItem item) async {
    if (state.fontMode == AppearanceFontMode.custom &&
        state.font?.id == item.id) {
      return;
    }
    final cloud = ref.read(cloudRepositoryProvider);
    if (cloud.base == null) {
      state = state.copyWith(error: '请先配置云服务器');
      return;
    }
    final op = ++_operation;
    state = state.copyWith(loading: true, error: null);
    final call = ServiceCall(timeout: const Duration(seconds: 120));
    try {
      final access = await _fontAccess(cloud, call);
      final bytes = List<int>.from(
        await cloud.request(
          'GET',
          ['fonts', item.id, 'download'],
          call,
          authenticated: access != 'anonymous',
          responseType: ResponseType.bytes,
          maxBytes: item.sizeBytes,
        ) as List,
      );
      if (bytes.length != item.sizeBytes ||
          sha256.convert(bytes).toString() != item.sha256) {
        throw const ServiceFailure('FONT_CHECKSUM_MISMATCH');
      }
      final directory = await _assetDirectory('fonts');
      final target = File(
        p.join(directory.path, '${item.sha256}.${item.format}'),
      );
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
        state = state.copyWith(loading: false, error: _message(error));
      }
    } finally {
      call.finish();
    }
  }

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
      return [
        for (final value in items) ServerFontItem.fromJson(object(value)),
      ];
    } finally {
      call.finish();
    }
  }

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

  Future<void> _loadAndCommitFont(AppearanceFontSelection selection) async {
    state = state.copyWith(loading: true, error: null);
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
          error: null,
        ),
      );
    } catch (error) {
      state = state.copyWith(loading: false, error: _message(error));
    }
  }

  Future<void> _loadFont(String family, List<int> bytes) async {
    final loader = FontLoader(family);
    loader.addFont(Future.value(Uint8List.fromList(bytes).buffer.asByteData()));
    await loader.load();
  }

  Future<void> _commit(AppearanceSettings next) async {
    state = next;
    await _persist();
  }

  Future<void> _persist() async {
    try {
      await _persistence.writeConfirmed('appearance-settings', state.toJson());
    } catch (_) {
      state = state.copyWith(error: '外观设置保存失败，请重试');
    }
  }

  Future<Directory> _assetDirectory(String name) async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory(p.join(root.path, 'appearance', name));
    await directory.create(recursive: true);
    return directory;
  }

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
