// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'catalog.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Playlist {
  String get id;
  PlaylistKind get kind;
  String get title;
  String? get description;
  Uri? get coverUrl;
  String? get ownerId;
  SourceCode? get sourceCode;
  int get version;
  bool get isPublic;
  DateTime get createdAt;
  DateTime get updatedAt;

  /// Create a copy of Playlist
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PlaylistCopyWith<Playlist> get copyWith =>
      _$PlaylistCopyWithImpl<Playlist>(this as Playlist, _$identity);

  @override
  bool operator ==(Object other) {
    final _this = this as Playlist;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Playlist &&
            (identical(other.id, _this.id) || other.id == _this.id) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.title, _this.title) ||
                other.title == _this.title) &&
            (identical(other.description, _this.description) ||
                other.description == _this.description) &&
            (identical(other.coverUrl, _this.coverUrl) ||
                other.coverUrl == _this.coverUrl) &&
            (identical(other.ownerId, _this.ownerId) ||
                other.ownerId == _this.ownerId) &&
            (identical(other.sourceCode, _this.sourceCode) ||
                other.sourceCode == _this.sourceCode) &&
            (identical(other.version, _this.version) ||
                other.version == _this.version) &&
            (identical(other.isPublic, _this.isPublic) ||
                other.isPublic == _this.isPublic) &&
            (identical(other.createdAt, _this.createdAt) ||
                other.createdAt == _this.createdAt) &&
            (identical(other.updatedAt, _this.updatedAt) ||
                other.updatedAt == _this.updatedAt));
  }

  @override
  int get hashCode {
    final _this = this as Playlist;
    return Object.hash(
      runtimeType,
      _this.id,
      _this.kind,
      _this.title,
      _this.description,
      _this.coverUrl,
      _this.ownerId,
      _this.sourceCode,
      _this.version,
      _this.isPublic,
      _this.createdAt,
      _this.updatedAt,
    );
  }

  @override
  String toString() {
    final _this = this as Playlist;
    return 'Playlist(id: ${_this.id}, kind: ${_this.kind}, title: ${_this.title}, description: ${_this.description}, coverUrl: ${_this.coverUrl}, ownerId: ${_this.ownerId}, sourceCode: ${_this.sourceCode}, version: ${_this.version}, isPublic: ${_this.isPublic}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt})';
  }
}

/// @nodoc
abstract mixin class $PlaylistCopyWith<$Res> {
  factory $PlaylistCopyWith(Playlist value, $Res Function(Playlist) _then) =
      _$PlaylistCopyWithImpl;
  @useResult
  $Res call({
    String id,
    PlaylistKind kind,
    String title,
    String? description,
    Uri? coverUrl,
    String? ownerId,
    SourceCode? sourceCode,
    int version,
    bool isPublic,
    DateTime createdAt,
    DateTime updatedAt,
  });
}

/// @nodoc
class _$PlaylistCopyWithImpl<$Res> implements $PlaylistCopyWith<$Res> {
  _$PlaylistCopyWithImpl(this._self, this._then);

  final Playlist _self;
  final $Res Function(Playlist) _then;

  /// Create a copy of Playlist
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? kind = null,
    Object? title = null,
    Object? description = freezed,
    Object? coverUrl = freezed,
    Object? ownerId = freezed,
    Object? sourceCode = freezed,
    Object? version = null,
    Object? isPublic = null,
    Object? createdAt = null,
    Object? updatedAt = null,
  }) {
    return _then(
      Playlist(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as PlaylistKind,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        description: freezed == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String?,
        coverUrl: freezed == coverUrl
            ? _self.coverUrl
            : coverUrl // ignore: cast_nullable_to_non_nullable
                  as Uri?,
        ownerId: freezed == ownerId
            ? _self.ownerId
            : ownerId // ignore: cast_nullable_to_non_nullable
                  as String?,
        sourceCode: freezed == sourceCode
            ? _self.sourceCode
            : sourceCode // ignore: cast_nullable_to_non_nullable
                  as SourceCode?,
        version: null == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as int,
        isPublic: null == isPublic
            ? _self.isPublic
            : isPublic // ignore: cast_nullable_to_non_nullable
                  as bool,
        createdAt: null == createdAt
            ? _self.createdAt
            : createdAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        updatedAt: null == updatedAt
            ? _self.updatedAt
            : updatedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Playlist].
extension PlaylistPatterns on Playlist {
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
    TResult Function(_Playlist value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Playlist() when $default != null:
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
    TResult Function(_Playlist value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Playlist():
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
    TResult? Function(_Playlist value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Playlist() when $default != null:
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
      String id,
      PlaylistKind kind,
      String title,
      String? description,
      Uri? coverUrl,
      String? ownerId,
      SourceCode? sourceCode,
      int version,
      bool isPublic,
      DateTime createdAt,
      DateTime updatedAt,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Playlist() when $default != null:
        return $default(
          _that.id,
          _that.kind,
          _that.title,
          _that.description,
          _that.coverUrl,
          _that.ownerId,
          _that.sourceCode,
          _that.version,
          _that.isPublic,
          _that.createdAt,
          _that.updatedAt,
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
      String id,
      PlaylistKind kind,
      String title,
      String? description,
      Uri? coverUrl,
      String? ownerId,
      SourceCode? sourceCode,
      int version,
      bool isPublic,
      DateTime createdAt,
      DateTime updatedAt,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Playlist():
        return $default(
          _that.id,
          _that.kind,
          _that.title,
          _that.description,
          _that.coverUrl,
          _that.ownerId,
          _that.sourceCode,
          _that.version,
          _that.isPublic,
          _that.createdAt,
          _that.updatedAt,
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
      String id,
      PlaylistKind kind,
      String title,
      String? description,
      Uri? coverUrl,
      String? ownerId,
      SourceCode? sourceCode,
      int version,
      bool isPublic,
      DateTime createdAt,
      DateTime updatedAt,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Playlist() when $default != null:
        return $default(
          _that.id,
          _that.kind,
          _that.title,
          _that.description,
          _that.coverUrl,
          _that.ownerId,
          _that.sourceCode,
          _that.version,
          _that.isPublic,
          _that.createdAt,
          _that.updatedAt,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _Playlist implements Playlist {
  const _Playlist({
    required this.id,
    required this.kind,
    required this.title,
    this.description,
    this.coverUrl,
    this.ownerId,
    this.sourceCode,
    this.version = 1,
    this.isPublic = false,
    required this.createdAt,
    required this.updatedAt,
  });

  @override
  final String id;
  @override
  final PlaylistKind kind;
  @override
  final String title;
  @override
  final String? description;
  @override
  final Uri? coverUrl;
  @override
  final String? ownerId;
  @override
  final SourceCode? sourceCode;
  @override
  @JsonKey()
  final int version;
  @override
  @JsonKey()
  final bool isPublic;
  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;

  /// Create a copy of Playlist
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PlaylistCopyWith<_Playlist> get copyWith =>
      __$PlaylistCopyWithImpl<_Playlist>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Playlist &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.description, description) ||
                other.description == description) &&
            (identical(other.coverUrl, coverUrl) ||
                other.coverUrl == coverUrl) &&
            (identical(other.ownerId, ownerId) || other.ownerId == ownerId) &&
            (identical(other.sourceCode, sourceCode) ||
                other.sourceCode == sourceCode) &&
            (identical(other.version, version) || other.version == version) &&
            (identical(other.isPublic, isPublic) ||
                other.isPublic == isPublic) &&
            (identical(other.createdAt, createdAt) ||
                other.createdAt == createdAt) &&
            (identical(other.updatedAt, updatedAt) ||
                other.updatedAt == updatedAt));
  }

  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      id,
      kind,
      title,
      description,
      coverUrl,
      ownerId,
      sourceCode,
      version,
      isPublic,
      createdAt,
      updatedAt,
    );
  }

  @override
  String toString() {
    return 'Playlist(id: $id, kind: $kind, title: $title, description: $description, coverUrl: $coverUrl, ownerId: $ownerId, sourceCode: $sourceCode, version: $version, isPublic: $isPublic, createdAt: $createdAt, updatedAt: $updatedAt)';
  }
}

/// @nodoc
abstract mixin class _$PlaylistCopyWith<$Res>
    implements $PlaylistCopyWith<$Res> {
  factory _$PlaylistCopyWith(_Playlist value, $Res Function(_Playlist) _then) =
      __$PlaylistCopyWithImpl;
  @override
  @useResult
  $Res call({
    String id,
    PlaylistKind kind,
    String title,
    String? description,
    Uri? coverUrl,
    String? ownerId,
    SourceCode? sourceCode,
    int version,
    bool isPublic,
    DateTime createdAt,
    DateTime updatedAt,
  });
}

/// @nodoc
class __$PlaylistCopyWithImpl<$Res> implements _$PlaylistCopyWith<$Res> {
  __$PlaylistCopyWithImpl(this._self, this._then);

  final _Playlist _self;
  final $Res Function(_Playlist) _then;

  /// Create a copy of Playlist
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? id = null,
    Object? kind = null,
    Object? title = null,
    Object? description = freezed,
    Object? coverUrl = freezed,
    Object? ownerId = freezed,
    Object? sourceCode = freezed,
    Object? version = null,
    Object? isPublic = null,
    Object? createdAt = null,
    Object? updatedAt = null,
  }) {
    return _then(
      _Playlist(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as PlaylistKind,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        description: freezed == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String?,
        coverUrl: freezed == coverUrl
            ? _self.coverUrl
            : coverUrl // ignore: cast_nullable_to_non_nullable
                  as Uri?,
        ownerId: freezed == ownerId
            ? _self.ownerId
            : ownerId // ignore: cast_nullable_to_non_nullable
                  as String?,
        sourceCode: freezed == sourceCode
            ? _self.sourceCode
            : sourceCode // ignore: cast_nullable_to_non_nullable
                  as SourceCode?,
        version: null == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as int,
        isPublic: null == isPublic
            ? _self.isPublic
            : isPublic // ignore: cast_nullable_to_non_nullable
                  as bool,
        createdAt: null == createdAt
            ? _self.createdAt
            : createdAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        updatedAt: null == updatedAt
            ? _self.updatedAt
            : updatedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// @nodoc
mixin _$PageInfo {
  int get page;
  int get pageSize;
  int? get total;
  bool get hasMore;
  String? get nextCursor;
  String? get providerPageFingerprint;
  int? get providerRawCount;

  /// Create a copy of PageInfo
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PageInfoCopyWith<PageInfo> get copyWith =>
      _$PageInfoCopyWithImpl<PageInfo>(this as PageInfo, _$identity);

  @override
  bool operator ==(Object other) {
    final _this = this as PageInfo;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PageInfo &&
            (identical(other.page, _this.page) || other.page == _this.page) &&
            (identical(other.pageSize, _this.pageSize) ||
                other.pageSize == _this.pageSize) &&
            (identical(other.total, _this.total) ||
                other.total == _this.total) &&
            (identical(other.hasMore, _this.hasMore) ||
                other.hasMore == _this.hasMore) &&
            (identical(other.nextCursor, _this.nextCursor) ||
                other.nextCursor == _this.nextCursor) &&
            (identical(
                  other.providerPageFingerprint,
                  _this.providerPageFingerprint,
                ) ||
                other.providerPageFingerprint ==
                    _this.providerPageFingerprint) &&
            (identical(other.providerRawCount, _this.providerRawCount) ||
                other.providerRawCount == _this.providerRawCount));
  }

  @override
  int get hashCode {
    final _this = this as PageInfo;
    return Object.hash(
      runtimeType,
      _this.page,
      _this.pageSize,
      _this.total,
      _this.hasMore,
      _this.nextCursor,
      _this.providerPageFingerprint,
      _this.providerRawCount,
    );
  }

  @override
  String toString() {
    final _this = this as PageInfo;
    return 'PageInfo(page: ${_this.page}, pageSize: ${_this.pageSize}, total: ${_this.total}, hasMore: ${_this.hasMore}, nextCursor: ${_this.nextCursor}, providerPageFingerprint: ${_this.providerPageFingerprint}, providerRawCount: ${_this.providerRawCount})';
  }
}

/// @nodoc
abstract mixin class $PageInfoCopyWith<$Res> {
  factory $PageInfoCopyWith(PageInfo value, $Res Function(PageInfo) _then) =
      _$PageInfoCopyWithImpl;
  @useResult
  $Res call({
    int page,
    int pageSize,
    int? total,
    bool hasMore,
    String? nextCursor,
    String? providerPageFingerprint,
    int? providerRawCount,
  });
}

/// @nodoc
class _$PageInfoCopyWithImpl<$Res> implements $PageInfoCopyWith<$Res> {
  _$PageInfoCopyWithImpl(this._self, this._then);

  final PageInfo _self;
  final $Res Function(PageInfo) _then;

  /// Create a copy of PageInfo
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? page = null,
    Object? pageSize = null,
    Object? total = freezed,
    Object? hasMore = null,
    Object? nextCursor = freezed,
    Object? providerPageFingerprint = freezed,
    Object? providerRawCount = freezed,
  }) {
    return _then(
      PageInfo(
        page: null == page
            ? _self.page
            : page // ignore: cast_nullable_to_non_nullable
                  as int,
        pageSize: null == pageSize
            ? _self.pageSize
            : pageSize // ignore: cast_nullable_to_non_nullable
                  as int,
        total: freezed == total
            ? _self.total
            : total // ignore: cast_nullable_to_non_nullable
                  as int?,
        hasMore: null == hasMore
            ? _self.hasMore
            : hasMore // ignore: cast_nullable_to_non_nullable
                  as bool,
        nextCursor: freezed == nextCursor
            ? _self.nextCursor
            : nextCursor // ignore: cast_nullable_to_non_nullable
                  as String?,
        providerPageFingerprint: freezed == providerPageFingerprint
            ? _self.providerPageFingerprint
            : providerPageFingerprint // ignore: cast_nullable_to_non_nullable
                  as String?,
        providerRawCount: freezed == providerRawCount
            ? _self.providerRawCount
            : providerRawCount // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PageInfo].
extension PageInfoPatterns on PageInfo {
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
    TResult Function(_PageInfo value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PageInfo() when $default != null:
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
    TResult Function(_PageInfo value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PageInfo():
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
    TResult? Function(_PageInfo value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PageInfo() when $default != null:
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
      int page,
      int pageSize,
      int? total,
      bool hasMore,
      String? nextCursor,
      String? providerPageFingerprint,
      int? providerRawCount,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PageInfo() when $default != null:
        return $default(
          _that.page,
          _that.pageSize,
          _that.total,
          _that.hasMore,
          _that.nextCursor,
          _that.providerPageFingerprint,
          _that.providerRawCount,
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
      int page,
      int pageSize,
      int? total,
      bool hasMore,
      String? nextCursor,
      String? providerPageFingerprint,
      int? providerRawCount,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PageInfo():
        return $default(
          _that.page,
          _that.pageSize,
          _that.total,
          _that.hasMore,
          _that.nextCursor,
          _that.providerPageFingerprint,
          _that.providerRawCount,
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
      int page,
      int pageSize,
      int? total,
      bool hasMore,
      String? nextCursor,
      String? providerPageFingerprint,
      int? providerRawCount,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PageInfo() when $default != null:
        return $default(
          _that.page,
          _that.pageSize,
          _that.total,
          _that.hasMore,
          _that.nextCursor,
          _that.providerPageFingerprint,
          _that.providerRawCount,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _PageInfo implements PageInfo {
  const _PageInfo({
    required this.page,
    required this.pageSize,
    this.total,
    required this.hasMore,
    this.nextCursor,
    this.providerPageFingerprint,
    this.providerRawCount,
  });

  @override
  final int page;
  @override
  final int pageSize;
  @override
  final int? total;
  @override
  final bool hasMore;
  @override
  final String? nextCursor;
  @override
  final String? providerPageFingerprint;
  @override
  final int? providerRawCount;

  /// Create a copy of PageInfo
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PageInfoCopyWith<_PageInfo> get copyWith =>
      __$PageInfoCopyWithImpl<_PageInfo>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PageInfo &&
            (identical(other.page, page) || other.page == page) &&
            (identical(other.pageSize, pageSize) ||
                other.pageSize == pageSize) &&
            (identical(other.total, total) || other.total == total) &&
            (identical(other.hasMore, hasMore) || other.hasMore == hasMore) &&
            (identical(other.nextCursor, nextCursor) ||
                other.nextCursor == nextCursor) &&
            (identical(
                  other.providerPageFingerprint,
                  providerPageFingerprint,
                ) ||
                other.providerPageFingerprint == providerPageFingerprint) &&
            (identical(other.providerRawCount, providerRawCount) ||
                other.providerRawCount == providerRawCount));
  }

  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      page,
      pageSize,
      total,
      hasMore,
      nextCursor,
      providerPageFingerprint,
      providerRawCount,
    );
  }

  @override
  String toString() {
    return 'PageInfo(page: $page, pageSize: $pageSize, total: $total, hasMore: $hasMore, nextCursor: $nextCursor, providerPageFingerprint: $providerPageFingerprint, providerRawCount: $providerRawCount)';
  }
}

/// @nodoc
abstract mixin class _$PageInfoCopyWith<$Res>
    implements $PageInfoCopyWith<$Res> {
  factory _$PageInfoCopyWith(_PageInfo value, $Res Function(_PageInfo) _then) =
      __$PageInfoCopyWithImpl;
  @override
  @useResult
  $Res call({
    int page,
    int pageSize,
    int? total,
    bool hasMore,
    String? nextCursor,
    String? providerPageFingerprint,
    int? providerRawCount,
  });
}

/// @nodoc
class __$PageInfoCopyWithImpl<$Res> implements _$PageInfoCopyWith<$Res> {
  __$PageInfoCopyWithImpl(this._self, this._then);

  final _PageInfo _self;
  final $Res Function(_PageInfo) _then;

  /// Create a copy of PageInfo
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? page = null,
    Object? pageSize = null,
    Object? total = freezed,
    Object? hasMore = null,
    Object? nextCursor = freezed,
    Object? providerPageFingerprint = freezed,
    Object? providerRawCount = freezed,
  }) {
    return _then(
      _PageInfo(
        page: null == page
            ? _self.page
            : page // ignore: cast_nullable_to_non_nullable
                  as int,
        pageSize: null == pageSize
            ? _self.pageSize
            : pageSize // ignore: cast_nullable_to_non_nullable
                  as int,
        total: freezed == total
            ? _self.total
            : total // ignore: cast_nullable_to_non_nullable
                  as int?,
        hasMore: null == hasMore
            ? _self.hasMore
            : hasMore // ignore: cast_nullable_to_non_nullable
                  as bool,
        nextCursor: freezed == nextCursor
            ? _self.nextCursor
            : nextCursor // ignore: cast_nullable_to_non_nullable
                  as String?,
        providerPageFingerprint: freezed == providerPageFingerprint
            ? _self.providerPageFingerprint
            : providerPageFingerprint // ignore: cast_nullable_to_non_nullable
                  as String?,
        providerRawCount: freezed == providerRawCount
            ? _self.providerRawCount
            : providerRawCount // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// @nodoc
mixin _$CatalogListRequest {
  SourceCode get source;
  PageRequest get page;
  String? get category;
  CatalogSort get sort;

  /// Create a copy of CatalogListRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CatalogListRequestCopyWith<CatalogListRequest> get copyWith =>
      _$CatalogListRequestCopyWithImpl<CatalogListRequest>(
        this as CatalogListRequest,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    final _this = this as CatalogListRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CatalogListRequest &&
            (identical(other.source, _this.source) ||
                other.source == _this.source) &&
            (identical(other.page, _this.page) || other.page == _this.page) &&
            (identical(other.category, _this.category) ||
                other.category == _this.category) &&
            (identical(other.sort, _this.sort) || other.sort == _this.sort));
  }

  @override
  int get hashCode {
    final _this = this as CatalogListRequest;
    return Object.hash(
      runtimeType,
      _this.source,
      _this.page,
      _this.category,
      _this.sort,
    );
  }

  @override
  String toString() {
    final _this = this as CatalogListRequest;
    return 'CatalogListRequest(source: ${_this.source}, page: ${_this.page}, category: ${_this.category}, sort: ${_this.sort})';
  }
}

/// @nodoc
abstract mixin class $CatalogListRequestCopyWith<$Res> {
  factory $CatalogListRequestCopyWith(
    CatalogListRequest value,
    $Res Function(CatalogListRequest) _then,
  ) = _$CatalogListRequestCopyWithImpl;
  @useResult
  $Res call({
    SourceCode source,
    PageRequest page,
    String? category,
    CatalogSort sort,
  });
}

/// @nodoc
class _$CatalogListRequestCopyWithImpl<$Res>
    implements $CatalogListRequestCopyWith<$Res> {
  _$CatalogListRequestCopyWithImpl(this._self, this._then);

  final CatalogListRequest _self;
  final $Res Function(CatalogListRequest) _then;

  /// Create a copy of CatalogListRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? source = null,
    Object? page = null,
    Object? category = freezed,
    Object? sort = null,
  }) {
    return _then(
      CatalogListRequest(
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        page: null == page
            ? _self.page
            : page // ignore: cast_nullable_to_non_nullable
                  as PageRequest,
        category: freezed == category
            ? _self.category
            : category // ignore: cast_nullable_to_non_nullable
                  as String?,
        sort: null == sort
            ? _self.sort
            : sort // ignore: cast_nullable_to_non_nullable
                  as CatalogSort,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [CatalogListRequest].
extension CatalogListRequestPatterns on CatalogListRequest {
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
    TResult Function(_CatalogListRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogListRequest() when $default != null:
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
    TResult Function(_CatalogListRequest value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogListRequest():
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
    TResult? Function(_CatalogListRequest value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogListRequest() when $default != null:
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
      SourceCode source,
      PageRequest page,
      String? category,
      CatalogSort sort,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogListRequest() when $default != null:
        return $default(_that.source, _that.page, _that.category, _that.sort);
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
      SourceCode source,
      PageRequest page,
      String? category,
      CatalogSort sort,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogListRequest():
        return $default(_that.source, _that.page, _that.category, _that.sort);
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
      SourceCode source,
      PageRequest page,
      String? category,
      CatalogSort sort,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogListRequest() when $default != null:
        return $default(_that.source, _that.page, _that.category, _that.sort);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _CatalogListRequest implements CatalogListRequest {
  const _CatalogListRequest({
    required this.source,
    required this.page,
    this.category,
    this.sort = CatalogSort.hot,
  });

  @override
  final SourceCode source;
  @override
  final PageRequest page;
  @override
  final String? category;
  @override
  @JsonKey()
  final CatalogSort sort;

  /// Create a copy of CatalogListRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CatalogListRequestCopyWith<_CatalogListRequest> get copyWith =>
      __$CatalogListRequestCopyWithImpl<_CatalogListRequest>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CatalogListRequest &&
            (identical(other.source, source) || other.source == source) &&
            (identical(other.page, page) || other.page == page) &&
            (identical(other.category, category) ||
                other.category == category) &&
            (identical(other.sort, sort) || other.sort == sort));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, source, page, category, sort);
  }

  @override
  String toString() {
    return 'CatalogListRequest(source: $source, page: $page, category: $category, sort: $sort)';
  }
}

/// @nodoc
abstract mixin class _$CatalogListRequestCopyWith<$Res>
    implements $CatalogListRequestCopyWith<$Res> {
  factory _$CatalogListRequestCopyWith(
    _CatalogListRequest value,
    $Res Function(_CatalogListRequest) _then,
  ) = __$CatalogListRequestCopyWithImpl;
  @override
  @useResult
  $Res call({
    SourceCode source,
    PageRequest page,
    String? category,
    CatalogSort sort,
  });
}

/// @nodoc
class __$CatalogListRequestCopyWithImpl<$Res>
    implements _$CatalogListRequestCopyWith<$Res> {
  __$CatalogListRequestCopyWithImpl(this._self, this._then);

  final _CatalogListRequest _self;
  final $Res Function(_CatalogListRequest) _then;

  /// Create a copy of CatalogListRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? source = null,
    Object? page = null,
    Object? category = freezed,
    Object? sort = null,
  }) {
    return _then(
      _CatalogListRequest(
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        page: null == page
            ? _self.page
            : page // ignore: cast_nullable_to_non_nullable
                  as PageRequest,
        category: freezed == category
            ? _self.category
            : category // ignore: cast_nullable_to_non_nullable
                  as String?,
        sort: null == sort
            ? _self.sort
            : sort // ignore: cast_nullable_to_non_nullable
                  as CatalogSort,
      ),
    );
  }
}

/// @nodoc
mixin _$CatalogEntityKey {
  SourceCode get source;
  String get remoteId;
  CatalogEntityKind get kind;

  /// Create a copy of CatalogEntityKey
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CatalogEntityKeyCopyWith<CatalogEntityKey> get copyWith =>
      _$CatalogEntityKeyCopyWithImpl<CatalogEntityKey>(
        this as CatalogEntityKey,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    final _this = this as CatalogEntityKey;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CatalogEntityKey &&
            (identical(other.source, _this.source) ||
                other.source == _this.source) &&
            (identical(other.remoteId, _this.remoteId) ||
                other.remoteId == _this.remoteId) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind));
  }

  @override
  int get hashCode {
    final _this = this as CatalogEntityKey;
    return Object.hash(runtimeType, _this.source, _this.remoteId, _this.kind);
  }

  @override
  String toString() {
    final _this = this as CatalogEntityKey;
    return 'CatalogEntityKey(source: ${_this.source}, remoteId: ${_this.remoteId}, kind: ${_this.kind})';
  }
}

/// @nodoc
abstract mixin class $CatalogEntityKeyCopyWith<$Res> {
  factory $CatalogEntityKeyCopyWith(
    CatalogEntityKey value,
    $Res Function(CatalogEntityKey) _then,
  ) = _$CatalogEntityKeyCopyWithImpl;
  @useResult
  $Res call({SourceCode source, String remoteId, CatalogEntityKind kind});
}

/// @nodoc
class _$CatalogEntityKeyCopyWithImpl<$Res>
    implements $CatalogEntityKeyCopyWith<$Res> {
  _$CatalogEntityKeyCopyWithImpl(this._self, this._then);

  final CatalogEntityKey _self;
  final $Res Function(CatalogEntityKey) _then;

  /// Create a copy of CatalogEntityKey
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? source = null,
    Object? remoteId = null,
    Object? kind = null,
  }) {
    return _then(
      CatalogEntityKey(
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        remoteId: null == remoteId
            ? _self.remoteId
            : remoteId // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as CatalogEntityKind,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [CatalogEntityKey].
extension CatalogEntityKeyPatterns on CatalogEntityKey {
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
    TResult Function(_CatalogEntityKey value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogEntityKey() when $default != null:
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
    TResult Function(_CatalogEntityKey value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogEntityKey():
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
    TResult? Function(_CatalogEntityKey value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogEntityKey() when $default != null:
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
      SourceCode source,
      String remoteId,
      CatalogEntityKind kind,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogEntityKey() when $default != null:
        return $default(_that.source, _that.remoteId, _that.kind);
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
    TResult Function(SourceCode source, String remoteId, CatalogEntityKind kind)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogEntityKey():
        return $default(_that.source, _that.remoteId, _that.kind);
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
      SourceCode source,
      String remoteId,
      CatalogEntityKind kind,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogEntityKey() when $default != null:
        return $default(_that.source, _that.remoteId, _that.kind);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _CatalogEntityKey implements CatalogEntityKey {
  const _CatalogEntityKey({
    required this.source,
    required this.remoteId,
    required this.kind,
  });

  @override
  final SourceCode source;
  @override
  final String remoteId;
  @override
  final CatalogEntityKind kind;

  /// Create a copy of CatalogEntityKey
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CatalogEntityKeyCopyWith<_CatalogEntityKey> get copyWith =>
      __$CatalogEntityKeyCopyWithImpl<_CatalogEntityKey>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CatalogEntityKey &&
            (identical(other.source, source) || other.source == source) &&
            (identical(other.remoteId, remoteId) ||
                other.remoteId == remoteId) &&
            (identical(other.kind, kind) || other.kind == kind));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, source, remoteId, kind);
  }

  @override
  String toString() {
    return 'CatalogEntityKey(source: $source, remoteId: $remoteId, kind: $kind)';
  }
}

/// @nodoc
abstract mixin class _$CatalogEntityKeyCopyWith<$Res>
    implements $CatalogEntityKeyCopyWith<$Res> {
  factory _$CatalogEntityKeyCopyWith(
    _CatalogEntityKey value,
    $Res Function(_CatalogEntityKey) _then,
  ) = __$CatalogEntityKeyCopyWithImpl;
  @override
  @useResult
  $Res call({SourceCode source, String remoteId, CatalogEntityKind kind});
}

/// @nodoc
class __$CatalogEntityKeyCopyWithImpl<$Res>
    implements _$CatalogEntityKeyCopyWith<$Res> {
  __$CatalogEntityKeyCopyWithImpl(this._self, this._then);

  final _CatalogEntityKey _self;
  final $Res Function(_CatalogEntityKey) _then;

  /// Create a copy of CatalogEntityKey
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? source = null,
    Object? remoteId = null,
    Object? kind = null,
  }) {
    return _then(
      _CatalogEntityKey(
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        remoteId: null == remoteId
            ? _self.remoteId
            : remoteId // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as CatalogEntityKind,
      ),
    );
  }
}

/// @nodoc
mixin _$CatalogPage<T> {
  List<T> get items;
  PageInfo get pageInfo;
  DateTime get fetchedAt;
  bool get stale;
  List<AppError> get warnings;

  /// Create a copy of CatalogPage
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CatalogPageCopyWith<T, CatalogPage<T>> get copyWith =>
      _$CatalogPageCopyWithImpl<T, CatalogPage<T>>(
        this as CatalogPage<T>,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    final _this = this as CatalogPage<T>;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CatalogPage<T> &&
            const DeepCollectionEquality().equals(other.items, _this.items) &&
            (identical(other.pageInfo, _this.pageInfo) ||
                other.pageInfo == _this.pageInfo) &&
            (identical(other.fetchedAt, _this.fetchedAt) ||
                other.fetchedAt == _this.fetchedAt) &&
            (identical(other.stale, _this.stale) ||
                other.stale == _this.stale) &&
            const DeepCollectionEquality().equals(
              other.warnings,
              _this.warnings,
            ));
  }

  @override
  int get hashCode {
    final _this = this as CatalogPage<T>;
    return Object.hash(
      runtimeType,
      const DeepCollectionEquality().hash(_this.items),
      _this.pageInfo,
      _this.fetchedAt,
      _this.stale,
      const DeepCollectionEquality().hash(_this.warnings),
    );
  }

  @override
  String toString() {
    final _this = this as CatalogPage<T>;
    return 'CatalogPage<$T>(items: ${_this.items}, pageInfo: ${_this.pageInfo}, fetchedAt: ${_this.fetchedAt}, stale: ${_this.stale}, warnings: ${_this.warnings})';
  }
}

/// @nodoc
abstract mixin class $CatalogPageCopyWith<T, $Res> {
  factory $CatalogPageCopyWith(
    CatalogPage<T> value,
    $Res Function(CatalogPage<T>) _then,
  ) = _$CatalogPageCopyWithImpl;
  @useResult
  $Res call({
    List<T> items,
    PageInfo pageInfo,
    DateTime fetchedAt,
    bool stale,
    List<AppError> warnings,
  });

  $PageInfoCopyWith<$Res> get pageInfo;
}

/// @nodoc
class _$CatalogPageCopyWithImpl<T, $Res>
    implements $CatalogPageCopyWith<T, $Res> {
  _$CatalogPageCopyWithImpl(this._self, this._then);

  final CatalogPage<T> _self;
  final $Res Function(CatalogPage<T>) _then;

  /// Create a copy of CatalogPage
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? items = null,
    Object? pageInfo = null,
    Object? fetchedAt = null,
    Object? stale = null,
    Object? warnings = null,
  }) {
    return _then(
      CatalogPage(
        items: null == items
            ? _self.items
            : items // ignore: cast_nullable_to_non_nullable
                  as List<T>,
        pageInfo: null == pageInfo
            ? _self.pageInfo
            : pageInfo // ignore: cast_nullable_to_non_nullable
                  as PageInfo,
        fetchedAt: null == fetchedAt
            ? _self.fetchedAt
            : fetchedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        stale: null == stale
            ? _self.stale
            : stale // ignore: cast_nullable_to_non_nullable
                  as bool,
        warnings: null == warnings
            ? _self.warnings
            : warnings // ignore: cast_nullable_to_non_nullable
                  as List<AppError>,
      ),
    );
  }

  /// Create a copy of CatalogPage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PageInfoCopyWith<$Res> get pageInfo {
    return $PageInfoCopyWith<$Res>(_self.pageInfo, (value) {
      return _then(_self.copyWith(pageInfo: value));
    });
  }
}

/// Adds pattern-matching-related methods to [CatalogPage].
extension CatalogPagePatterns<T> on CatalogPage<T> {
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
    TResult Function(_CatalogPage<T> value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogPage() when $default != null:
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
    TResult Function(_CatalogPage<T> value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogPage():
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
    TResult? Function(_CatalogPage<T> value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogPage() when $default != null:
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
      List<T> items,
      PageInfo pageInfo,
      DateTime fetchedAt,
      bool stale,
      List<AppError> warnings,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogPage() when $default != null:
        return $default(
          _that.items,
          _that.pageInfo,
          _that.fetchedAt,
          _that.stale,
          _that.warnings,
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
      List<T> items,
      PageInfo pageInfo,
      DateTime fetchedAt,
      bool stale,
      List<AppError> warnings,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogPage():
        return $default(
          _that.items,
          _that.pageInfo,
          _that.fetchedAt,
          _that.stale,
          _that.warnings,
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
      List<T> items,
      PageInfo pageInfo,
      DateTime fetchedAt,
      bool stale,
      List<AppError> warnings,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogPage() when $default != null:
        return $default(
          _that.items,
          _that.pageInfo,
          _that.fetchedAt,
          _that.stale,
          _that.warnings,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _CatalogPage<T> implements CatalogPage<T> {
  const _CatalogPage({
    required List<T> items,
    required this.pageInfo,
    required this.fetchedAt,
    this.stale = false,
    List<AppError> warnings = const <AppError>[],
  }) : _items = items,
       _warnings = warnings;

  final List<T> _items;
  @override
  List<T> get items {
    if (_items is EqualUnmodifiableListView) return _items;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_items);
  }

  @override
  final PageInfo pageInfo;
  @override
  final DateTime fetchedAt;
  @override
  @JsonKey()
  final bool stale;
  final List<AppError> _warnings;
  @override
  @JsonKey()
  List<AppError> get warnings {
    if (_warnings is EqualUnmodifiableListView) return _warnings;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_warnings);
  }

  /// Create a copy of CatalogPage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CatalogPageCopyWith<T, _CatalogPage<T>> get copyWith =>
      __$CatalogPageCopyWithImpl<T, _CatalogPage<T>>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CatalogPage<T> &&
            const DeepCollectionEquality().equals(other.items, _items) &&
            (identical(other.pageInfo, pageInfo) ||
                other.pageInfo == pageInfo) &&
            (identical(other.fetchedAt, fetchedAt) ||
                other.fetchedAt == fetchedAt) &&
            (identical(other.stale, stale) || other.stale == stale) &&
            const DeepCollectionEquality().equals(other.warnings, _warnings));
  }

  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      const DeepCollectionEquality().hash(_items),
      pageInfo,
      fetchedAt,
      stale,
      const DeepCollectionEquality().hash(_warnings),
    );
  }

  @override
  String toString() {
    return 'CatalogPage<$T>(items: $items, pageInfo: $pageInfo, fetchedAt: $fetchedAt, stale: $stale, warnings: $warnings)';
  }
}

/// @nodoc
abstract mixin class _$CatalogPageCopyWith<T, $Res>
    implements $CatalogPageCopyWith<T, $Res> {
  factory _$CatalogPageCopyWith(
    _CatalogPage<T> value,
    $Res Function(_CatalogPage<T>) _then,
  ) = __$CatalogPageCopyWithImpl;
  @override
  @useResult
  $Res call({
    List<T> items,
    PageInfo pageInfo,
    DateTime fetchedAt,
    bool stale,
    List<AppError> warnings,
  });

  @override
  $PageInfoCopyWith<$Res> get pageInfo;
}

/// @nodoc
class __$CatalogPageCopyWithImpl<T, $Res>
    implements _$CatalogPageCopyWith<T, $Res> {
  __$CatalogPageCopyWithImpl(this._self, this._then);

  final _CatalogPage<T> _self;
  final $Res Function(_CatalogPage<T>) _then;

  /// Create a copy of CatalogPage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? items = null,
    Object? pageInfo = null,
    Object? fetchedAt = null,
    Object? stale = null,
    Object? warnings = null,
  }) {
    return _then(
      _CatalogPage<T>(
        items: null == items
            ? _self._items
            : items // ignore: cast_nullable_to_non_nullable
                  as List<T>,
        pageInfo: null == pageInfo
            ? _self.pageInfo
            : pageInfo // ignore: cast_nullable_to_non_nullable
                  as PageInfo,
        fetchedAt: null == fetchedAt
            ? _self.fetchedAt
            : fetchedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        stale: null == stale
            ? _self.stale
            : stale // ignore: cast_nullable_to_non_nullable
                  as bool,
        warnings: null == warnings
            ? _self._warnings
            : warnings // ignore: cast_nullable_to_non_nullable
                  as List<AppError>,
      ),
    );
  }

  /// Create a copy of CatalogPage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PageInfoCopyWith<$Res> get pageInfo {
    return $PageInfoCopyWith<$Res>(_self.pageInfo, (value) {
      return _then(_self.copyWith(pageInfo: value));
    });
  }
}

/// @nodoc
mixin _$CatalogSearchPage {
  String get query;
  SourceCode get source;
  PageInfo get pageInfo;
  List<Track> get tracks;
  List<ArtistRef> get artists;
  List<AlbumRef> get albums;
  List<Playlist> get playlists;
  DateTime get fetchedAt;
  bool get stale;
  List<AppError> get warnings;

  /// Create a copy of CatalogSearchPage
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CatalogSearchPageCopyWith<CatalogSearchPage> get copyWith =>
      _$CatalogSearchPageCopyWithImpl<CatalogSearchPage>(
        this as CatalogSearchPage,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    final _this = this as CatalogSearchPage;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CatalogSearchPage &&
            (identical(other.query, _this.query) ||
                other.query == _this.query) &&
            (identical(other.source, _this.source) ||
                other.source == _this.source) &&
            (identical(other.pageInfo, _this.pageInfo) ||
                other.pageInfo == _this.pageInfo) &&
            const DeepCollectionEquality().equals(other.tracks, _this.tracks) &&
            const DeepCollectionEquality().equals(
              other.artists,
              _this.artists,
            ) &&
            const DeepCollectionEquality().equals(other.albums, _this.albums) &&
            const DeepCollectionEquality().equals(
              other.playlists,
              _this.playlists,
            ) &&
            (identical(other.fetchedAt, _this.fetchedAt) ||
                other.fetchedAt == _this.fetchedAt) &&
            (identical(other.stale, _this.stale) ||
                other.stale == _this.stale) &&
            const DeepCollectionEquality().equals(
              other.warnings,
              _this.warnings,
            ));
  }

  @override
  int get hashCode {
    final _this = this as CatalogSearchPage;
    return Object.hash(
      runtimeType,
      _this.query,
      _this.source,
      _this.pageInfo,
      const DeepCollectionEquality().hash(_this.tracks),
      const DeepCollectionEquality().hash(_this.artists),
      const DeepCollectionEquality().hash(_this.albums),
      const DeepCollectionEquality().hash(_this.playlists),
      _this.fetchedAt,
      _this.stale,
      const DeepCollectionEquality().hash(_this.warnings),
    );
  }

  @override
  String toString() {
    final _this = this as CatalogSearchPage;
    return 'CatalogSearchPage(query: ${_this.query}, source: ${_this.source}, pageInfo: ${_this.pageInfo}, tracks: ${_this.tracks}, artists: ${_this.artists}, albums: ${_this.albums}, playlists: ${_this.playlists}, fetchedAt: ${_this.fetchedAt}, stale: ${_this.stale}, warnings: ${_this.warnings})';
  }
}

/// @nodoc
abstract mixin class $CatalogSearchPageCopyWith<$Res> {
  factory $CatalogSearchPageCopyWith(
    CatalogSearchPage value,
    $Res Function(CatalogSearchPage) _then,
  ) = _$CatalogSearchPageCopyWithImpl;
  @useResult
  $Res call({
    String query,
    SourceCode source,
    PageInfo pageInfo,
    List<Track> tracks,
    List<ArtistRef> artists,
    List<AlbumRef> albums,
    List<Playlist> playlists,
    DateTime fetchedAt,
    bool stale,
    List<AppError> warnings,
  });

  $PageInfoCopyWith<$Res> get pageInfo;
}

/// @nodoc
class _$CatalogSearchPageCopyWithImpl<$Res>
    implements $CatalogSearchPageCopyWith<$Res> {
  _$CatalogSearchPageCopyWithImpl(this._self, this._then);

  final CatalogSearchPage _self;
  final $Res Function(CatalogSearchPage) _then;

  /// Create a copy of CatalogSearchPage
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? query = null,
    Object? source = null,
    Object? pageInfo = null,
    Object? tracks = null,
    Object? artists = null,
    Object? albums = null,
    Object? playlists = null,
    Object? fetchedAt = null,
    Object? stale = null,
    Object? warnings = null,
  }) {
    return _then(
      CatalogSearchPage(
        query: null == query
            ? _self.query
            : query // ignore: cast_nullable_to_non_nullable
                  as String,
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        pageInfo: null == pageInfo
            ? _self.pageInfo
            : pageInfo // ignore: cast_nullable_to_non_nullable
                  as PageInfo,
        tracks: null == tracks
            ? _self.tracks
            : tracks // ignore: cast_nullable_to_non_nullable
                  as List<Track>,
        artists: null == artists
            ? _self.artists
            : artists // ignore: cast_nullable_to_non_nullable
                  as List<ArtistRef>,
        albums: null == albums
            ? _self.albums
            : albums // ignore: cast_nullable_to_non_nullable
                  as List<AlbumRef>,
        playlists: null == playlists
            ? _self.playlists
            : playlists // ignore: cast_nullable_to_non_nullable
                  as List<Playlist>,
        fetchedAt: null == fetchedAt
            ? _self.fetchedAt
            : fetchedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        stale: null == stale
            ? _self.stale
            : stale // ignore: cast_nullable_to_non_nullable
                  as bool,
        warnings: null == warnings
            ? _self.warnings
            : warnings // ignore: cast_nullable_to_non_nullable
                  as List<AppError>,
      ),
    );
  }

  /// Create a copy of CatalogSearchPage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PageInfoCopyWith<$Res> get pageInfo {
    return $PageInfoCopyWith<$Res>(_self.pageInfo, (value) {
      return _then(_self.copyWith(pageInfo: value));
    });
  }
}

/// Adds pattern-matching-related methods to [CatalogSearchPage].
extension CatalogSearchPagePatterns on CatalogSearchPage {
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
    TResult Function(_CatalogSearchPage value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogSearchPage() when $default != null:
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
    TResult Function(_CatalogSearchPage value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogSearchPage():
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
    TResult? Function(_CatalogSearchPage value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogSearchPage() when $default != null:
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
      String query,
      SourceCode source,
      PageInfo pageInfo,
      List<Track> tracks,
      List<ArtistRef> artists,
      List<AlbumRef> albums,
      List<Playlist> playlists,
      DateTime fetchedAt,
      bool stale,
      List<AppError> warnings,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogSearchPage() when $default != null:
        return $default(
          _that.query,
          _that.source,
          _that.pageInfo,
          _that.tracks,
          _that.artists,
          _that.albums,
          _that.playlists,
          _that.fetchedAt,
          _that.stale,
          _that.warnings,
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
      String query,
      SourceCode source,
      PageInfo pageInfo,
      List<Track> tracks,
      List<ArtistRef> artists,
      List<AlbumRef> albums,
      List<Playlist> playlists,
      DateTime fetchedAt,
      bool stale,
      List<AppError> warnings,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogSearchPage():
        return $default(
          _that.query,
          _that.source,
          _that.pageInfo,
          _that.tracks,
          _that.artists,
          _that.albums,
          _that.playlists,
          _that.fetchedAt,
          _that.stale,
          _that.warnings,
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
      String query,
      SourceCode source,
      PageInfo pageInfo,
      List<Track> tracks,
      List<ArtistRef> artists,
      List<AlbumRef> albums,
      List<Playlist> playlists,
      DateTime fetchedAt,
      bool stale,
      List<AppError> warnings,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogSearchPage() when $default != null:
        return $default(
          _that.query,
          _that.source,
          _that.pageInfo,
          _that.tracks,
          _that.artists,
          _that.albums,
          _that.playlists,
          _that.fetchedAt,
          _that.stale,
          _that.warnings,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _CatalogSearchPage implements CatalogSearchPage {
  const _CatalogSearchPage({
    required this.query,
    required this.source,
    required this.pageInfo,
    List<Track> tracks = const <Track>[],
    List<ArtistRef> artists = const <ArtistRef>[],
    List<AlbumRef> albums = const <AlbumRef>[],
    List<Playlist> playlists = const <Playlist>[],
    required this.fetchedAt,
    this.stale = false,
    List<AppError> warnings = const <AppError>[],
  }) : _tracks = tracks,
       _artists = artists,
       _albums = albums,
       _playlists = playlists,
       _warnings = warnings;

  @override
  final String query;
  @override
  final SourceCode source;
  @override
  final PageInfo pageInfo;
  final List<Track> _tracks;
  @override
  @JsonKey()
  List<Track> get tracks {
    if (_tracks is EqualUnmodifiableListView) return _tracks;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_tracks);
  }

  final List<ArtistRef> _artists;
  @override
  @JsonKey()
  List<ArtistRef> get artists {
    if (_artists is EqualUnmodifiableListView) return _artists;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_artists);
  }

  final List<AlbumRef> _albums;
  @override
  @JsonKey()
  List<AlbumRef> get albums {
    if (_albums is EqualUnmodifiableListView) return _albums;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_albums);
  }

  final List<Playlist> _playlists;
  @override
  @JsonKey()
  List<Playlist> get playlists {
    if (_playlists is EqualUnmodifiableListView) return _playlists;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_playlists);
  }

  @override
  final DateTime fetchedAt;
  @override
  @JsonKey()
  final bool stale;
  final List<AppError> _warnings;
  @override
  @JsonKey()
  List<AppError> get warnings {
    if (_warnings is EqualUnmodifiableListView) return _warnings;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_warnings);
  }

  /// Create a copy of CatalogSearchPage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CatalogSearchPageCopyWith<_CatalogSearchPage> get copyWith =>
      __$CatalogSearchPageCopyWithImpl<_CatalogSearchPage>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CatalogSearchPage &&
            (identical(other.query, query) || other.query == query) &&
            (identical(other.source, source) || other.source == source) &&
            (identical(other.pageInfo, pageInfo) ||
                other.pageInfo == pageInfo) &&
            const DeepCollectionEquality().equals(other.tracks, _tracks) &&
            const DeepCollectionEquality().equals(other.artists, _artists) &&
            const DeepCollectionEquality().equals(other.albums, _albums) &&
            const DeepCollectionEquality().equals(
              other.playlists,
              _playlists,
            ) &&
            (identical(other.fetchedAt, fetchedAt) ||
                other.fetchedAt == fetchedAt) &&
            (identical(other.stale, stale) || other.stale == stale) &&
            const DeepCollectionEquality().equals(other.warnings, _warnings));
  }

  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      query,
      source,
      pageInfo,
      const DeepCollectionEquality().hash(_tracks),
      const DeepCollectionEquality().hash(_artists),
      const DeepCollectionEquality().hash(_albums),
      const DeepCollectionEquality().hash(_playlists),
      fetchedAt,
      stale,
      const DeepCollectionEquality().hash(_warnings),
    );
  }

  @override
  String toString() {
    return 'CatalogSearchPage(query: $query, source: $source, pageInfo: $pageInfo, tracks: $tracks, artists: $artists, albums: $albums, playlists: $playlists, fetchedAt: $fetchedAt, stale: $stale, warnings: $warnings)';
  }
}

/// @nodoc
abstract mixin class _$CatalogSearchPageCopyWith<$Res>
    implements $CatalogSearchPageCopyWith<$Res> {
  factory _$CatalogSearchPageCopyWith(
    _CatalogSearchPage value,
    $Res Function(_CatalogSearchPage) _then,
  ) = __$CatalogSearchPageCopyWithImpl;
  @override
  @useResult
  $Res call({
    String query,
    SourceCode source,
    PageInfo pageInfo,
    List<Track> tracks,
    List<ArtistRef> artists,
    List<AlbumRef> albums,
    List<Playlist> playlists,
    DateTime fetchedAt,
    bool stale,
    List<AppError> warnings,
  });

  @override
  $PageInfoCopyWith<$Res> get pageInfo;
}

/// @nodoc
class __$CatalogSearchPageCopyWithImpl<$Res>
    implements _$CatalogSearchPageCopyWith<$Res> {
  __$CatalogSearchPageCopyWithImpl(this._self, this._then);

  final _CatalogSearchPage _self;
  final $Res Function(_CatalogSearchPage) _then;

  /// Create a copy of CatalogSearchPage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? query = null,
    Object? source = null,
    Object? pageInfo = null,
    Object? tracks = null,
    Object? artists = null,
    Object? albums = null,
    Object? playlists = null,
    Object? fetchedAt = null,
    Object? stale = null,
    Object? warnings = null,
  }) {
    return _then(
      _CatalogSearchPage(
        query: null == query
            ? _self.query
            : query // ignore: cast_nullable_to_non_nullable
                  as String,
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        pageInfo: null == pageInfo
            ? _self.pageInfo
            : pageInfo // ignore: cast_nullable_to_non_nullable
                  as PageInfo,
        tracks: null == tracks
            ? _self._tracks
            : tracks // ignore: cast_nullable_to_non_nullable
                  as List<Track>,
        artists: null == artists
            ? _self._artists
            : artists // ignore: cast_nullable_to_non_nullable
                  as List<ArtistRef>,
        albums: null == albums
            ? _self._albums
            : albums // ignore: cast_nullable_to_non_nullable
                  as List<AlbumRef>,
        playlists: null == playlists
            ? _self._playlists
            : playlists // ignore: cast_nullable_to_non_nullable
                  as List<Playlist>,
        fetchedAt: null == fetchedAt
            ? _self.fetchedAt
            : fetchedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        stale: null == stale
            ? _self.stale
            : stale // ignore: cast_nullable_to_non_nullable
                  as bool,
        warnings: null == warnings
            ? _self._warnings
            : warnings // ignore: cast_nullable_to_non_nullable
                  as List<AppError>,
      ),
    );
  }

  /// Create a copy of CatalogSearchPage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PageInfoCopyWith<$Res> get pageInfo {
    return $PageInfoCopyWith<$Res>(_self.pageInfo, (value) {
      return _then(_self.copyWith(pageInfo: value));
    });
  }
}

/// @nodoc
mixin _$CatalogCapabilities {
  SourceCode get sourceCode;
  Set<SearchType> get searchTypes;
  bool get recommendedPlaylists;
  bool get playlistTracks;
  bool get trackDetails;
  bool get artistDetails;
  bool get albumDetails;
  bool get artistTracks;
  bool get albumTracks;
  bool get charts;
  bool get lyrics;
  bool get comments;
  bool get cover;

  /// Create a copy of CatalogCapabilities
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CatalogCapabilitiesCopyWith<CatalogCapabilities> get copyWith =>
      _$CatalogCapabilitiesCopyWithImpl<CatalogCapabilities>(
        this as CatalogCapabilities,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    final _this = this as CatalogCapabilities;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CatalogCapabilities &&
            (identical(other.sourceCode, _this.sourceCode) ||
                other.sourceCode == _this.sourceCode) &&
            const DeepCollectionEquality().equals(
              other.searchTypes,
              _this.searchTypes,
            ) &&
            (identical(
                  other.recommendedPlaylists,
                  _this.recommendedPlaylists,
                ) ||
                other.recommendedPlaylists == _this.recommendedPlaylists) &&
            (identical(other.playlistTracks, _this.playlistTracks) ||
                other.playlistTracks == _this.playlistTracks) &&
            (identical(other.trackDetails, _this.trackDetails) ||
                other.trackDetails == _this.trackDetails) &&
            (identical(other.artistDetails, _this.artistDetails) ||
                other.artistDetails == _this.artistDetails) &&
            (identical(other.albumDetails, _this.albumDetails) ||
                other.albumDetails == _this.albumDetails) &&
            (identical(other.artistTracks, _this.artistTracks) ||
                other.artistTracks == _this.artistTracks) &&
            (identical(other.albumTracks, _this.albumTracks) ||
                other.albumTracks == _this.albumTracks) &&
            (identical(other.charts, _this.charts) ||
                other.charts == _this.charts) &&
            (identical(other.lyrics, _this.lyrics) ||
                other.lyrics == _this.lyrics) &&
            (identical(other.comments, _this.comments) ||
                other.comments == _this.comments) &&
            (identical(other.cover, _this.cover) ||
                other.cover == _this.cover));
  }

  @override
  int get hashCode {
    final _this = this as CatalogCapabilities;
    return Object.hash(
      runtimeType,
      _this.sourceCode,
      const DeepCollectionEquality().hash(_this.searchTypes),
      _this.recommendedPlaylists,
      _this.playlistTracks,
      _this.trackDetails,
      _this.artistDetails,
      _this.albumDetails,
      _this.artistTracks,
      _this.albumTracks,
      _this.charts,
      _this.lyrics,
      _this.comments,
      _this.cover,
    );
  }

  @override
  String toString() {
    final _this = this as CatalogCapabilities;
    return 'CatalogCapabilities(sourceCode: ${_this.sourceCode}, searchTypes: ${_this.searchTypes}, recommendedPlaylists: ${_this.recommendedPlaylists}, playlistTracks: ${_this.playlistTracks}, trackDetails: ${_this.trackDetails}, artistDetails: ${_this.artistDetails}, albumDetails: ${_this.albumDetails}, artistTracks: ${_this.artistTracks}, albumTracks: ${_this.albumTracks}, charts: ${_this.charts}, lyrics: ${_this.lyrics}, comments: ${_this.comments}, cover: ${_this.cover})';
  }
}

/// @nodoc
abstract mixin class $CatalogCapabilitiesCopyWith<$Res> {
  factory $CatalogCapabilitiesCopyWith(
    CatalogCapabilities value,
    $Res Function(CatalogCapabilities) _then,
  ) = _$CatalogCapabilitiesCopyWithImpl;
  @useResult
  $Res call({
    SourceCode sourceCode,
    Set<SearchType> searchTypes,
    bool recommendedPlaylists,
    bool playlistTracks,
    bool trackDetails,
    bool artistDetails,
    bool albumDetails,
    bool artistTracks,
    bool albumTracks,
    bool charts,
    bool lyrics,
    bool comments,
    bool cover,
  });
}

/// @nodoc
class _$CatalogCapabilitiesCopyWithImpl<$Res>
    implements $CatalogCapabilitiesCopyWith<$Res> {
  _$CatalogCapabilitiesCopyWithImpl(this._self, this._then);

  final CatalogCapabilities _self;
  final $Res Function(CatalogCapabilities) _then;

  /// Create a copy of CatalogCapabilities
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? sourceCode = null,
    Object? searchTypes = null,
    Object? recommendedPlaylists = null,
    Object? playlistTracks = null,
    Object? trackDetails = null,
    Object? artistDetails = null,
    Object? albumDetails = null,
    Object? artistTracks = null,
    Object? albumTracks = null,
    Object? charts = null,
    Object? lyrics = null,
    Object? comments = null,
    Object? cover = null,
  }) {
    return _then(
      CatalogCapabilities(
        sourceCode: null == sourceCode
            ? _self.sourceCode
            : sourceCode // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        searchTypes: null == searchTypes
            ? _self.searchTypes
            : searchTypes // ignore: cast_nullable_to_non_nullable
                  as Set<SearchType>,
        recommendedPlaylists: null == recommendedPlaylists
            ? _self.recommendedPlaylists
            : recommendedPlaylists // ignore: cast_nullable_to_non_nullable
                  as bool,
        playlistTracks: null == playlistTracks
            ? _self.playlistTracks
            : playlistTracks // ignore: cast_nullable_to_non_nullable
                  as bool,
        trackDetails: null == trackDetails
            ? _self.trackDetails
            : trackDetails // ignore: cast_nullable_to_non_nullable
                  as bool,
        artistDetails: null == artistDetails
            ? _self.artistDetails
            : artistDetails // ignore: cast_nullable_to_non_nullable
                  as bool,
        albumDetails: null == albumDetails
            ? _self.albumDetails
            : albumDetails // ignore: cast_nullable_to_non_nullable
                  as bool,
        artistTracks: null == artistTracks
            ? _self.artistTracks
            : artistTracks // ignore: cast_nullable_to_non_nullable
                  as bool,
        albumTracks: null == albumTracks
            ? _self.albumTracks
            : albumTracks // ignore: cast_nullable_to_non_nullable
                  as bool,
        charts: null == charts
            ? _self.charts
            : charts // ignore: cast_nullable_to_non_nullable
                  as bool,
        lyrics: null == lyrics
            ? _self.lyrics
            : lyrics // ignore: cast_nullable_to_non_nullable
                  as bool,
        comments: null == comments
            ? _self.comments
            : comments // ignore: cast_nullable_to_non_nullable
                  as bool,
        cover: null == cover
            ? _self.cover
            : cover // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [CatalogCapabilities].
extension CatalogCapabilitiesPatterns on CatalogCapabilities {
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
    TResult Function(_CatalogCapabilities value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogCapabilities() when $default != null:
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
    TResult Function(_CatalogCapabilities value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogCapabilities():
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
    TResult? Function(_CatalogCapabilities value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogCapabilities() when $default != null:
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
      SourceCode sourceCode,
      Set<SearchType> searchTypes,
      bool recommendedPlaylists,
      bool playlistTracks,
      bool trackDetails,
      bool artistDetails,
      bool albumDetails,
      bool artistTracks,
      bool albumTracks,
      bool charts,
      bool lyrics,
      bool comments,
      bool cover,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CatalogCapabilities() when $default != null:
        return $default(
          _that.sourceCode,
          _that.searchTypes,
          _that.recommendedPlaylists,
          _that.playlistTracks,
          _that.trackDetails,
          _that.artistDetails,
          _that.albumDetails,
          _that.artistTracks,
          _that.albumTracks,
          _that.charts,
          _that.lyrics,
          _that.comments,
          _that.cover,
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
      SourceCode sourceCode,
      Set<SearchType> searchTypes,
      bool recommendedPlaylists,
      bool playlistTracks,
      bool trackDetails,
      bool artistDetails,
      bool albumDetails,
      bool artistTracks,
      bool albumTracks,
      bool charts,
      bool lyrics,
      bool comments,
      bool cover,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogCapabilities():
        return $default(
          _that.sourceCode,
          _that.searchTypes,
          _that.recommendedPlaylists,
          _that.playlistTracks,
          _that.trackDetails,
          _that.artistDetails,
          _that.albumDetails,
          _that.artistTracks,
          _that.albumTracks,
          _that.charts,
          _that.lyrics,
          _that.comments,
          _that.cover,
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
      SourceCode sourceCode,
      Set<SearchType> searchTypes,
      bool recommendedPlaylists,
      bool playlistTracks,
      bool trackDetails,
      bool artistDetails,
      bool albumDetails,
      bool artistTracks,
      bool albumTracks,
      bool charts,
      bool lyrics,
      bool comments,
      bool cover,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CatalogCapabilities() when $default != null:
        return $default(
          _that.sourceCode,
          _that.searchTypes,
          _that.recommendedPlaylists,
          _that.playlistTracks,
          _that.trackDetails,
          _that.artistDetails,
          _that.albumDetails,
          _that.artistTracks,
          _that.albumTracks,
          _that.charts,
          _that.lyrics,
          _that.comments,
          _that.cover,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _CatalogCapabilities implements CatalogCapabilities {
  const _CatalogCapabilities({
    required this.sourceCode,
    Set<SearchType> searchTypes = const <SearchType>{},
    this.recommendedPlaylists = false,
    this.playlistTracks = false,
    this.trackDetails = false,
    this.artistDetails = false,
    this.albumDetails = false,
    this.artistTracks = false,
    this.albumTracks = false,
    this.charts = false,
    this.lyrics = false,
    this.comments = false,
    this.cover = false,
  }) : _searchTypes = searchTypes;

  @override
  final SourceCode sourceCode;
  final Set<SearchType> _searchTypes;
  @override
  @JsonKey()
  Set<SearchType> get searchTypes {
    if (_searchTypes is EqualUnmodifiableSetView) return _searchTypes;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableSetView(_searchTypes);
  }

  @override
  @JsonKey()
  final bool recommendedPlaylists;
  @override
  @JsonKey()
  final bool playlistTracks;
  @override
  @JsonKey()
  final bool trackDetails;
  @override
  @JsonKey()
  final bool artistDetails;
  @override
  @JsonKey()
  final bool albumDetails;
  @override
  @JsonKey()
  final bool artistTracks;
  @override
  @JsonKey()
  final bool albumTracks;
  @override
  @JsonKey()
  final bool charts;
  @override
  @JsonKey()
  final bool lyrics;
  @override
  @JsonKey()
  final bool comments;
  @override
  @JsonKey()
  final bool cover;

  /// Create a copy of CatalogCapabilities
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CatalogCapabilitiesCopyWith<_CatalogCapabilities> get copyWith =>
      __$CatalogCapabilitiesCopyWithImpl<_CatalogCapabilities>(
        this,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CatalogCapabilities &&
            (identical(other.sourceCode, sourceCode) ||
                other.sourceCode == sourceCode) &&
            const DeepCollectionEquality().equals(
              other.searchTypes,
              _searchTypes,
            ) &&
            (identical(other.recommendedPlaylists, recommendedPlaylists) ||
                other.recommendedPlaylists == recommendedPlaylists) &&
            (identical(other.playlistTracks, playlistTracks) ||
                other.playlistTracks == playlistTracks) &&
            (identical(other.trackDetails, trackDetails) ||
                other.trackDetails == trackDetails) &&
            (identical(other.artistDetails, artistDetails) ||
                other.artistDetails == artistDetails) &&
            (identical(other.albumDetails, albumDetails) ||
                other.albumDetails == albumDetails) &&
            (identical(other.artistTracks, artistTracks) ||
                other.artistTracks == artistTracks) &&
            (identical(other.albumTracks, albumTracks) ||
                other.albumTracks == albumTracks) &&
            (identical(other.charts, charts) || other.charts == charts) &&
            (identical(other.lyrics, lyrics) || other.lyrics == lyrics) &&
            (identical(other.comments, comments) ||
                other.comments == comments) &&
            (identical(other.cover, cover) || other.cover == cover));
  }

  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      sourceCode,
      const DeepCollectionEquality().hash(_searchTypes),
      recommendedPlaylists,
      playlistTracks,
      trackDetails,
      artistDetails,
      albumDetails,
      artistTracks,
      albumTracks,
      charts,
      lyrics,
      comments,
      cover,
    );
  }

  @override
  String toString() {
    return 'CatalogCapabilities(sourceCode: $sourceCode, searchTypes: $searchTypes, recommendedPlaylists: $recommendedPlaylists, playlistTracks: $playlistTracks, trackDetails: $trackDetails, artistDetails: $artistDetails, albumDetails: $albumDetails, artistTracks: $artistTracks, albumTracks: $albumTracks, charts: $charts, lyrics: $lyrics, comments: $comments, cover: $cover)';
  }
}

/// @nodoc
abstract mixin class _$CatalogCapabilitiesCopyWith<$Res>
    implements $CatalogCapabilitiesCopyWith<$Res> {
  factory _$CatalogCapabilitiesCopyWith(
    _CatalogCapabilities value,
    $Res Function(_CatalogCapabilities) _then,
  ) = __$CatalogCapabilitiesCopyWithImpl;
  @override
  @useResult
  $Res call({
    SourceCode sourceCode,
    Set<SearchType> searchTypes,
    bool recommendedPlaylists,
    bool playlistTracks,
    bool trackDetails,
    bool artistDetails,
    bool albumDetails,
    bool artistTracks,
    bool albumTracks,
    bool charts,
    bool lyrics,
    bool comments,
    bool cover,
  });
}

/// @nodoc
class __$CatalogCapabilitiesCopyWithImpl<$Res>
    implements _$CatalogCapabilitiesCopyWith<$Res> {
  __$CatalogCapabilitiesCopyWithImpl(this._self, this._then);

  final _CatalogCapabilities _self;
  final $Res Function(_CatalogCapabilities) _then;

  /// Create a copy of CatalogCapabilities
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? sourceCode = null,
    Object? searchTypes = null,
    Object? recommendedPlaylists = null,
    Object? playlistTracks = null,
    Object? trackDetails = null,
    Object? artistDetails = null,
    Object? albumDetails = null,
    Object? artistTracks = null,
    Object? albumTracks = null,
    Object? charts = null,
    Object? lyrics = null,
    Object? comments = null,
    Object? cover = null,
  }) {
    return _then(
      _CatalogCapabilities(
        sourceCode: null == sourceCode
            ? _self.sourceCode
            : sourceCode // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        searchTypes: null == searchTypes
            ? _self._searchTypes
            : searchTypes // ignore: cast_nullable_to_non_nullable
                  as Set<SearchType>,
        recommendedPlaylists: null == recommendedPlaylists
            ? _self.recommendedPlaylists
            : recommendedPlaylists // ignore: cast_nullable_to_non_nullable
                  as bool,
        playlistTracks: null == playlistTracks
            ? _self.playlistTracks
            : playlistTracks // ignore: cast_nullable_to_non_nullable
                  as bool,
        trackDetails: null == trackDetails
            ? _self.trackDetails
            : trackDetails // ignore: cast_nullable_to_non_nullable
                  as bool,
        artistDetails: null == artistDetails
            ? _self.artistDetails
            : artistDetails // ignore: cast_nullable_to_non_nullable
                  as bool,
        albumDetails: null == albumDetails
            ? _self.albumDetails
            : albumDetails // ignore: cast_nullable_to_non_nullable
                  as bool,
        artistTracks: null == artistTracks
            ? _self.artistTracks
            : artistTracks // ignore: cast_nullable_to_non_nullable
                  as bool,
        albumTracks: null == albumTracks
            ? _self.albumTracks
            : albumTracks // ignore: cast_nullable_to_non_nullable
                  as bool,
        charts: null == charts
            ? _self.charts
            : charts // ignore: cast_nullable_to_non_nullable
                  as bool,
        lyrics: null == lyrics
            ? _self.lyrics
            : lyrics // ignore: cast_nullable_to_non_nullable
                  as bool,
        comments: null == comments
            ? _self.comments
            : comments // ignore: cast_nullable_to_non_nullable
                  as bool,
        cover: null == cover
            ? _self.cover
            : cover // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$SourceCapability {
  Set<String> get actions;
  Set<String> get qualities;

  /// Create a copy of SourceCapability
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SourceCapabilityCopyWith<SourceCapability> get copyWith =>
      _$SourceCapabilityCopyWithImpl<SourceCapability>(
        this as SourceCapability,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    final _this = this as SourceCapability;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SourceCapability &&
            const DeepCollectionEquality().equals(
              other.actions,
              _this.actions,
            ) &&
            const DeepCollectionEquality().equals(
              other.qualities,
              _this.qualities,
            ));
  }

  @override
  int get hashCode {
    final _this = this as SourceCapability;
    return Object.hash(
      runtimeType,
      const DeepCollectionEquality().hash(_this.actions),
      const DeepCollectionEquality().hash(_this.qualities),
    );
  }

  @override
  String toString() {
    final _this = this as SourceCapability;
    return 'SourceCapability(actions: ${_this.actions}, qualities: ${_this.qualities})';
  }
}

/// @nodoc
abstract mixin class $SourceCapabilityCopyWith<$Res> {
  factory $SourceCapabilityCopyWith(
    SourceCapability value,
    $Res Function(SourceCapability) _then,
  ) = _$SourceCapabilityCopyWithImpl;
  @useResult
  $Res call({Set<String> actions, Set<String> qualities});
}

/// @nodoc
class _$SourceCapabilityCopyWithImpl<$Res>
    implements $SourceCapabilityCopyWith<$Res> {
  _$SourceCapabilityCopyWithImpl(this._self, this._then);

  final SourceCapability _self;
  final $Res Function(SourceCapability) _then;

  /// Create a copy of SourceCapability
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? actions = null, Object? qualities = null}) {
    return _then(
      SourceCapability(
        actions: null == actions
            ? _self.actions
            : actions // ignore: cast_nullable_to_non_nullable
                  as Set<String>,
        qualities: null == qualities
            ? _self.qualities
            : qualities // ignore: cast_nullable_to_non_nullable
                  as Set<String>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SourceCapability].
extension SourceCapabilityPatterns on SourceCapability {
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
    TResult Function(_SourceCapability value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SourceCapability() when $default != null:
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
    TResult Function(_SourceCapability value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SourceCapability():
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
    TResult? Function(_SourceCapability value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SourceCapability() when $default != null:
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
    TResult Function(Set<String> actions, Set<String> qualities)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SourceCapability() when $default != null:
        return $default(_that.actions, _that.qualities);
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
    TResult Function(Set<String> actions, Set<String> qualities) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SourceCapability():
        return $default(_that.actions, _that.qualities);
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
    TResult? Function(Set<String> actions, Set<String> qualities)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SourceCapability() when $default != null:
        return $default(_that.actions, _that.qualities);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _SourceCapability implements SourceCapability {
  const _SourceCapability({
    Set<String> actions = const <String>{},
    Set<String> qualities = const <String>{},
  }) : _actions = actions,
       _qualities = qualities;

  final Set<String> _actions;
  @override
  @JsonKey()
  Set<String> get actions {
    if (_actions is EqualUnmodifiableSetView) return _actions;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableSetView(_actions);
  }

  final Set<String> _qualities;
  @override
  @JsonKey()
  Set<String> get qualities {
    if (_qualities is EqualUnmodifiableSetView) return _qualities;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableSetView(_qualities);
  }

  /// Create a copy of SourceCapability
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SourceCapabilityCopyWith<_SourceCapability> get copyWith =>
      __$SourceCapabilityCopyWithImpl<_SourceCapability>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SourceCapability &&
            const DeepCollectionEquality().equals(other.actions, _actions) &&
            const DeepCollectionEquality().equals(other.qualities, _qualities));
  }

  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      const DeepCollectionEquality().hash(_actions),
      const DeepCollectionEquality().hash(_qualities),
    );
  }

  @override
  String toString() {
    return 'SourceCapability(actions: $actions, qualities: $qualities)';
  }
}

/// @nodoc
abstract mixin class _$SourceCapabilityCopyWith<$Res>
    implements $SourceCapabilityCopyWith<$Res> {
  factory _$SourceCapabilityCopyWith(
    _SourceCapability value,
    $Res Function(_SourceCapability) _then,
  ) = __$SourceCapabilityCopyWithImpl;
  @override
  @useResult
  $Res call({Set<String> actions, Set<String> qualities});
}

/// @nodoc
class __$SourceCapabilityCopyWithImpl<$Res>
    implements _$SourceCapabilityCopyWith<$Res> {
  __$SourceCapabilityCopyWithImpl(this._self, this._then);

  final _SourceCapability _self;
  final $Res Function(_SourceCapability) _then;

  /// Create a copy of SourceCapability
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? actions = null, Object? qualities = null}) {
    return _then(
      _SourceCapability(
        actions: null == actions
            ? _self._actions
            : actions // ignore: cast_nullable_to_non_nullable
                  as Set<String>,
        qualities: null == qualities
            ? _self._qualities
            : qualities // ignore: cast_nullable_to_non_nullable
                  as Set<String>,
      ),
    );
  }
}

/// @nodoc
mixin _$SearchState {
  String get query;
  SourceCode get source;
  SearchStatus get status;
  CatalogSearchPage? get result;
  AppError? get error;
  int get page;
  bool get hasMore;
  bool get isLoadingMore;
  AppError? get nextPageError;
  int get requestGeneration;

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SearchStateCopyWith<SearchState> get copyWith =>
      _$SearchStateCopyWithImpl<SearchState>(this as SearchState, _$identity);

  @override
  bool operator ==(Object other) {
    final _this = this as SearchState;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SearchState &&
            (identical(other.query, _this.query) ||
                other.query == _this.query) &&
            (identical(other.source, _this.source) ||
                other.source == _this.source) &&
            (identical(other.status, _this.status) ||
                other.status == _this.status) &&
            (identical(other.result, _this.result) ||
                other.result == _this.result) &&
            (identical(other.error, _this.error) ||
                other.error == _this.error) &&
            (identical(other.page, _this.page) || other.page == _this.page) &&
            (identical(other.hasMore, _this.hasMore) ||
                other.hasMore == _this.hasMore) &&
            (identical(other.isLoadingMore, _this.isLoadingMore) ||
                other.isLoadingMore == _this.isLoadingMore) &&
            (identical(other.nextPageError, _this.nextPageError) ||
                other.nextPageError == _this.nextPageError) &&
            (identical(other.requestGeneration, _this.requestGeneration) ||
                other.requestGeneration == _this.requestGeneration));
  }

  @override
  int get hashCode {
    final _this = this as SearchState;
    return Object.hash(
      runtimeType,
      _this.query,
      _this.source,
      _this.status,
      _this.result,
      _this.error,
      _this.page,
      _this.hasMore,
      _this.isLoadingMore,
      _this.nextPageError,
      _this.requestGeneration,
    );
  }

  @override
  String toString() {
    final _this = this as SearchState;
    return 'SearchState(query: ${_this.query}, source: ${_this.source}, status: ${_this.status}, result: ${_this.result}, error: ${_this.error}, page: ${_this.page}, hasMore: ${_this.hasMore}, isLoadingMore: ${_this.isLoadingMore}, nextPageError: ${_this.nextPageError}, requestGeneration: ${_this.requestGeneration})';
  }
}

/// @nodoc
abstract mixin class $SearchStateCopyWith<$Res> {
  factory $SearchStateCopyWith(
    SearchState value,
    $Res Function(SearchState) _then,
  ) = _$SearchStateCopyWithImpl;
  @useResult
  $Res call({
    String query,
    SourceCode source,
    SearchStatus status,
    CatalogSearchPage? result,
    AppError? error,
    int page,
    bool hasMore,
    bool isLoadingMore,
    AppError? nextPageError,
    int requestGeneration,
  });

  $CatalogSearchPageCopyWith<$Res>? get result;
  $AppErrorCopyWith<$Res>? get error;
  $AppErrorCopyWith<$Res>? get nextPageError;
}

/// @nodoc
class _$SearchStateCopyWithImpl<$Res> implements $SearchStateCopyWith<$Res> {
  _$SearchStateCopyWithImpl(this._self, this._then);

  final SearchState _self;
  final $Res Function(SearchState) _then;

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? query = null,
    Object? source = null,
    Object? status = null,
    Object? result = freezed,
    Object? error = freezed,
    Object? page = null,
    Object? hasMore = null,
    Object? isLoadingMore = null,
    Object? nextPageError = freezed,
    Object? requestGeneration = null,
  }) {
    return _then(
      SearchState(
        query: null == query
            ? _self.query
            : query // ignore: cast_nullable_to_non_nullable
                  as String,
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as SearchStatus,
        result: freezed == result
            ? _self.result
            : result // ignore: cast_nullable_to_non_nullable
                  as CatalogSearchPage?,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as AppError?,
        page: null == page
            ? _self.page
            : page // ignore: cast_nullable_to_non_nullable
                  as int,
        hasMore: null == hasMore
            ? _self.hasMore
            : hasMore // ignore: cast_nullable_to_non_nullable
                  as bool,
        isLoadingMore: null == isLoadingMore
            ? _self.isLoadingMore
            : isLoadingMore // ignore: cast_nullable_to_non_nullable
                  as bool,
        nextPageError: freezed == nextPageError
            ? _self.nextPageError
            : nextPageError // ignore: cast_nullable_to_non_nullable
                  as AppError?,
        requestGeneration: null == requestGeneration
            ? _self.requestGeneration
            : requestGeneration // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $CatalogSearchPageCopyWith<$Res>? get result {
    if (_self.result == null) {
      return null;
    }

    return $CatalogSearchPageCopyWith<$Res>(_self.result!, (value) {
      return _then(_self.copyWith(result: value));
    });
  }

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AppErrorCopyWith<$Res>? get error {
    if (_self.error == null) {
      return null;
    }

    return $AppErrorCopyWith<$Res>(_self.error!, (value) {
      return _then(_self.copyWith(error: value));
    });
  }

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AppErrorCopyWith<$Res>? get nextPageError {
    if (_self.nextPageError == null) {
      return null;
    }

    return $AppErrorCopyWith<$Res>(_self.nextPageError!, (value) {
      return _then(_self.copyWith(nextPageError: value));
    });
  }
}

/// Adds pattern-matching-related methods to [SearchState].
extension SearchStatePatterns on SearchState {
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
    TResult Function(_SearchState value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SearchState() when $default != null:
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
    TResult Function(_SearchState value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SearchState():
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
    TResult? Function(_SearchState value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SearchState() when $default != null:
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
      String query,
      SourceCode source,
      SearchStatus status,
      CatalogSearchPage? result,
      AppError? error,
      int page,
      bool hasMore,
      bool isLoadingMore,
      AppError? nextPageError,
      int requestGeneration,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SearchState() when $default != null:
        return $default(
          _that.query,
          _that.source,
          _that.status,
          _that.result,
          _that.error,
          _that.page,
          _that.hasMore,
          _that.isLoadingMore,
          _that.nextPageError,
          _that.requestGeneration,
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
      String query,
      SourceCode source,
      SearchStatus status,
      CatalogSearchPage? result,
      AppError? error,
      int page,
      bool hasMore,
      bool isLoadingMore,
      AppError? nextPageError,
      int requestGeneration,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SearchState():
        return $default(
          _that.query,
          _that.source,
          _that.status,
          _that.result,
          _that.error,
          _that.page,
          _that.hasMore,
          _that.isLoadingMore,
          _that.nextPageError,
          _that.requestGeneration,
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
      String query,
      SourceCode source,
      SearchStatus status,
      CatalogSearchPage? result,
      AppError? error,
      int page,
      bool hasMore,
      bool isLoadingMore,
      AppError? nextPageError,
      int requestGeneration,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SearchState() when $default != null:
        return $default(
          _that.query,
          _that.source,
          _that.status,
          _that.result,
          _that.error,
          _that.page,
          _that.hasMore,
          _that.isLoadingMore,
          _that.nextPageError,
          _that.requestGeneration,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc

class _SearchState implements SearchState {
  const _SearchState({
    this.query = '',
    required this.source,
    this.status = SearchStatus.initial,
    this.result,
    this.error,
    this.page = 1,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.nextPageError,
    this.requestGeneration = 0,
  });

  @override
  @JsonKey()
  final String query;
  @override
  final SourceCode source;
  @override
  @JsonKey()
  final SearchStatus status;
  @override
  final CatalogSearchPage? result;
  @override
  final AppError? error;
  @override
  @JsonKey()
  final int page;
  @override
  @JsonKey()
  final bool hasMore;
  @override
  @JsonKey()
  final bool isLoadingMore;
  @override
  final AppError? nextPageError;
  @override
  @JsonKey()
  final int requestGeneration;

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SearchStateCopyWith<_SearchState> get copyWith =>
      __$SearchStateCopyWithImpl<_SearchState>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SearchState &&
            (identical(other.query, query) || other.query == query) &&
            (identical(other.source, source) || other.source == source) &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.result, result) || other.result == result) &&
            (identical(other.error, error) || other.error == error) &&
            (identical(other.page, page) || other.page == page) &&
            (identical(other.hasMore, hasMore) || other.hasMore == hasMore) &&
            (identical(other.isLoadingMore, isLoadingMore) ||
                other.isLoadingMore == isLoadingMore) &&
            (identical(other.nextPageError, nextPageError) ||
                other.nextPageError == nextPageError) &&
            (identical(other.requestGeneration, requestGeneration) ||
                other.requestGeneration == requestGeneration));
  }

  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      query,
      source,
      status,
      result,
      error,
      page,
      hasMore,
      isLoadingMore,
      nextPageError,
      requestGeneration,
    );
  }

  @override
  String toString() {
    return 'SearchState(query: $query, source: $source, status: $status, result: $result, error: $error, page: $page, hasMore: $hasMore, isLoadingMore: $isLoadingMore, nextPageError: $nextPageError, requestGeneration: $requestGeneration)';
  }
}

/// @nodoc
abstract mixin class _$SearchStateCopyWith<$Res>
    implements $SearchStateCopyWith<$Res> {
  factory _$SearchStateCopyWith(
    _SearchState value,
    $Res Function(_SearchState) _then,
  ) = __$SearchStateCopyWithImpl;
  @override
  @useResult
  $Res call({
    String query,
    SourceCode source,
    SearchStatus status,
    CatalogSearchPage? result,
    AppError? error,
    int page,
    bool hasMore,
    bool isLoadingMore,
    AppError? nextPageError,
    int requestGeneration,
  });

  @override
  $CatalogSearchPageCopyWith<$Res>? get result;
  @override
  $AppErrorCopyWith<$Res>? get error;
  @override
  $AppErrorCopyWith<$Res>? get nextPageError;
}

/// @nodoc
class __$SearchStateCopyWithImpl<$Res> implements _$SearchStateCopyWith<$Res> {
  __$SearchStateCopyWithImpl(this._self, this._then);

  final _SearchState _self;
  final $Res Function(_SearchState) _then;

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? query = null,
    Object? source = null,
    Object? status = null,
    Object? result = freezed,
    Object? error = freezed,
    Object? page = null,
    Object? hasMore = null,
    Object? isLoadingMore = null,
    Object? nextPageError = freezed,
    Object? requestGeneration = null,
  }) {
    return _then(
      _SearchState(
        query: null == query
            ? _self.query
            : query // ignore: cast_nullable_to_non_nullable
                  as String,
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as SourceCode,
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as SearchStatus,
        result: freezed == result
            ? _self.result
            : result // ignore: cast_nullable_to_non_nullable
                  as CatalogSearchPage?,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as AppError?,
        page: null == page
            ? _self.page
            : page // ignore: cast_nullable_to_non_nullable
                  as int,
        hasMore: null == hasMore
            ? _self.hasMore
            : hasMore // ignore: cast_nullable_to_non_nullable
                  as bool,
        isLoadingMore: null == isLoadingMore
            ? _self.isLoadingMore
            : isLoadingMore // ignore: cast_nullable_to_non_nullable
                  as bool,
        nextPageError: freezed == nextPageError
            ? _self.nextPageError
            : nextPageError // ignore: cast_nullable_to_non_nullable
                  as AppError?,
        requestGeneration: null == requestGeneration
            ? _self.requestGeneration
            : requestGeneration // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $CatalogSearchPageCopyWith<$Res>? get result {
    if (_self.result == null) {
      return null;
    }

    return $CatalogSearchPageCopyWith<$Res>(_self.result!, (value) {
      return _then(_self.copyWith(result: value));
    });
  }

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AppErrorCopyWith<$Res>? get error {
    if (_self.error == null) {
      return null;
    }

    return $AppErrorCopyWith<$Res>(_self.error!, (value) {
      return _then(_self.copyWith(error: value));
    });
  }

  /// Create a copy of SearchState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AppErrorCopyWith<$Res>? get nextPageError {
    if (_self.nextPageError == null) {
      return null;
    }

    return $AppErrorCopyWith<$Res>(_self.nextPageError!, (value) {
      return _then(_self.copyWith(nextPageError: value));
    });
  }
}
