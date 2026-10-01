import 'package:flutter/material.dart';
import 'package:noramusic/features/theme_store/presentation/theme_store_page.dart';

/// Compatibility entry point: previews now come from the connected backend.
class ThemePreviewPage extends StatelessWidget {
  const ThemePreviewPage({super.key});
  @override
  Widget build(BuildContext context) => const ThemeStorePage();
}
