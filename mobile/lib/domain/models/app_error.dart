import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_error.freezed.dart';

/// 错误大类：参数校验、网络、超时、鉴权、权限、不存在、冲突、不支持、
/// 存储、播放器与未知，供 UI 选择恢复策略与文案。
enum AppErrorKind {
  validation,
  network,
  timeout,
  auth,
  permission,
  notFound,
  conflict,
  unsupported,
  storage,
  player,
  unknown,
}

/// 稳定的机器可读错误码常量；适配器与音源层复用这些码，UI 据此区分具体失败原因。
abstract final class ErrorCodes {
  static const catalogUnsupported = 'CatalogUnsupported';
  static const catalogUnavailable = 'CatalogUnavailable';
  static const catalogSchemaChanged = 'CatalogSchemaChanged';
  static const paginationStalled = 'PaginationStalled';
  static const accessRestricted = 'AccessRestricted';
  static const captchaRequired = 'CaptchaRequired';
  static const noActiveSource = 'NoActiveSource';
  static const sourcePlatformUnsupported = 'SourcePlatformUnsupported';
  static const sourceQualityUnsupported = 'SourceQualityUnsupported';
  static const sourceInitFailed = 'SourceInitFailed';
  static const sourceTimeout = 'SourceTimeout';
  static const sourceCrashed = 'SourceCrashed';
  static const sourceRuntimeUnavailable = 'SourceRuntimeUnavailable';
  static const sourceImportRejected = 'SourceImportRejected';
  static const sourceQuotaExceeded = 'SourceQuotaExceeded';
  static const metadataIncomplete = 'MetadataIncomplete';
  static const metadataIncompatible = 'MetadataIncompatible';
  static const trackNotFound = 'TrackNotFound';
  static const resourceUnavailable = 'ResourceUnavailable';
  static const rateLimited = 'RateLimited';
}

/// 目录层结构化失败。失败必须能区分“未接入”“平台故障”“协议变化”
/// “明确不存在”，适配器不能把异常吞成空列表。
final class CatalogException implements Exception {
  /// 携带结构化 [AppError] 抛出目录层失败。
  const CatalogException(this.error);

  final AppError error;

  /// 输出含错误码与消息的可读文本。
  @override
  String toString() => 'CatalogException(${error.code}: ${error.message})';
}

/// 音源导入、激活与运行时失败。导入被拒绝不是"导入了一个坏脚本"，
/// 激活失败必须保留导入记录，运行时崩溃必须递增代次。
final class SourceException implements Exception {
  /// 携带结构化 [AppError] 抛出音源层失败。
  const SourceException(this.error);

  final AppError error;

  /// 输出含错误码与消息的可读文本。
  @override
  String toString() => 'SourceException(${error.code}: ${error.message})';
}

/// 结构化应用错误：稳定错误码、面向用户消息、错误大类、是否可重试及可选上下文。
@freezed
abstract class AppError with _$AppError {
  const factory AppError({
    required String code,
    required String message,
    required AppErrorKind kind,
    required bool retryable,
    String? cause,
    String? operationId,
    @Default(<String, String>{}) Map<String, String> fieldErrors,
  }) = _AppError;
}

/// 功能可用性状态：可用、不可用、需权限、需登录。
enum AvailabilityStatus {
  available,
  unavailable,
  permissionRequired,
  loginRequired,
}

/// 功能所依赖的能力来源：本地、目录平台、音源脚本或云端。
enum AvailabilityDependency {
  local,
  catalogPlatform,
  sourceScript,
  cloud,
}

/// 引导用户恢复功能的建议动作。
enum RecoveryAction {
  retry,
  openSources,
  selectPlatform,
  requestPermission,
  signIn,
  configureCloud,
}

/// 单一功能的可用性描述：状态、依赖来源、提示文案及可选的恢复动作与所需权限。
@freezed
abstract class FeatureAvailability with _$FeatureAvailability {
  const factory FeatureAvailability({
    required AvailabilityStatus status,
    required AvailabilityDependency dependency,
    required String message,
    String? reasonCode,
    String? requiredPermission,
    @Default(false) bool requiredLogin,
    RecoveryAction? recoveryAction,
  }) = _FeatureAvailability;
}
