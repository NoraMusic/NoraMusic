// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'app_error.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AppError {
  String get code;
  String get message;
  AppErrorKind get kind;
  bool get retryable;
  String? get cause;
  String? get operationId;
  Map<String, String> get fieldErrors;

  /// Create a copy of AppError
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AppErrorCopyWith<AppError> get copyWith =>
      _$AppErrorCopyWithImpl<AppError>(this as AppError, _$identity);

  @override
  bool operator ==(Object other) {
    final _this = this as AppError;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AppError &&
            (identical(other.code, _this.code) || other.code == _this.code) &&
            (identical(other.message, _this.message) ||
                other.message == _this.message) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.retryable, _this.retryable) ||
                other.retryable == _this.retryable) &&
            (identical(other.cause, _this.cause) ||
                other.cause == _this.cause) &&
            (identical(other.operationId, _this.operationId) ||
                other.operationId == _this.operationId) &&
            const DeepCollectionEquality().equals(
              other.fieldErrors,
              _this.fieldErrors,
            ));
  }

  @override
  int get hashCode {
    final _this = this as AppError;
    return Object.hash(
      runtimeType,
      _this.code,
      _this.message,
      _this.kind,
      _this.retryable,
      _this.cause,
      _this.operationId,
      const DeepCollectionEquality().hash(_this.fieldErrors),
    );
  }

  @override
  String toString() {
    final _this = this as AppError;
    return 'AppError(code: ${_this.code}, message: ${_this.message}, kind: ${_this.kind}, retryable: ${_this.retryable}, cause: ${_this.cause}, operationId: ${_this.operationId}, fieldErrors: ${_this.fieldErrors})';
  }
}

/// @nodoc
abstract mixin class $AppErrorCopyWith<$Res> {
  factory $AppErrorCopyWith(AppError value, $Res Function(AppError) _then) =
      _$AppErrorCopyWithImpl;
  @useResult
  $Res call({
    String code,
    String message,
    AppErrorKind kind,
    bool retryable,
    String? cause,
    String? operationId,
    Map<String, String> fieldErrors,
  });
}

/// @nodoc
class _$AppErrorCopyWithImpl<$Res> implements $AppErrorCopyWith<$Res> {
  _$AppErrorCopyWithImpl(this._self, this._then);

  final AppError _self;
  final $Res Function(AppError) _then;

  /// Create a copy of AppError
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? code = null,
    Object? message = null,
    Object? kind = null,
    Object? retryable = null,
    Object? cause = freezed,
    Object? operationId = freezed,
    Object? fieldErrors = null,
  }) {
    return _then(
      AppError(
        code: null == code
            ? _self.code
            : code // ignore: cast_nullable_to_non_nullable
                  as String,
        message: null == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as AppErrorKind,
        retryable: null == retryable
            ? _self.retryable
            : retryable // ignore: cast_nullable_to_non_nullable
                  as bool,
        cause: freezed == cause
            ? _self.cause
            : cause // ignore: cast_nullable_to_non_nullable
                  as String?,
        operationId: freezed == operationId
            ? _self.operationId
            : operationId // ignore: cast_nullable_to_non_nullable
                  as String?,
        fieldErrors: null == fieldErrors
            ? _self.fieldErrors
            : fieldErrors // ignore: cast_nullable_to_non_nullable
                  as Map<String, String>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AppError].
extension AppErrorPatterns on AppError {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_AppError value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AppError() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(
    TResult Function(_AppError value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AppError():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(
    TResult? Function(_AppError value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AppError() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
      String code,
      String message,
      AppErrorKind kind,
      bool retryable,
      String? cause,
      String? operationId,
      Map<String, String> fieldErrors,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AppError() when $default != null:
        return $default(
          _that.code,
          _that.message,
          _that.kind,
          _that.retryable,
          _that.cause,
          _that.operationId,
          _that.fieldErrors,
        );
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(
      String code,
      String message,
      AppErrorKind kind,
      bool retryable,
      String? cause,
      String? operationId,
      Map<String, String> fieldErrors,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AppError():
        return $default(
          _that.code,
          _that.message,
          _that.kind,
          _that.retryable,
          _that.cause,
          _that.operationId,
          _that.fieldErrors,
        );
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
      String code,
      String message,
      AppErrorKind kind,
      bool retryable,
      String? cause,
      String? operationId,
      Map<String, String> fieldErrors,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AppError() when $default != null:
        return $default(
          _that.code,
          _that.message,
          _that.kind,
          _that.retryable,
          _that.cause,
          _that.operationId,
          _that.fieldErrors,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _AppError implements AppError {
  const _AppError({
    required this.code,
    required this.message,
    required this.kind,
    required this.retryable,
    this.cause,
    this.operationId,
    Map<String, String> fieldErrors = const <String, String>{},
  }) : _fieldErrors = fieldErrors;

  @override
  final String code;
  @override
  final String message;
  @override
  final AppErrorKind kind;
  @override
  final bool retryable;
  @override
  final String? cause;
  @override
  final String? operationId;
  final Map<String, String> _fieldErrors;
  @override
  @JsonKey()
  Map<String, String> get fieldErrors {
    if (_fieldErrors is EqualUnmodifiableMapView) return _fieldErrors;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableMapView(_fieldErrors);
  }

  /// Create a copy of AppError
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AppErrorCopyWith<_AppError> get copyWith =>
      __$AppErrorCopyWithImpl<_AppError>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AppError &&
            (identical(other.code, code) || other.code == code) &&
            (identical(other.message, message) || other.message == message) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.retryable, retryable) ||
                other.retryable == retryable) &&
            (identical(other.cause, cause) || other.cause == cause) &&
            (identical(other.operationId, operationId) ||
                other.operationId == operationId) &&
            const DeepCollectionEquality().equals(
              other.fieldErrors,
              _fieldErrors,
            ));
  }

  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      code,
      message,
      kind,
      retryable,
      cause,
      operationId,
      const DeepCollectionEquality().hash(_fieldErrors),
    );
  }

  @override
  String toString() {
    return 'AppError(code: $code, message: $message, kind: $kind, retryable: $retryable, cause: $cause, operationId: $operationId, fieldErrors: $fieldErrors)';
  }
}

/// @nodoc
abstract mixin class _$AppErrorCopyWith<$Res>
    implements $AppErrorCopyWith<$Res> {
  factory _$AppErrorCopyWith(_AppError value, $Res Function(_AppError) _then) =
      __$AppErrorCopyWithImpl;
  @override
  @useResult
  $Res call({
    String code,
    String message,
    AppErrorKind kind,
    bool retryable,
    String? cause,
    String? operationId,
    Map<String, String> fieldErrors,
  });
}

/// @nodoc
class __$AppErrorCopyWithImpl<$Res> implements _$AppErrorCopyWith<$Res> {
  __$AppErrorCopyWithImpl(this._self, this._then);

  final _AppError _self;
  final $Res Function(_AppError) _then;

  /// Create a copy of AppError
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? code = null,
    Object? message = null,
    Object? kind = null,
    Object? retryable = null,
    Object? cause = freezed,
    Object? operationId = freezed,
    Object? fieldErrors = null,
  }) {
    return _then(
      _AppError(
        code: null == code
            ? _self.code
            : code // ignore: cast_nullable_to_non_nullable
                  as String,
        message: null == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as AppErrorKind,
        retryable: null == retryable
            ? _self.retryable
            : retryable // ignore: cast_nullable_to_non_nullable
                  as bool,
        cause: freezed == cause
            ? _self.cause
            : cause // ignore: cast_nullable_to_non_nullable
                  as String?,
        operationId: freezed == operationId
            ? _self.operationId
            : operationId // ignore: cast_nullable_to_non_nullable
                  as String?,
        fieldErrors: null == fieldErrors
            ? _self._fieldErrors
            : fieldErrors // ignore: cast_nullable_to_non_nullable
                  as Map<String, String>,
      ),
    );
  }
}

/// @nodoc
mixin _$FeatureAvailability {
  AvailabilityStatus get status;
  AvailabilityDependency get dependency;
  String get message;
  String? get reasonCode;
  String? get requiredPermission;
  bool get requiredLogin;
  RecoveryAction? get recoveryAction;

  /// Create a copy of FeatureAvailability
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $FeatureAvailabilityCopyWith<FeatureAvailability> get copyWith =>
      _$FeatureAvailabilityCopyWithImpl<FeatureAvailability>(
        this as FeatureAvailability,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    final _this = this as FeatureAvailability;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is FeatureAvailability &&
            (identical(other.status, _this.status) ||
                other.status == _this.status) &&
            (identical(other.dependency, _this.dependency) ||
                other.dependency == _this.dependency) &&
            (identical(other.message, _this.message) ||
                other.message == _this.message) &&
            (identical(other.reasonCode, _this.reasonCode) ||
                other.reasonCode == _this.reasonCode) &&
            (identical(other.requiredPermission, _this.requiredPermission) ||
                other.requiredPermission == _this.requiredPermission) &&
            (identical(other.requiredLogin, _this.requiredLogin) ||
                other.requiredLogin == _this.requiredLogin) &&
            (identical(other.recoveryAction, _this.recoveryAction) ||
                other.recoveryAction == _this.recoveryAction));
  }

  @override
  int get hashCode {
    final _this = this as FeatureAvailability;
    return Object.hash(
      runtimeType,
      _this.status,
      _this.dependency,
      _this.message,
      _this.reasonCode,
      _this.requiredPermission,
      _this.requiredLogin,
      _this.recoveryAction,
    );
  }

  @override
  String toString() {
    final _this = this as FeatureAvailability;
    return 'FeatureAvailability(status: ${_this.status}, dependency: ${_this.dependency}, message: ${_this.message}, reasonCode: ${_this.reasonCode}, requiredPermission: ${_this.requiredPermission}, requiredLogin: ${_this.requiredLogin}, recoveryAction: ${_this.recoveryAction})';
  }
}

/// @nodoc
abstract mixin class $FeatureAvailabilityCopyWith<$Res> {
  factory $FeatureAvailabilityCopyWith(
    FeatureAvailability value,
    $Res Function(FeatureAvailability) _then,
  ) = _$FeatureAvailabilityCopyWithImpl;
  @useResult
  $Res call({
    AvailabilityStatus status,
    AvailabilityDependency dependency,
    String message,
    String? reasonCode,
    String? requiredPermission,
    bool requiredLogin,
    RecoveryAction? recoveryAction,
  });
}

/// @nodoc
class _$FeatureAvailabilityCopyWithImpl<$Res>
    implements $FeatureAvailabilityCopyWith<$Res> {
  _$FeatureAvailabilityCopyWithImpl(this._self, this._then);

  final FeatureAvailability _self;
  final $Res Function(FeatureAvailability) _then;

  /// Create a copy of FeatureAvailability
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? status = null,
    Object? dependency = null,
    Object? message = null,
    Object? reasonCode = freezed,
    Object? requiredPermission = freezed,
    Object? requiredLogin = null,
    Object? recoveryAction = freezed,
  }) {
    return _then(
      FeatureAvailability(
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as AvailabilityStatus,
        dependency: null == dependency
            ? _self.dependency
            : dependency // ignore: cast_nullable_to_non_nullable
                  as AvailabilityDependency,
        message: null == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String,
        reasonCode: freezed == reasonCode
            ? _self.reasonCode
            : reasonCode // ignore: cast_nullable_to_non_nullable
                  as String?,
        requiredPermission: freezed == requiredPermission
            ? _self.requiredPermission
            : requiredPermission // ignore: cast_nullable_to_non_nullable
                  as String?,
        requiredLogin: null == requiredLogin
            ? _self.requiredLogin
            : requiredLogin // ignore: cast_nullable_to_non_nullable
                  as bool,
        recoveryAction: freezed == recoveryAction
            ? _self.recoveryAction
            : recoveryAction // ignore: cast_nullable_to_non_nullable
                  as RecoveryAction?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [FeatureAvailability].
extension FeatureAvailabilityPatterns on FeatureAvailability {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_FeatureAvailability value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _FeatureAvailability() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(
    TResult Function(_FeatureAvailability value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FeatureAvailability():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(
    TResult? Function(_FeatureAvailability value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FeatureAvailability() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
      AvailabilityStatus status,
      AvailabilityDependency dependency,
      String message,
      String? reasonCode,
      String? requiredPermission,
      bool requiredLogin,
      RecoveryAction? recoveryAction,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _FeatureAvailability() when $default != null:
        return $default(
          _that.status,
          _that.dependency,
          _that.message,
          _that.reasonCode,
          _that.requiredPermission,
          _that.requiredLogin,
          _that.recoveryAction,
        );
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(
      AvailabilityStatus status,
      AvailabilityDependency dependency,
      String message,
      String? reasonCode,
      String? requiredPermission,
      bool requiredLogin,
      RecoveryAction? recoveryAction,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FeatureAvailability():
        return $default(
          _that.status,
          _that.dependency,
          _that.message,
          _that.reasonCode,
          _that.requiredPermission,
          _that.requiredLogin,
          _that.recoveryAction,
        );
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
      AvailabilityStatus status,
      AvailabilityDependency dependency,
      String message,
      String? reasonCode,
      String? requiredPermission,
      bool requiredLogin,
      RecoveryAction? recoveryAction,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FeatureAvailability() when $default != null:
        return $default(
          _that.status,
          _that.dependency,
          _that.message,
          _that.reasonCode,
          _that.requiredPermission,
          _that.requiredLogin,
          _that.recoveryAction,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _FeatureAvailability implements FeatureAvailability {
  const _FeatureAvailability({
    required this.status,
    required this.dependency,
    required this.message,
    this.reasonCode,
    this.requiredPermission,
    this.requiredLogin = false,
    this.recoveryAction,
  });

  @override
  final AvailabilityStatus status;
  @override
  final AvailabilityDependency dependency;
  @override
  final String message;
  @override
  final String? reasonCode;
  @override
  final String? requiredPermission;
  @override
  @JsonKey()
  final bool requiredLogin;
  @override
  final RecoveryAction? recoveryAction;

  /// Create a copy of FeatureAvailability
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$FeatureAvailabilityCopyWith<_FeatureAvailability> get copyWith =>
      __$FeatureAvailabilityCopyWithImpl<_FeatureAvailability>(
        this,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _FeatureAvailability &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.dependency, dependency) ||
                other.dependency == dependency) &&
            (identical(other.message, message) || other.message == message) &&
            (identical(other.reasonCode, reasonCode) ||
                other.reasonCode == reasonCode) &&
            (identical(other.requiredPermission, requiredPermission) ||
                other.requiredPermission == requiredPermission) &&
            (identical(other.requiredLogin, requiredLogin) ||
                other.requiredLogin == requiredLogin) &&
            (identical(other.recoveryAction, recoveryAction) ||
                other.recoveryAction == recoveryAction));
  }

  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      status,
      dependency,
      message,
      reasonCode,
      requiredPermission,
      requiredLogin,
      recoveryAction,
    );
  }

  @override
  String toString() {
    return 'FeatureAvailability(status: $status, dependency: $dependency, message: $message, reasonCode: $reasonCode, requiredPermission: $requiredPermission, requiredLogin: $requiredLogin, recoveryAction: $recoveryAction)';
  }
}

/// @nodoc
abstract mixin class _$FeatureAvailabilityCopyWith<$Res>
    implements $FeatureAvailabilityCopyWith<$Res> {
  factory _$FeatureAvailabilityCopyWith(
    _FeatureAvailability value,
    $Res Function(_FeatureAvailability) _then,
  ) = __$FeatureAvailabilityCopyWithImpl;
  @override
  @useResult
  $Res call({
    AvailabilityStatus status,
    AvailabilityDependency dependency,
    String message,
    String? reasonCode,
    String? requiredPermission,
    bool requiredLogin,
    RecoveryAction? recoveryAction,
  });
}

/// @nodoc
class __$FeatureAvailabilityCopyWithImpl<$Res>
    implements _$FeatureAvailabilityCopyWith<$Res> {
  __$FeatureAvailabilityCopyWithImpl(this._self, this._then);

  final _FeatureAvailability _self;
  final $Res Function(_FeatureAvailability) _then;

  /// Create a copy of FeatureAvailability
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? status = null,
    Object? dependency = null,
    Object? message = null,
    Object? reasonCode = freezed,
    Object? requiredPermission = freezed,
    Object? requiredLogin = null,
    Object? recoveryAction = freezed,
  }) {
    return _then(
      _FeatureAvailability(
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as AvailabilityStatus,
        dependency: null == dependency
            ? _self.dependency
            : dependency // ignore: cast_nullable_to_non_nullable
                  as AvailabilityDependency,
        message: null == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String,
        reasonCode: freezed == reasonCode
            ? _self.reasonCode
            : reasonCode // ignore: cast_nullable_to_non_nullable
                  as String?,
        requiredPermission: freezed == requiredPermission
            ? _self.requiredPermission
            : requiredPermission // ignore: cast_nullable_to_non_nullable
                  as String?,
        requiredLogin: null == requiredLogin
            ? _self.requiredLogin
            : requiredLogin // ignore: cast_nullable_to_non_nullable
                  as bool,
        recoveryAction: freezed == recoveryAction
            ? _self.recoveryAction
            : recoveryAction // ignore: cast_nullable_to_non_nullable
                  as RecoveryAction?,
      ),
    );
  }
}
