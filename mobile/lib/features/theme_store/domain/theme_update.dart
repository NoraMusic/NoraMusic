import 'theme_store_item.dart';

/// 按 major.minor.patch 三段逐段比较版本号，latest 高于 installed 时返回 true。
/// 版本号必须是三段数字，非法格式一律不视为升级候选。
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

/// 判断商店条目是否为已安装远程主题的安全升级候选。
///
/// 要求已安装元数据与远端元数据的 base（后端地址）、instanceId（实例标识）、
/// serverThemeId（服务端主题 ID）、version（版本）、sha256（校验摘要）全部为非空字符串，
/// 且两个 sha256 均为合法的 64 位十六进制摘要，并且前三项身份字段完全一致、
/// 远端版本号更高，才允许升级；
/// 目的是防止跨后端实例、来源不明或校验信息残缺的主题包被误当作同一主题的更新。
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
