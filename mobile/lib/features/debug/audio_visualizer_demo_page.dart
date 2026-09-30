import 'package:flutter/material.dart';
import 'package:noramusic/theme/rendering/audio_visualizer.dart';
import 'package:noramusic/theme/scripting/audio_data_provider.dart';
import 'package:noramusic/theme/scripting/audio_data_provider_impl.dart';

/// 音频可视化演示页面
///
/// 展示三种可视化样式：bars, circle, wave
class AudioVisualizerDemoPage extends StatefulWidget {
  const AudioVisualizerDemoPage({super.key});

  @override
  State<AudioVisualizerDemoPage> createState() =>
      _AudioVisualizerDemoPageState();
}

class _AudioVisualizerDemoPageState extends State<AudioVisualizerDemoPage> {
  late AudioDataProvider _audioProvider;
  VisualizerStyle _currentStyle = VisualizerStyle.bars;
  bool _mirror = true;
  bool _showPeaks = true;
  double _smoothing = 0.7;
  int _barCount = 64;

  @override
  void initState() {
    super.initState();
    // 使用模拟音频数据提供者
    _audioProvider = AudioDataProviderImpl();
  }

  @override
  void dispose() {
    if (_audioProvider is AudioDataProviderImpl) {
      (_audioProvider as AudioDataProviderImpl).dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('Audio Visualizer Demo'),
        backgroundColor: const Color(0xFF1E1E1E),
      ),
      body: Column(
        children: [
          // 可视化显示区域
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF2196F3).withOpacity(0.3),
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AudioVisualizer(
                  audioProvider: _audioProvider,
                  style: _currentStyle,
                  color: _getStyleColor(),
                  secondaryColor: _getStyleSecondaryColor(),
                  barWidth: 4.0,
                  barCount: _barCount,
                  smoothing: _smoothing,
                  showPeaks: _showPeaks,
                  mirror: _mirror,
                  strokeWidth: 2.0,
                ),
              ),
            ),
          ),

          // 音频数据显示
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildAudioDataCard('Bass', _audioProvider.bass),
                _buildAudioDataCard('Mid', _audioProvider.mid),
                _buildAudioDataCard('Treble', _audioProvider.treble),
              ],
            ),
          ),

          // 控制面板
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Color(0xFF1E1E1E),
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Visualization Style',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildStyleButton(VisualizerStyle.bars, 'Bars'),
                    const SizedBox(width: 8),
                    _buildStyleButton(VisualizerStyle.circle, 'Circle'),
                    const SizedBox(width: 8),
                    _buildStyleButton(VisualizerStyle.wave, 'Wave'),
                  ],
                ),
                const SizedBox(height: 16),
                _buildSlider(
                  'Bar Count',
                  _barCount.toDouble(),
                  16,
                  256,
                  (value) => setState(() => _barCount = value.toInt()),
                ),
                _buildSlider(
                  'Smoothing',
                  _smoothing,
                  0.0,
                  1.0,
                  (value) => setState(() => _smoothing = value),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _buildSwitch('Mirror', _mirror, (value) {
                        setState(() => _mirror = value);
                      }),
                    ),
                    Expanded(
                      child: _buildSwitch('Show Peaks', _showPeaks, (value) {
                        setState(() => _showPeaks = value);
                      }),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioDataCard(String label, double value) {
    final percentage = (value * 100).toInt();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF2196F3).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$percentage%',
            style: const TextStyle(
              color: Color(0xFF2196F3),
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStyleButton(VisualizerStyle style, String label) {
    final isSelected = _currentStyle == style;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _currentStyle = style),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF2196F3) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFF2196F3),
              width: 2,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isSelected ? Colors.white : const Color(0xFF2196F3),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSlider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
            Text(
              value is int ? value.toString() : value.toStringAsFixed(2),
              style: const TextStyle(color: Color(0xFF2196F3), fontSize: 14),
            ),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          onChanged: onChanged,
          activeColor: const Color(0xFF2196F3),
          inactiveColor: const Color(0xFF2196F3).withOpacity(0.3),
        ),
      ],
    );
  }

  Widget _buildSwitch(
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 14),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeColor: const Color(0xFF2196F3),
        ),
      ],
    );
  }

  Color _getStyleColor() {
    switch (_currentStyle) {
      case VisualizerStyle.bars:
        return const Color(0xFF2196F3); // 蓝色
      case VisualizerStyle.circle:
        return const Color(0xFFE91E63); // 粉色
      case VisualizerStyle.wave:
        return const Color(0xFF4CAF50); // 绿色
    }
  }

  Color _getStyleSecondaryColor() {
    switch (_currentStyle) {
      case VisualizerStyle.bars:
        return const Color(0xFF00BCD4); // 青色
      case VisualizerStyle.circle:
        return const Color(0xFF9C27B0); // 紫色
      case VisualizerStyle.wave:
        return const Color(0xFF8BC34A); // 浅绿
    }
  }
}
