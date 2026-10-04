import 'theme_store_item.dart';

/// Invalid versions are never treated as upgrade candidates.
bool isNewerThemeVersion(String latest, String installed) {
  List<BigInt>? parse(String value) =>
      RegExp(r'^\d+\.\d+\.\d+$').hasMatch(value)
      ? value.split('.').map(BigInt.parse).toList()
      : null;
  final next = parse(latest);
  final previous = parse(installed);
  if (next == null || previous == null) {
    return false;
  }
  for (var i = 0; i < 3; i++) {
    final comparison = next[i].compareTo(previous[i]);
    if (comparison != 0) {
      return comparison > 0;
    }
  }
  return false;
}

bool isThemeUpgrade(Map<String, dynamic>? installed, ThemeStoreItem latest) {
  final remote = latest.remoteMetadata;
  if (installed == null || remote == null) {
    return false;
  }
  for (final key in [
    'base',
    'instanceId',
    'serverThemeId',
    'version',
    'sha256',
  ]) {
    if (installed[key] is! String ||
        (installed[key] as String).isEmpty ||
        remote[key] is! String ||
        (remote[key] as String).isEmpty) {
      return false;
    }
  }
  if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(installed['sha256'] as String) ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(remote['sha256'] as String)) {
    return false;
  }
  return installed['base'] == remote['base'] &&
      installed['instanceId'] == remote['instanceId'] &&
      installed['serverThemeId'] == remote['serverThemeId'] &&
      isNewerThemeVersion(latest.version, installed['version'] as String);
}
