import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_error.freezed.dart';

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
  static const metadataIncomplete = 'MetadataIncomplete';
  static const metadataIncompatible = 'MetadataIncompatible';
  static const trackNotFound = 'TrackNotFound';
  static const resourceUnavailable = 'ResourceUnavailable';
  static const rateLimited = 'RateLimited';
}

/// 目录层结构化失败。失败必须能区分“未接入”“平台故障”“协议变化”
/// “明确不存在”，适配器不能把异常吞成空列表。
final class CatalogException implements Exception {
  const CatalogException(this.error);

  final AppError error;

  @override
  String toString() => 'CatalogException(${error.code}: ${error.message})';
}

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

enum AvailabilityStatus {
  available,
  unavailable,
  permissionRequired,
  loginRequired,
}

enum AvailabilityDependency {
  local,
  catalogPlatform,
  sourceScript,
  thirdParty,
  cloud,
}

enum RecoveryAction {
  retry,
  openSources,
  selectPlatform,
  requestPermission,
  signIn,
  configureCloud,
}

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
