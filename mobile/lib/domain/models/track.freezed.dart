// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'track.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ArtistRef {
  String get name;
  SourceCode? get sourceCode;
  String? get remoteId;

  /// Create a copy of ArtistRef
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ArtistRefCopyWith<ArtistRef> get copyWith =>
      _$ArtistRefCopyWithImpl<ArtistRef>(this as ArtistRef, _$identity);

  @override
  bool operator ==(Object other) {
    final _this = this as ArtistRef;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ArtistRef &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.sourceCode, _this.sourceCode) ||
                other.sourceCode == _this.sourceCode) &&
            (identical(other.remoteId, _this.remoteId) ||
                other.remoteId == _this.remoteId));
  }

  @override
  int get hashCode {
    final _this = this as ArtistRef;
    return Object.hash(
      runtimeType,
      _this.name,
      _this.sourceCode,
      _this.remoteId,
    );
  }

  @override
  String toString() {
    final _this = this as ArtistRef;
    return 'ArtistRef(name: ${_this.name}, sourceCode: ${_this.sourceCode}, remoteId: ${_this.remoteId})';
  }
}

/// @nodoc
abstract mixin class $ArtistRefCopyWith<$Res> {
  factory $ArtistRefCopyWith(ArtistRef value, $Res Function(ArtistRef) _then) =
      _$ArtistRefCopyWithImpl;
  @useResult
  $Res call({String name, SourceCode? sourceCode, String? remoteId});
}

/// @nodoc
class _$ArtistRefCopyWithImpl<$Res> implements $ArtistRefCopyWith<$Res> {
  _$ArtistRefCopyWithImpl(this._self, this._then);

  final ArtistRef _self;
  final $Res Function(ArtistRef) _then;

  /// Create a copy of ArtistRef
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? name = null,
    Object? sourceCode = freezed,
    Object? remoteId = freezed,
  }) {
    return _then(
      ArtistRef(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        sourceCode: freezed == sourceCode
            ? _self.sourceCode
            : sourceCode // ignore: cast_nullable_to_non_nullable
                  as SourceCode?,
        remoteId: freezed == remoteId
            ? _self.remoteId
            : remoteId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ArtistRef].
extension ArtistRefPatterns on ArtistRef {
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
    TResult Function(_ArtistRef value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ArtistRef() when $default != null:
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
    TResult Function(_ArtistRef value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ArtistRef():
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
    TResult? Function(_ArtistRef value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ArtistRef() when $default != null:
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
    TResult Function(String name, SourceCode? sourceCode, String? remoteId)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ArtistRef() when $default != null:
        return $default(_that.name, _that.sourceCode, _that.remoteId);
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
    TResult Function(String name, SourceCode? sourceCode, String? remoteId)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ArtistRef():
        return $default(_that.name, _that.sourceCode, _that.remoteId);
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
    TResult? Function(String name, SourceCode? sourceCode, String? remoteId)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ArtistRef() when $default != null:
        return $default(_that.name, _that.sourceCode, _that.remoteId);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _ArtistRef implements ArtistRef {
  const _ArtistRef({required this.name, this.sourceCode, this.remoteId});

  @override
  final String name;
  @override
  final SourceCode? sourceCode;
  @override
  final String? remoteId;

  /// Create a copy of ArtistRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ArtistRefCopyWith<_ArtistRef> get copyWith =>
      __$ArtistRefCopyWithImpl<_ArtistRef>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ArtistRef &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.sourceCode, sourceCode) ||
                other.sourceCode == sourceCode) &&
            (identical(other.remoteId, remoteId) ||
                other.remoteId == remoteId));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, name, sourceCode, remoteId);
  }

  @override
  String toString() {
    return 'ArtistRef(name: $name, sourceCode: $sourceCode, remoteId: $remoteId)';
  }
}

/// @nodoc
abstract mixin class _$ArtistRefCopyWith<$Res>
    implements $ArtistRefCopyWith<$Res> {
  factory _$ArtistRefCopyWith(
    _ArtistRef value,
    $Res Function(_ArtistRef) _then,
  ) = __$ArtistRefCopyWithImpl;
  @override
  @useResult
  $Res call({String name, SourceCode? sourceCode, String? remoteId});
}

/// @nodoc
class __$ArtistRefCopyWithImpl<$Res> implements _$ArtistRefCopyWith<$Res> {
  __$ArtistRefCopyWithImpl(this._self, this._then);

  final _ArtistRef _self;
  final $Res Function(_ArtistRef) _then;

  /// Create a copy of ArtistRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? name = null,
    Object? sourceCode = freezed,
    Object? remoteId = freezed,
  }) {
    return _then(
      _ArtistRef(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        sourceCode: freezed == sourceCode
            ? _self.sourceCode
            : sourceCode // ignore: cast_nullable_to_non_nullable
                  as SourceCode?,
        remoteId: freezed == remoteId
            ? _self.remoteId
            : remoteId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$AlbumRef {
  String get title;
  SourceCode? get sourceCode;
  String? get remoteId;

  /// Create a copy of AlbumRef
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AlbumRefCopyWith<AlbumRef> get copyWith =>
      _$AlbumRefCopyWithImpl<AlbumRef>(this as AlbumRef, _$identity);

  @override
  bool operator ==(Object other) {
    final _this = this as AlbumRef;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AlbumRef &&
            (identical(other.title, _this.title) ||
                other.title == _this.title) &&
            (identical(other.sourceCode, _this.sourceCode) ||
                other.sourceCode == _this.sourceCode) &&
            (identical(other.remoteId, _this.remoteId) ||
                other.remoteId == _this.remoteId));
  }

  @override
  int get hashCode {
    final _this = this as AlbumRef;
    return Object.hash(
      runtimeType,
      _this.title,
      _this.sourceCode,
      _this.remoteId,
    );
  }

  @override
  String toString() {
    final _this = this as AlbumRef;
    return 'AlbumRef(title: ${_this.title}, sourceCode: ${_this.sourceCode}, remoteId: ${_this.remoteId})';
  }
}

/// @nodoc
abstract mixin class $AlbumRefCopyWith<$Res> {
  factory $AlbumRefCopyWith(AlbumRef value, $Res Function(AlbumRef) _then) =
      _$AlbumRefCopyWithImpl;
  @useResult
  $Res call({String title, SourceCode? sourceCode, String? remoteId});
}

/// @nodoc
class _$AlbumRefCopyWithImpl<$Res> implements $AlbumRefCopyWith<$Res> {
  _$AlbumRefCopyWithImpl(this._self, this._then);

  final AlbumRef _self;
  final $Res Function(AlbumRef) _then;

  /// Create a copy of AlbumRef
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? title = null,
    Object? sourceCode = freezed,
    Object? remoteId = freezed,
  }) {
    return _then(
      AlbumRef(
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        sourceCode: freezed == sourceCode
            ? _self.sourceCode
            : sourceCode // ignore: cast_nullable_to_non_nullable
                  as SourceCode?,
        remoteId: freezed == remoteId
            ? _self.remoteId
            : remoteId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AlbumRef].
extension AlbumRefPatterns on AlbumRef {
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
    TResult Function(_AlbumRef value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AlbumRef() when $default != null:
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
    TResult Function(_AlbumRef value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AlbumRef():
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
    TResult? Function(_AlbumRef value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AlbumRef() when $default != null:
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
    TResult Function(String title, SourceCode? sourceCode, String? remoteId)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AlbumRef() when $default != null:
        return $default(_that.title, _that.sourceCode, _that.remoteId);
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
    TResult Function(String title, SourceCode? sourceCode, String? remoteId)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AlbumRef():
        return $default(_that.title, _that.sourceCode, _that.remoteId);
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
    TResult? Function(String title, SourceCode? sourceCode, String? remoteId)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AlbumRef() when $default != null:
        return $default(_that.title, _that.sourceCode, _that.remoteId);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _AlbumRef implements AlbumRef {
  const _AlbumRef({required this.title, this.sourceCode, this.remoteId});

  @override
  final String title;
  @override
  final SourceCode? sourceCode;
  @override
  final String? remoteId;

  /// Create a copy of AlbumRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AlbumRefCopyWith<_AlbumRef> get copyWith =>
      __$AlbumRefCopyWithImpl<_AlbumRef>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AlbumRef &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.sourceCode, sourceCode) ||
                other.sourceCode == sourceCode) &&
            (identical(other.remoteId, remoteId) ||
                other.remoteId == remoteId));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, title, sourceCode, remoteId);
  }

  @override
  String toString() {
    return 'AlbumRef(title: $title, sourceCode: $sourceCode, remoteId: $remoteId)';
  }
}

/// @nodoc
abstract mixin class _$AlbumRefCopyWith<$Res>
    implements $AlbumRefCopyWith<$Res> {
  factory _$AlbumRefCopyWith(_AlbumRef value, $Res Function(_AlbumRef) _then) =
      __$AlbumRefCopyWithImpl;
  @override
  @useResult
  $Res call({String title, SourceCode? sourceCode, String? remoteId});
}

/// @nodoc
class __$AlbumRefCopyWithImpl<$Res> implements _$AlbumRefCopyWith<$Res> {
  __$AlbumRefCopyWithImpl(this._self, this._then);

  final _AlbumRef _self;
  final $Res Function(_AlbumRef) _then;

  /// Create a copy of AlbumRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? title = null,
    Object? sourceCode = freezed,
    Object? remoteId = freezed,
  }) {
    return _then(
      _AlbumRef(
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        sourceCode: freezed == sourceCode
            ? _self.sourceCode
            : sourceCode // ignore: cast_nullable_to_non_nullable
                  as SourceCode?,
        remoteId: freezed == remoteId
            ? _self.remoteId
            : remoteId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}
