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

const _systemChannel = MethodChannel('noramusic/system');

class _SelectedBackground {
  const _SelectedBackground({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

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
    this.localFonts = const [],
    this.playbackMode = AppearancePlaybackMode.theme,
    this.backgroundMode = AppearanceBackgroundMode.theme,
    this.backgroundPath,
    this.loading = false,
    this.downloadProgress,
    this.error,
  });

  final AppearanceFontMode fontMode;
  final AppearanceFontSelection? font;

  /// Local imports are kept as an install index so switching fonts never
  /// removes the previous file and the user can choose it again offline.
  final List<AppearanceFontSelection> localFonts;
  final AppearancePlaybackMode playbackMode;
  final AppearanceBackgroundMode backgroundMode;
  final String? backgroundPath;
  final bool loading;
  final DownloadProgress? downloadProgress;
  final String? error;

  AppearanceSettings copyWith({
    AppearanceFontMode? fontMode,
    Object? font = _unset,
    List<AppearanceFontSelection>? localFonts,
    AppearancePlaybackMode? playbackMode,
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

  Map<String, dynamic> toJson() => {
    'fontMode': fontMode.name,
    if (font != null) 'font': font!.toJson(),
    'localFonts': localFonts.map((item) => item.toJson()).toList(),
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
    final selected = AppearanceFontSelection.fromJson(json['font']);
    final localFonts = <AppearanceFontSelection>[
      for (final raw in (json['localFonts'] as List? ?? const []))
        if (AppearanceFontSelection.fromJson(raw) case final item?)
          if (item.source == AppearanceFontSource.local) item,
    ];
    // Migrate the previously selected local font into the install index.
    if (selected?.source == AppearanceFontSource.local &&
        !localFonts.any((item) => item.id == selected!.id)) {
      localFonts.insert(0, selected!);
    }
    return AppearanceSettings(
      fontMode: parseFontMode(),
      font: selected,
      localFonts: List.unmodifiable(localFonts),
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

  /// Android uses the Photo Picker, which grants access only to the image
  /// selected in this operation. The file-picker fallback retains the same
  /// per-document access semantics on platforms without the native channel.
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

  Future<bool> _isCachedFont(ServerFontItem item, Directory directory) async {
    final target = File(
      p.join(directory.path, '${item.sha256}.${item.format}'),
    );
    if (!await target.exists() || await target.length() != item.sizeBytes) {
      return false;
    }
    return sha256.convert(await target.readAsBytes()).toString() == item.sha256;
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
