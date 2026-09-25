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
  static const noActiveSource = 'NoActiveSource';
  static const sourcePlatformUnsupported = 'SourcePlatformUnsupported';
  static const sourceQualityUnsupported = 'SourceQualityUnsupported';
  static const metadataIncomplete = 'MetadataIncomplete';
  static const metadataIncompatible = 'MetadataIncompatible';
  static const trackNotFound = 'TrackNotFound';
  static const resourceUnavailable = 'ResourceUnavailable';
  static const rateLimited = 'RateLimited';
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
