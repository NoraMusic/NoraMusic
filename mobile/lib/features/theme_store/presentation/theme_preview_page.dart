import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../theme/theme_package_manager.dart';
import '../../../theme/theme_loader.dart';
import '../../../designsystem/layered_background.dart';

/// 主题包预览和测试页面
class ThemePreviewPage extends ConsumerStatefulWidget {
  const ThemePreviewPage({super.key});

  @override
  ConsumerState<ThemePreviewPage> createConsumerState() => _ThemePreviewPageState();
}

class _ThemePreviewPageState extends ConsumerState<ThemePreviewPage> {
  String? _selectedThemeId;
  LoadedThemePackage? _loadedTheme;
  bool _isLoading = false;
  String? _errorMessage;

  final List<Map<String, String>> _builtinThemes = [
    {
      'id': 'ink-wash-mountains-pro',
      'name': '水墨山水 Pro',
      'asset': 'assets/themes/ink-wash-mountains-pro.noratheme',
    },
    {
      'id': 'cosmic-universe-pro',
      'name': '宇宙奇观 Pro',
      'asset': 'assets/themes/cosmic-universe-pro.noratheme',
    },
    {
      'id': 'sakura-dream-pro',
      'name': '樱花梦境 Pro',
      'asset': 'assets/themes/sakura-dream-pro.noratheme',
    },
  ];

  Future<void> _loadTheme(String themeId, String assetPath) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _selectedThemeId = themeId;
    });

    try {
      final manager = ref.read(themePackageManagerProvider.notifier);
      await manager.loadBuiltinPackage(assetPath, themeId);

      // 获取加载的主题
      final state = ref.read(themePackageManagerProvider);
      final loadedTheme = state.loadedThemes[themeId];

      setState(() {
        _loadedTheme = loadedTheme;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('主题包测试'),
        backgroundColor: Colors.black87,
      ),
      body: Column(
        children: [
          // 主题选择器
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey[900],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '选择主题:',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _builtinThemes.map((theme) {
                    final isSelected = _selectedThemeId == theme['id'];
                    return ChoiceChip(
                      label: Text(theme['name']!),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected) {
                          _loadTheme(theme['id']!, theme['asset']!);
                        }
                      },
                      selectedColor: Colors.blue,
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : Colors.black87,
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          // 预览区域
          Expanded(
            child: _buildPreviewArea(),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewArea() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('加载主题中...'),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                size: 64,
                color: Colors.red,
              ),
              const SizedBox(height: 16),
              const Text(
                '加载失败',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
            ],
          ),
        ),
      );
    }

    if (_loadedTheme == null) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.palette,
              size: 64,
              color: Colors.grey,
            ),
            SizedBox(height: 16),
            Text(
              '请选择一个主题预览',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      );
    }

    return _buildThemePreview(_loadedTheme!);
  }

  Widget _buildThemePreview(LoadedThemePackage theme) {
    final tokens = theme.tokens;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 主题信息
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tokens.name,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tokens.description,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  _buildInfoRow('版本', theme.manifest.version),
                  _buildInfoRow('作者', theme.manifest.author),
                  if (tokens.fontFamily != null)
                    _buildInfoRow('自定义字体', tokens.fontFamily!),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 背景图层预览
          if (theme.manifest.assets.backgrounds != null &&
              theme.manifest.assets.backgrounds!.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '背景图层',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 200,
                      child: LayeredBackground(
                        layers: theme.manifest.assets.backgrounds!,
                        scrollOffset: 0,
                        assetResolver: (path) => theme.assetResolver.resolveAsset(path),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...theme.manifest.assets.backgrounds!.map((layer) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                layer.path,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            Text(
                              '视差: ${layer.parallaxSpeed.toStringAsFixed(1)}',
                              style: const TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 16),

          // 播放器配置
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '播放器配置',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  _buildInfoRow(
                    '背景模糊强度',
                    tokens.player.backgroundBlurIntensity.toStringAsFixed(1),
                  ),
                  _buildInfoRow(
                    '背景叠加透明度',
                    tokens.player.backgroundOverlayOpacity.toStringAsFixed(2),
                  ),
                  const Divider(height: 24),
                  _buildInfoRow(
                    '光晕效果',
                    tokens.player.haloEnabled ? '启用' : '禁用',
                  ),
                  if (tokens.player.haloEnabled) ...[
                    _buildInfoRow(
                      '光晕旋转周期',
                      '${tokens.player.haloDuration}ms',
                    ),
                    _buildInfoRow(
                      '光晕模糊',
                      tokens.player.haloBlur.toStringAsFixed(1),
                    ),
                    _buildInfoRow(
                      '光晕不透明度',
                      tokens.player.haloOpacity.toStringAsFixed(2),
                    ),
                  ],
                  const Divider(height: 24),
                  _buildInfoRow(
                    '呼吸效果',
                    tokens.player.breathEnabled ? '启用' : '禁用',
                  ),
                  if (tokens.player.breathEnabled) ...[
                    _buildInfoRow(
                      '呼吸周期',
                      '${tokens.player.breathDuration}ms',
                    ),
                    _buildInfoRow(
                      '呼吸缩放',
                      tokens.player.breathScale.toStringAsFixed(2),
                    ),
                  ],
                  const Divider(height: 24),
                  _buildInfoRow(
                    '封面圆角',
                    tokens.player.coverBorderRadius.toStringAsFixed(1),
                  ),
                  _buildInfoRow(
                    '封面阴影模糊',
                    tokens.player.coverShadowBlur.toStringAsFixed(1),
                  ),
                  _buildInfoRow(
                    '封面阴影不透明度',
                    tokens.player.coverShadowOpacity.toStringAsFixed(2),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 字体测试
          if (tokens.fontFamily != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '自定义字体预览',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '春眠不觉晓，处处闻啼鸟。',
                      style: TextStyle(
                        fontFamily: tokens.fontFamily,
                        fontSize: 24,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '夜来风雨声，花落知多少。',
                      style: TextStyle(
                        fontFamily: tokens.fontFamily,
                        fontSize: 24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.grey),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
