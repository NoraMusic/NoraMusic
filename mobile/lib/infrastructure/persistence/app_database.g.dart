// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $SourceRecordsTable extends SourceRecords
    with TableInfo<$SourceRecordsTable, SourceRecordRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SourceRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scriptVersionMeta = const VerificationMeta(
    'scriptVersion',
  );
  @override
  late final GeneratedColumn<String> scriptVersion = GeneratedColumn<String>(
    'script_version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scriptSha256Meta = const VerificationMeta(
    'scriptSha256',
  );
  @override
  late final GeneratedColumn<String> scriptSha256 = GeneratedColumn<String>(
    'script_sha256',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scriptFileNameMeta = const VerificationMeta(
    'scriptFileName',
  );
  @override
  late final GeneratedColumn<String> scriptFileName = GeneratedColumn<String>(
    'script_file_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _importTypeMeta = const VerificationMeta(
    'importType',
  );
  @override
  late final GeneratedColumn<String> importType = GeneratedColumn<String>(
    'import_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _importedAtMeta = const VerificationMeta(
    'importedAt',
  );
  @override
  late final GeneratedColumn<int> importedAt = GeneratedColumn<int>(
    'imported_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _runtimeStatusMeta = const VerificationMeta(
    'runtimeStatus',
  );
  @override
  late final GeneratedColumn<String> runtimeStatus = GeneratedColumn<String>(
    'runtime_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _capabilitiesJsonMeta = const VerificationMeta(
    'capabilitiesJson',
  );
  @override
  late final GeneratedColumn<String> capabilitiesJson = GeneratedColumn<String>(
    'capabilities_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _runtimeGenerationMeta = const VerificationMeta(
    'runtimeGeneration',
  );
  @override
  late final GeneratedColumn<int> runtimeGeneration = GeneratedColumn<int>(
    'runtime_generation',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _activatedAtMeta = const VerificationMeta(
    'activatedAt',
  );
  @override
  late final GeneratedColumn<int> activatedAt = GeneratedColumn<int>(
    'activated_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastCheckedAtMeta = const VerificationMeta(
    'lastCheckedAt',
  );
  @override
  late final GeneratedColumn<int> lastCheckedAt = GeneratedColumn<int>(
    'last_checked_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _errorJsonMeta = const VerificationMeta(
    'errorJson',
  );
  @override
  late final GeneratedColumn<String> errorJson = GeneratedColumn<String>(
    'error_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    displayName,
    scriptVersion,
    scriptSha256,
    scriptFileName,
    importType,
    importedAt,
    runtimeStatus,
    capabilitiesJson,
    runtimeGeneration,
    activatedAt,
    lastCheckedAt,
    errorJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'source_records';
  @override
  VerificationContext validateIntegrity(
    Insertable<SourceRecordRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['display_name']!,
          _displayNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_displayNameMeta);
    }
    if (data.containsKey('script_version')) {
      context.handle(
        _scriptVersionMeta,
        scriptVersion.isAcceptableOrUnknown(
          data['script_version']!,
          _scriptVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_scriptVersionMeta);
    }
    if (data.containsKey('script_sha256')) {
      context.handle(
        _scriptSha256Meta,
        scriptSha256.isAcceptableOrUnknown(
          data['script_sha256']!,
          _scriptSha256Meta,
        ),
      );
    } else if (isInserting) {
      context.missing(_scriptSha256Meta);
    }
    if (data.containsKey('script_file_name')) {
      context.handle(
        _scriptFileNameMeta,
        scriptFileName.isAcceptableOrUnknown(
          data['script_file_name']!,
          _scriptFileNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_scriptFileNameMeta);
    }
    if (data.containsKey('import_type')) {
      context.handle(
        _importTypeMeta,
        importType.isAcceptableOrUnknown(data['import_type']!, _importTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_importTypeMeta);
    }
    if (data.containsKey('imported_at')) {
      context.handle(
        _importedAtMeta,
        importedAt.isAcceptableOrUnknown(data['imported_at']!, _importedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_importedAtMeta);
    }
    if (data.containsKey('runtime_status')) {
      context.handle(
        _runtimeStatusMeta,
        runtimeStatus.isAcceptableOrUnknown(
          data['runtime_status']!,
          _runtimeStatusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_runtimeStatusMeta);
    }
    if (data.containsKey('capabilities_json')) {
      context.handle(
        _capabilitiesJsonMeta,
        capabilitiesJson.isAcceptableOrUnknown(
          data['capabilities_json']!,
          _capabilitiesJsonMeta,
        ),
      );
    }
    if (data.containsKey('runtime_generation')) {
      context.handle(
        _runtimeGenerationMeta,
        runtimeGeneration.isAcceptableOrUnknown(
          data['runtime_generation']!,
          _runtimeGenerationMeta,
        ),
      );
    }
    if (data.containsKey('activated_at')) {
      context.handle(
        _activatedAtMeta,
        activatedAt.isAcceptableOrUnknown(
          data['activated_at']!,
          _activatedAtMeta,
        ),
      );
    }
    if (data.containsKey('last_checked_at')) {
      context.handle(
        _lastCheckedAtMeta,
        lastCheckedAt.isAcceptableOrUnknown(
          data['last_checked_at']!,
          _lastCheckedAtMeta,
        ),
      );
    }
    if (data.containsKey('error_json')) {
      context.handle(
        _errorJsonMeta,
        errorJson.isAcceptableOrUnknown(data['error_json']!, _errorJsonMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SourceRecordRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SourceRecordRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      )!,
      scriptVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}script_version'],
      )!,
      scriptSha256: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}script_sha256'],
      )!,
      scriptFileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}script_file_name'],
      )!,
      importType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}import_type'],
      )!,
      importedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}imported_at'],
      )!,
      runtimeStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}runtime_status'],
      )!,
      capabilitiesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}capabilities_json'],
      )!,
      runtimeGeneration: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}runtime_generation'],
      )!,
      activatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}activated_at'],
      ),
      lastCheckedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_checked_at'],
      ),
      errorJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_json'],
      ),
    );
  }

  @override
  $SourceRecordsTable createAlias(String alias) {
    return $SourceRecordsTable(attachedDatabase, alias);
  }
}

class SourceRecordRow extends DataClass implements Insertable<SourceRecordRow> {
  final String id;
  final String displayName;
  final String scriptVersion;
  final String scriptSha256;

  /// 宿主私有目录相对文件名，不含作者路径、不逃逸私有目录。
  final String scriptFileName;

  /// SourceImportType.name：localFile / url。
  final String importType;

  /// UTC 毫秒时间戳。
  final int importedAt;

  /// SourceRuntimeStatus.name：imported / initializing / ready / failed。
  final String runtimeStatus;

  /// `Map<SourceCode, SourceCapability>` 的 JSON 投影。
  final String capabilitiesJson;
  final int runtimeGeneration;
  final int? activatedAt;
  final int? lastCheckedAt;

  /// AppError 的 JSON 投影；failed 记录必须有值。
  final String? errorJson;
  const SourceRecordRow({
    required this.id,
    required this.displayName,
    required this.scriptVersion,
    required this.scriptSha256,
    required this.scriptFileName,
    required this.importType,
    required this.importedAt,
    required this.runtimeStatus,
    required this.capabilitiesJson,
    required this.runtimeGeneration,
    this.activatedAt,
    this.lastCheckedAt,
    this.errorJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['display_name'] = Variable<String>(displayName);
    map['script_version'] = Variable<String>(scriptVersion);
    map['script_sha256'] = Variable<String>(scriptSha256);
    map['script_file_name'] = Variable<String>(scriptFileName);
    map['import_type'] = Variable<String>(importType);
    map['imported_at'] = Variable<int>(importedAt);
    map['runtime_status'] = Variable<String>(runtimeStatus);
    map['capabilities_json'] = Variable<String>(capabilitiesJson);
    map['runtime_generation'] = Variable<int>(runtimeGeneration);
    if (!nullToAbsent || activatedAt != null) {
      map['activated_at'] = Variable<int>(activatedAt);
    }
    if (!nullToAbsent || lastCheckedAt != null) {
      map['last_checked_at'] = Variable<int>(lastCheckedAt);
    }
    if (!nullToAbsent || errorJson != null) {
      map['error_json'] = Variable<String>(errorJson);
    }
    return map;
  }

  SourceRecordsCompanion toCompanion(bool nullToAbsent) {
    return SourceRecordsCompanion(
      id: Value(id),
      displayName: Value(displayName),
      scriptVersion: Value(scriptVersion),
      scriptSha256: Value(scriptSha256),
      scriptFileName: Value(scriptFileName),
      importType: Value(importType),
      importedAt: Value(importedAt),
      runtimeStatus: Value(runtimeStatus),
      capabilitiesJson: Value(capabilitiesJson),
      runtimeGeneration: Value(runtimeGeneration),
      activatedAt: activatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(activatedAt),
      lastCheckedAt: lastCheckedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastCheckedAt),
      errorJson: errorJson == null && nullToAbsent
          ? const Value.absent()
          : Value(errorJson),
    );
  }

  factory SourceRecordRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SourceRecordRow(
      id: serializer.fromJson<String>(json['id']),
      displayName: serializer.fromJson<String>(json['displayName']),
      scriptVersion: serializer.fromJson<String>(json['scriptVersion']),
      scriptSha256: serializer.fromJson<String>(json['scriptSha256']),
      scriptFileName: serializer.fromJson<String>(json['scriptFileName']),
      importType: serializer.fromJson<String>(json['importType']),
      importedAt: serializer.fromJson<int>(json['importedAt']),
      runtimeStatus: serializer.fromJson<String>(json['runtimeStatus']),
      capabilitiesJson: serializer.fromJson<String>(json['capabilitiesJson']),
      runtimeGeneration: serializer.fromJson<int>(json['runtimeGeneration']),
      activatedAt: serializer.fromJson<int?>(json['activatedAt']),
      lastCheckedAt: serializer.fromJson<int?>(json['lastCheckedAt']),
      errorJson: serializer.fromJson<String?>(json['errorJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'displayName': serializer.toJson<String>(displayName),
      'scriptVersion': serializer.toJson<String>(scriptVersion),
      'scriptSha256': serializer.toJson<String>(scriptSha256),
      'scriptFileName': serializer.toJson<String>(scriptFileName),
      'importType': serializer.toJson<String>(importType),
      'importedAt': serializer.toJson<int>(importedAt),
      'runtimeStatus': serializer.toJson<String>(runtimeStatus),
      'capabilitiesJson': serializer.toJson<String>(capabilitiesJson),
      'runtimeGeneration': serializer.toJson<int>(runtimeGeneration),
      'activatedAt': serializer.toJson<int?>(activatedAt),
      'lastCheckedAt': serializer.toJson<int?>(lastCheckedAt),
      'errorJson': serializer.toJson<String?>(errorJson),
    };
  }

  SourceRecordRow copyWith({
    String? id,
    String? displayName,
    String? scriptVersion,
    String? scriptSha256,
    String? scriptFileName,
    String? importType,
    int? importedAt,
    String? runtimeStatus,
    String? capabilitiesJson,
    int? runtimeGeneration,
    Value<int?> activatedAt = const Value.absent(),
    Value<int?> lastCheckedAt = const Value.absent(),
    Value<String?> errorJson = const Value.absent(),
  }) => SourceRecordRow(
    id: id ?? this.id,
    displayName: displayName ?? this.displayName,
    scriptVersion: scriptVersion ?? this.scriptVersion,
    scriptSha256: scriptSha256 ?? this.scriptSha256,
    scriptFileName: scriptFileName ?? this.scriptFileName,
    importType: importType ?? this.importType,
    importedAt: importedAt ?? this.importedAt,
    runtimeStatus: runtimeStatus ?? this.runtimeStatus,
    capabilitiesJson: capabilitiesJson ?? this.capabilitiesJson,
    runtimeGeneration: runtimeGeneration ?? this.runtimeGeneration,
    activatedAt: activatedAt.present ? activatedAt.value : this.activatedAt,
    lastCheckedAt: lastCheckedAt.present
        ? lastCheckedAt.value
        : this.lastCheckedAt,
    errorJson: errorJson.present ? errorJson.value : this.errorJson,
  );
  SourceRecordRow copyWithCompanion(SourceRecordsCompanion data) {
    return SourceRecordRow(
      id: data.id.present ? data.id.value : this.id,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      scriptVersion: data.scriptVersion.present
          ? data.scriptVersion.value
          : this.scriptVersion,
      scriptSha256: data.scriptSha256.present
          ? data.scriptSha256.value
          : this.scriptSha256,
      scriptFileName: data.scriptFileName.present
          ? data.scriptFileName.value
          : this.scriptFileName,
      importType: data.importType.present
          ? data.importType.value
          : this.importType,
      importedAt: data.importedAt.present
          ? data.importedAt.value
          : this.importedAt,
      runtimeStatus: data.runtimeStatus.present
          ? data.runtimeStatus.value
          : this.runtimeStatus,
      capabilitiesJson: data.capabilitiesJson.present
          ? data.capabilitiesJson.value
          : this.capabilitiesJson,
      runtimeGeneration: data.runtimeGeneration.present
          ? data.runtimeGeneration.value
          : this.runtimeGeneration,
      activatedAt: data.activatedAt.present
          ? data.activatedAt.value
          : this.activatedAt,
      lastCheckedAt: data.lastCheckedAt.present
          ? data.lastCheckedAt.value
          : this.lastCheckedAt,
      errorJson: data.errorJson.present ? data.errorJson.value : this.errorJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SourceRecordRow(')
          ..write('id: $id, ')
          ..write('displayName: $displayName, ')
          ..write('scriptVersion: $scriptVersion, ')
          ..write('scriptSha256: $scriptSha256, ')
          ..write('scriptFileName: $scriptFileName, ')
          ..write('importType: $importType, ')
          ..write('importedAt: $importedAt, ')
          ..write('runtimeStatus: $runtimeStatus, ')
          ..write('capabilitiesJson: $capabilitiesJson, ')
          ..write('runtimeGeneration: $runtimeGeneration, ')
          ..write('activatedAt: $activatedAt, ')
          ..write('lastCheckedAt: $lastCheckedAt, ')
          ..write('errorJson: $errorJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    displayName,
    scriptVersion,
    scriptSha256,
    scriptFileName,
    importType,
    importedAt,
    runtimeStatus,
    capabilitiesJson,
    runtimeGeneration,
    activatedAt,
    lastCheckedAt,
    errorJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SourceRecordRow &&
          other.id == this.id &&
          other.displayName == this.displayName &&
          other.scriptVersion == this.scriptVersion &&
          other.scriptSha256 == this.scriptSha256 &&
          other.scriptFileName == this.scriptFileName &&
          other.importType == this.importType &&
          other.importedAt == this.importedAt &&
          other.runtimeStatus == this.runtimeStatus &&
          other.capabilitiesJson == this.capabilitiesJson &&
          other.runtimeGeneration == this.runtimeGeneration &&
          other.activatedAt == this.activatedAt &&
          other.lastCheckedAt == this.lastCheckedAt &&
          other.errorJson == this.errorJson);
}

class SourceRecordsCompanion extends UpdateCompanion<SourceRecordRow> {
  final Value<String> id;
  final Value<String> displayName;
  final Value<String> scriptVersion;
  final Value<String> scriptSha256;
  final Value<String> scriptFileName;
  final Value<String> importType;
  final Value<int> importedAt;
  final Value<String> runtimeStatus;
  final Value<String> capabilitiesJson;
  final Value<int> runtimeGeneration;
  final Value<int?> activatedAt;
  final Value<int?> lastCheckedAt;
  final Value<String?> errorJson;
  final Value<int> rowid;
  const SourceRecordsCompanion({
    this.id = const Value.absent(),
    this.displayName = const Value.absent(),
    this.scriptVersion = const Value.absent(),
    this.scriptSha256 = const Value.absent(),
    this.scriptFileName = const Value.absent(),
    this.importType = const Value.absent(),
    this.importedAt = const Value.absent(),
    this.runtimeStatus = const Value.absent(),
    this.capabilitiesJson = const Value.absent(),
    this.runtimeGeneration = const Value.absent(),
    this.activatedAt = const Value.absent(),
    this.lastCheckedAt = const Value.absent(),
    this.errorJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SourceRecordsCompanion.insert({
    required String id,
    required String displayName,
    required String scriptVersion,
    required String scriptSha256,
    required String scriptFileName,
    required String importType,
    required int importedAt,
    required String runtimeStatus,
    this.capabilitiesJson = const Value.absent(),
    this.runtimeGeneration = const Value.absent(),
    this.activatedAt = const Value.absent(),
    this.lastCheckedAt = const Value.absent(),
    this.errorJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       displayName = Value(displayName),
       scriptVersion = Value(scriptVersion),
       scriptSha256 = Value(scriptSha256),
       scriptFileName = Value(scriptFileName),
       importType = Value(importType),
       importedAt = Value(importedAt),
       runtimeStatus = Value(runtimeStatus);
  static Insertable<SourceRecordRow> custom({
    Expression<String>? id,
    Expression<String>? displayName,
    Expression<String>? scriptVersion,
    Expression<String>? scriptSha256,
    Expression<String>? scriptFileName,
    Expression<String>? importType,
    Expression<int>? importedAt,
    Expression<String>? runtimeStatus,
    Expression<String>? capabilitiesJson,
    Expression<int>? runtimeGeneration,
    Expression<int>? activatedAt,
    Expression<int>? lastCheckedAt,
    Expression<String>? errorJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (displayName != null) 'display_name': displayName,
      if (scriptVersion != null) 'script_version': scriptVersion,
      if (scriptSha256 != null) 'script_sha256': scriptSha256,
      if (scriptFileName != null) 'script_file_name': scriptFileName,
      if (importType != null) 'import_type': importType,
      if (importedAt != null) 'imported_at': importedAt,
      if (runtimeStatus != null) 'runtime_status': runtimeStatus,
      if (capabilitiesJson != null) 'capabilities_json': capabilitiesJson,
      if (runtimeGeneration != null) 'runtime_generation': runtimeGeneration,
      if (activatedAt != null) 'activated_at': activatedAt,
      if (lastCheckedAt != null) 'last_checked_at': lastCheckedAt,
      if (errorJson != null) 'error_json': errorJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SourceRecordsCompanion copyWith({
    Value<String>? id,
    Value<String>? displayName,
    Value<String>? scriptVersion,
    Value<String>? scriptSha256,
    Value<String>? scriptFileName,
    Value<String>? importType,
    Value<int>? importedAt,
    Value<String>? runtimeStatus,
    Value<String>? capabilitiesJson,
    Value<int>? runtimeGeneration,
    Value<int?>? activatedAt,
    Value<int?>? lastCheckedAt,
    Value<String?>? errorJson,
    Value<int>? rowid,
  }) {
    return SourceRecordsCompanion(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      scriptVersion: scriptVersion ?? this.scriptVersion,
      scriptSha256: scriptSha256 ?? this.scriptSha256,
      scriptFileName: scriptFileName ?? this.scriptFileName,
      importType: importType ?? this.importType,
      importedAt: importedAt ?? this.importedAt,
      runtimeStatus: runtimeStatus ?? this.runtimeStatus,
      capabilitiesJson: capabilitiesJson ?? this.capabilitiesJson,
      runtimeGeneration: runtimeGeneration ?? this.runtimeGeneration,
      activatedAt: activatedAt ?? this.activatedAt,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      errorJson: errorJson ?? this.errorJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (scriptVersion.present) {
      map['script_version'] = Variable<String>(scriptVersion.value);
    }
    if (scriptSha256.present) {
      map['script_sha256'] = Variable<String>(scriptSha256.value);
    }
    if (scriptFileName.present) {
      map['script_file_name'] = Variable<String>(scriptFileName.value);
    }
    if (importType.present) {
      map['import_type'] = Variable<String>(importType.value);
    }
    if (importedAt.present) {
      map['imported_at'] = Variable<int>(importedAt.value);
    }
    if (runtimeStatus.present) {
      map['runtime_status'] = Variable<String>(runtimeStatus.value);
    }
    if (capabilitiesJson.present) {
      map['capabilities_json'] = Variable<String>(capabilitiesJson.value);
    }
    if (runtimeGeneration.present) {
      map['runtime_generation'] = Variable<int>(runtimeGeneration.value);
    }
    if (activatedAt.present) {
      map['activated_at'] = Variable<int>(activatedAt.value);
    }
    if (lastCheckedAt.present) {
      map['last_checked_at'] = Variable<int>(lastCheckedAt.value);
    }
    if (errorJson.present) {
      map['error_json'] = Variable<String>(errorJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SourceRecordsCompanion(')
          ..write('id: $id, ')
          ..write('displayName: $displayName, ')
          ..write('scriptVersion: $scriptVersion, ')
          ..write('scriptSha256: $scriptSha256, ')
          ..write('scriptFileName: $scriptFileName, ')
          ..write('importType: $importType, ')
          ..write('importedAt: $importedAt, ')
          ..write('runtimeStatus: $runtimeStatus, ')
          ..write('capabilitiesJson: $capabilitiesJson, ')
          ..write('runtimeGeneration: $runtimeGeneration, ')
          ..write('activatedAt: $activatedAt, ')
          ..write('lastCheckedAt: $lastCheckedAt, ')
          ..write('errorJson: $errorJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CatalogCachesTable extends CatalogCaches
    with TableInfo<$CatalogCachesTable, CatalogCacheRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CatalogCachesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _cacheKeyMeta = const VerificationMeta(
    'cacheKey',
  );
  @override
  late final GeneratedColumn<String> cacheKey = GeneratedColumn<String>(
    'cache_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _platformCodeMeta = const VerificationMeta(
    'platformCode',
  );
  @override
  late final GeneratedColumn<String> platformCode = GeneratedColumn<String>(
    'platform_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _adapterVersionMeta = const VerificationMeta(
    'adapterVersion',
  );
  @override
  late final GeneratedColumn<String> adapterVersion = GeneratedColumn<String>(
    'adapter_version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _resourceTypeMeta = const VerificationMeta(
    'resourceType',
  );
  @override
  late final GeneratedColumn<String> resourceType = GeneratedColumn<String>(
    'resource_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _varyFingerprintMeta = const VerificationMeta(
    'varyFingerprint',
  );
  @override
  late final GeneratedColumn<String> varyFingerprint = GeneratedColumn<String>(
    'vary_fingerprint',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _headersJsonMeta = const VerificationMeta(
    'headersJson',
  );
  @override
  late final GeneratedColumn<String> headersJson = GeneratedColumn<String>(
    'headers_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fetchedAtMeta = const VerificationMeta(
    'fetchedAt',
  );
  @override
  late final GeneratedColumn<int> fetchedAt = GeneratedColumn<int>(
    'fetched_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastValidatedAtMeta = const VerificationMeta(
    'lastValidatedAt',
  );
  @override
  late final GeneratedColumn<int> lastValidatedAt = GeneratedColumn<int>(
    'last_validated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _expiresAtMeta = const VerificationMeta(
    'expiresAt',
  );
  @override
  late final GeneratedColumn<int> expiresAt = GeneratedColumn<int>(
    'expires_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _byteSizeMeta = const VerificationMeta(
    'byteSize',
  );
  @override
  late final GeneratedColumn<int> byteSize = GeneratedColumn<int>(
    'byte_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _accessCountMeta = const VerificationMeta(
    'accessCount',
  );
  @override
  late final GeneratedColumn<int> accessCount = GeneratedColumn<int>(
    'access_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _lastAccessedAtMeta = const VerificationMeta(
    'lastAccessedAt',
  );
  @override
  late final GeneratedColumn<int> lastAccessedAt = GeneratedColumn<int>(
    'last_accessed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    cacheKey,
    platformCode,
    adapterVersion,
    resourceType,
    varyFingerprint,
    body,
    headersJson,
    fetchedAt,
    lastValidatedAt,
    expiresAt,
    byteSize,
    accessCount,
    lastAccessedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'catalog_caches';
  @override
  VerificationContext validateIntegrity(
    Insertable<CatalogCacheRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('cache_key')) {
      context.handle(
        _cacheKeyMeta,
        cacheKey.isAcceptableOrUnknown(data['cache_key']!, _cacheKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_cacheKeyMeta);
    }
    if (data.containsKey('platform_code')) {
      context.handle(
        _platformCodeMeta,
        platformCode.isAcceptableOrUnknown(
          data['platform_code']!,
          _platformCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_platformCodeMeta);
    }
    if (data.containsKey('adapter_version')) {
      context.handle(
        _adapterVersionMeta,
        adapterVersion.isAcceptableOrUnknown(
          data['adapter_version']!,
          _adapterVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_adapterVersionMeta);
    }
    if (data.containsKey('resource_type')) {
      context.handle(
        _resourceTypeMeta,
        resourceType.isAcceptableOrUnknown(
          data['resource_type']!,
          _resourceTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_resourceTypeMeta);
    }
    if (data.containsKey('vary_fingerprint')) {
      context.handle(
        _varyFingerprintMeta,
        varyFingerprint.isAcceptableOrUnknown(
          data['vary_fingerprint']!,
          _varyFingerprintMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_varyFingerprintMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('headers_json')) {
      context.handle(
        _headersJsonMeta,
        headersJson.isAcceptableOrUnknown(
          data['headers_json']!,
          _headersJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_headersJsonMeta);
    }
    if (data.containsKey('fetched_at')) {
      context.handle(
        _fetchedAtMeta,
        fetchedAt.isAcceptableOrUnknown(data['fetched_at']!, _fetchedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_fetchedAtMeta);
    }
    if (data.containsKey('last_validated_at')) {
      context.handle(
        _lastValidatedAtMeta,
        lastValidatedAt.isAcceptableOrUnknown(
          data['last_validated_at']!,
          _lastValidatedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastValidatedAtMeta);
    }
    if (data.containsKey('expires_at')) {
      context.handle(
        _expiresAtMeta,
        expiresAt.isAcceptableOrUnknown(data['expires_at']!, _expiresAtMeta),
      );
    } else if (isInserting) {
      context.missing(_expiresAtMeta);
    }
    if (data.containsKey('byte_size')) {
      context.handle(
        _byteSizeMeta,
        byteSize.isAcceptableOrUnknown(data['byte_size']!, _byteSizeMeta),
      );
    }
    if (data.containsKey('access_count')) {
      context.handle(
        _accessCountMeta,
        accessCount.isAcceptableOrUnknown(
          data['access_count']!,
          _accessCountMeta,
        ),
      );
    }
    if (data.containsKey('last_accessed_at')) {
      context.handle(
        _lastAccessedAtMeta,
        lastAccessedAt.isAcceptableOrUnknown(
          data['last_accessed_at']!,
          _lastAccessedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {cacheKey};
  @override
  CatalogCacheRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CatalogCacheRow(
      cacheKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cache_key'],
      )!,
      platformCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform_code'],
      )!,
      adapterVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}adapter_version'],
      )!,
      resourceType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}resource_type'],
      )!,
      varyFingerprint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}vary_fingerprint'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      headersJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}headers_json'],
      )!,
      fetchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fetched_at'],
      )!,
      lastValidatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_validated_at'],
      )!,
      expiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}expires_at'],
      )!,
      byteSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}byte_size'],
      )!,
      accessCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}access_count'],
      )!,
      lastAccessedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_accessed_at'],
      )!,
    );
  }

  @override
  $CatalogCachesTable createAlias(String alias) {
    return $CatalogCachesTable(attachedDatabase, alias);
  }
}

class CatalogCacheRow extends DataClass implements Insertable<CatalogCacheRow> {
  /// 唯一缓存键（含平台 / 资源 / vary 维度），主键。
  final String cacheKey;

  /// 平台编码。
  final String platformCode;

  /// 生成该响应的适配器版本，版本升级即缓存失效。
  final String adapterVersion;

  /// 资源类型（目录等投影类别），键的组成维度之一。
  final String resourceType;

  /// 影响响应内容的可变参数指纹，用于区分同键不同 vary 的响应。
  final String varyFingerprint;

  /// 响应体原文。
  final String body;

  /// 响应头的 JSON 投影。
  final String headersJson;

  /// 首次抓取时间，UTC 毫秒。
  final int fetchedAt;

  /// 最近一次校验（命中确认仍有效）时间，UTC 毫秒。
  final int lastValidatedAt;

  /// 上次验证后可直接使用的期限，UTC 毫秒。仓库按资源类型计算旧条目的期限。
  final int expiresAt;

  /// 序列化字节大小，用于缓存请求预算统计。
  final int byteSize;

  /// 累计访问次数，用于诊断。
  final int accessCount;

  /// 最近访问时间，UTC 毫秒，用于 LRU 淘汰排序。
  final int lastAccessedAt;
  const CatalogCacheRow({
    required this.cacheKey,
    required this.platformCode,
    required this.adapterVersion,
    required this.resourceType,
    required this.varyFingerprint,
    required this.body,
    required this.headersJson,
    required this.fetchedAt,
    required this.lastValidatedAt,
    required this.expiresAt,
    required this.byteSize,
    required this.accessCount,
    required this.lastAccessedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['cache_key'] = Variable<String>(cacheKey);
    map['platform_code'] = Variable<String>(platformCode);
    map['adapter_version'] = Variable<String>(adapterVersion);
    map['resource_type'] = Variable<String>(resourceType);
    map['vary_fingerprint'] = Variable<String>(varyFingerprint);
    map['body'] = Variable<String>(body);
    map['headers_json'] = Variable<String>(headersJson);
    map['fetched_at'] = Variable<int>(fetchedAt);
    map['last_validated_at'] = Variable<int>(lastValidatedAt);
    map['expires_at'] = Variable<int>(expiresAt);
    map['byte_size'] = Variable<int>(byteSize);
    map['access_count'] = Variable<int>(accessCount);
    map['last_accessed_at'] = Variable<int>(lastAccessedAt);
    return map;
  }

  CatalogCachesCompanion toCompanion(bool nullToAbsent) {
    return CatalogCachesCompanion(
      cacheKey: Value(cacheKey),
      platformCode: Value(platformCode),
      adapterVersion: Value(adapterVersion),
      resourceType: Value(resourceType),
      varyFingerprint: Value(varyFingerprint),
      body: Value(body),
      headersJson: Value(headersJson),
      fetchedAt: Value(fetchedAt),
      lastValidatedAt: Value(lastValidatedAt),
      expiresAt: Value(expiresAt),
      byteSize: Value(byteSize),
      accessCount: Value(accessCount),
      lastAccessedAt: Value(lastAccessedAt),
    );
  }

  factory CatalogCacheRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CatalogCacheRow(
      cacheKey: serializer.fromJson<String>(json['cacheKey']),
      platformCode: serializer.fromJson<String>(json['platformCode']),
      adapterVersion: serializer.fromJson<String>(json['adapterVersion']),
      resourceType: serializer.fromJson<String>(json['resourceType']),
      varyFingerprint: serializer.fromJson<String>(json['varyFingerprint']),
      body: serializer.fromJson<String>(json['body']),
      headersJson: serializer.fromJson<String>(json['headersJson']),
      fetchedAt: serializer.fromJson<int>(json['fetchedAt']),
      lastValidatedAt: serializer.fromJson<int>(json['lastValidatedAt']),
      expiresAt: serializer.fromJson<int>(json['expiresAt']),
      byteSize: serializer.fromJson<int>(json['byteSize']),
      accessCount: serializer.fromJson<int>(json['accessCount']),
      lastAccessedAt: serializer.fromJson<int>(json['lastAccessedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'cacheKey': serializer.toJson<String>(cacheKey),
      'platformCode': serializer.toJson<String>(platformCode),
      'adapterVersion': serializer.toJson<String>(adapterVersion),
      'resourceType': serializer.toJson<String>(resourceType),
      'varyFingerprint': serializer.toJson<String>(varyFingerprint),
      'body': serializer.toJson<String>(body),
      'headersJson': serializer.toJson<String>(headersJson),
      'fetchedAt': serializer.toJson<int>(fetchedAt),
      'lastValidatedAt': serializer.toJson<int>(lastValidatedAt),
      'expiresAt': serializer.toJson<int>(expiresAt),
      'byteSize': serializer.toJson<int>(byteSize),
      'accessCount': serializer.toJson<int>(accessCount),
      'lastAccessedAt': serializer.toJson<int>(lastAccessedAt),
    };
  }

  CatalogCacheRow copyWith({
    String? cacheKey,
    String? platformCode,
    String? adapterVersion,
    String? resourceType,
    String? varyFingerprint,
    String? body,
    String? headersJson,
    int? fetchedAt,
    int? lastValidatedAt,
    int? expiresAt,
    int? byteSize,
    int? accessCount,
    int? lastAccessedAt,
  }) => CatalogCacheRow(
    cacheKey: cacheKey ?? this.cacheKey,
    platformCode: platformCode ?? this.platformCode,
    adapterVersion: adapterVersion ?? this.adapterVersion,
    resourceType: resourceType ?? this.resourceType,
    varyFingerprint: varyFingerprint ?? this.varyFingerprint,
    body: body ?? this.body,
    headersJson: headersJson ?? this.headersJson,
    fetchedAt: fetchedAt ?? this.fetchedAt,
    lastValidatedAt: lastValidatedAt ?? this.lastValidatedAt,
    expiresAt: expiresAt ?? this.expiresAt,
    byteSize: byteSize ?? this.byteSize,
    accessCount: accessCount ?? this.accessCount,
    lastAccessedAt: lastAccessedAt ?? this.lastAccessedAt,
  );
  CatalogCacheRow copyWithCompanion(CatalogCachesCompanion data) {
    return CatalogCacheRow(
      cacheKey: data.cacheKey.present ? data.cacheKey.value : this.cacheKey,
      platformCode: data.platformCode.present
          ? data.platformCode.value
          : this.platformCode,
      adapterVersion: data.adapterVersion.present
          ? data.adapterVersion.value
          : this.adapterVersion,
      resourceType: data.resourceType.present
          ? data.resourceType.value
          : this.resourceType,
      varyFingerprint: data.varyFingerprint.present
          ? data.varyFingerprint.value
          : this.varyFingerprint,
      body: data.body.present ? data.body.value : this.body,
      headersJson: data.headersJson.present
          ? data.headersJson.value
          : this.headersJson,
      fetchedAt: data.fetchedAt.present ? data.fetchedAt.value : this.fetchedAt,
      lastValidatedAt: data.lastValidatedAt.present
          ? data.lastValidatedAt.value
          : this.lastValidatedAt,
      expiresAt: data.expiresAt.present ? data.expiresAt.value : this.expiresAt,
      byteSize: data.byteSize.present ? data.byteSize.value : this.byteSize,
      accessCount: data.accessCount.present
          ? data.accessCount.value
          : this.accessCount,
      lastAccessedAt: data.lastAccessedAt.present
          ? data.lastAccessedAt.value
          : this.lastAccessedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CatalogCacheRow(')
          ..write('cacheKey: $cacheKey, ')
          ..write('platformCode: $platformCode, ')
          ..write('adapterVersion: $adapterVersion, ')
          ..write('resourceType: $resourceType, ')
          ..write('varyFingerprint: $varyFingerprint, ')
          ..write('body: $body, ')
          ..write('headersJson: $headersJson, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('lastValidatedAt: $lastValidatedAt, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('byteSize: $byteSize, ')
          ..write('accessCount: $accessCount, ')
          ..write('lastAccessedAt: $lastAccessedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    cacheKey,
    platformCode,
    adapterVersion,
    resourceType,
    varyFingerprint,
    body,
    headersJson,
    fetchedAt,
    lastValidatedAt,
    expiresAt,
    byteSize,
    accessCount,
    lastAccessedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CatalogCacheRow &&
          other.cacheKey == this.cacheKey &&
          other.platformCode == this.platformCode &&
          other.adapterVersion == this.adapterVersion &&
          other.resourceType == this.resourceType &&
          other.varyFingerprint == this.varyFingerprint &&
          other.body == this.body &&
          other.headersJson == this.headersJson &&
          other.fetchedAt == this.fetchedAt &&
          other.lastValidatedAt == this.lastValidatedAt &&
          other.expiresAt == this.expiresAt &&
          other.byteSize == this.byteSize &&
          other.accessCount == this.accessCount &&
          other.lastAccessedAt == this.lastAccessedAt);
}

class CatalogCachesCompanion extends UpdateCompanion<CatalogCacheRow> {
  final Value<String> cacheKey;
  final Value<String> platformCode;
  final Value<String> adapterVersion;
  final Value<String> resourceType;
  final Value<String> varyFingerprint;
  final Value<String> body;
  final Value<String> headersJson;
  final Value<int> fetchedAt;
  final Value<int> lastValidatedAt;
  final Value<int> expiresAt;
  final Value<int> byteSize;
  final Value<int> accessCount;
  final Value<int> lastAccessedAt;
  final Value<int> rowid;
  const CatalogCachesCompanion({
    this.cacheKey = const Value.absent(),
    this.platformCode = const Value.absent(),
    this.adapterVersion = const Value.absent(),
    this.resourceType = const Value.absent(),
    this.varyFingerprint = const Value.absent(),
    this.body = const Value.absent(),
    this.headersJson = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.lastValidatedAt = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.byteSize = const Value.absent(),
    this.accessCount = const Value.absent(),
    this.lastAccessedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CatalogCachesCompanion.insert({
    required String cacheKey,
    required String platformCode,
    required String adapterVersion,
    required String resourceType,
    required String varyFingerprint,
    required String body,
    required String headersJson,
    required int fetchedAt,
    required int lastValidatedAt,
    required int expiresAt,
    this.byteSize = const Value.absent(),
    this.accessCount = const Value.absent(),
    this.lastAccessedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : cacheKey = Value(cacheKey),
       platformCode = Value(platformCode),
       adapterVersion = Value(adapterVersion),
       resourceType = Value(resourceType),
       varyFingerprint = Value(varyFingerprint),
       body = Value(body),
       headersJson = Value(headersJson),
       fetchedAt = Value(fetchedAt),
       lastValidatedAt = Value(lastValidatedAt),
       expiresAt = Value(expiresAt);
  static Insertable<CatalogCacheRow> custom({
    Expression<String>? cacheKey,
    Expression<String>? platformCode,
    Expression<String>? adapterVersion,
    Expression<String>? resourceType,
    Expression<String>? varyFingerprint,
    Expression<String>? body,
    Expression<String>? headersJson,
    Expression<int>? fetchedAt,
    Expression<int>? lastValidatedAt,
    Expression<int>? expiresAt,
    Expression<int>? byteSize,
    Expression<int>? accessCount,
    Expression<int>? lastAccessedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (cacheKey != null) 'cache_key': cacheKey,
      if (platformCode != null) 'platform_code': platformCode,
      if (adapterVersion != null) 'adapter_version': adapterVersion,
      if (resourceType != null) 'resource_type': resourceType,
      if (varyFingerprint != null) 'vary_fingerprint': varyFingerprint,
      if (body != null) 'body': body,
      if (headersJson != null) 'headers_json': headersJson,
      if (fetchedAt != null) 'fetched_at': fetchedAt,
      if (lastValidatedAt != null) 'last_validated_at': lastValidatedAt,
      if (expiresAt != null) 'expires_at': expiresAt,
      if (byteSize != null) 'byte_size': byteSize,
      if (accessCount != null) 'access_count': accessCount,
      if (lastAccessedAt != null) 'last_accessed_at': lastAccessedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CatalogCachesCompanion copyWith({
    Value<String>? cacheKey,
    Value<String>? platformCode,
    Value<String>? adapterVersion,
    Value<String>? resourceType,
    Value<String>? varyFingerprint,
    Value<String>? body,
    Value<String>? headersJson,
    Value<int>? fetchedAt,
    Value<int>? lastValidatedAt,
    Value<int>? expiresAt,
    Value<int>? byteSize,
    Value<int>? accessCount,
    Value<int>? lastAccessedAt,
    Value<int>? rowid,
  }) {
    return CatalogCachesCompanion(
      cacheKey: cacheKey ?? this.cacheKey,
      platformCode: platformCode ?? this.platformCode,
      adapterVersion: adapterVersion ?? this.adapterVersion,
      resourceType: resourceType ?? this.resourceType,
      varyFingerprint: varyFingerprint ?? this.varyFingerprint,
      body: body ?? this.body,
      headersJson: headersJson ?? this.headersJson,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      lastValidatedAt: lastValidatedAt ?? this.lastValidatedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      byteSize: byteSize ?? this.byteSize,
      accessCount: accessCount ?? this.accessCount,
      lastAccessedAt: lastAccessedAt ?? this.lastAccessedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (cacheKey.present) {
      map['cache_key'] = Variable<String>(cacheKey.value);
    }
    if (platformCode.present) {
      map['platform_code'] = Variable<String>(platformCode.value);
    }
    if (adapterVersion.present) {
      map['adapter_version'] = Variable<String>(adapterVersion.value);
    }
    if (resourceType.present) {
      map['resource_type'] = Variable<String>(resourceType.value);
    }
    if (varyFingerprint.present) {
      map['vary_fingerprint'] = Variable<String>(varyFingerprint.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (headersJson.present) {
      map['headers_json'] = Variable<String>(headersJson.value);
    }
    if (fetchedAt.present) {
      map['fetched_at'] = Variable<int>(fetchedAt.value);
    }
    if (lastValidatedAt.present) {
      map['last_validated_at'] = Variable<int>(lastValidatedAt.value);
    }
    if (expiresAt.present) {
      map['expires_at'] = Variable<int>(expiresAt.value);
    }
    if (byteSize.present) {
      map['byte_size'] = Variable<int>(byteSize.value);
    }
    if (accessCount.present) {
      map['access_count'] = Variable<int>(accessCount.value);
    }
    if (lastAccessedAt.present) {
      map['last_accessed_at'] = Variable<int>(lastAccessedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CatalogCachesCompanion(')
          ..write('cacheKey: $cacheKey, ')
          ..write('platformCode: $platformCode, ')
          ..write('adapterVersion: $adapterVersion, ')
          ..write('resourceType: $resourceType, ')
          ..write('varyFingerprint: $varyFingerprint, ')
          ..write('body: $body, ')
          ..write('headersJson: $headersJson, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('lastValidatedAt: $lastValidatedAt, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('byteSize: $byteSize, ')
          ..write('accessCount: $accessCount, ')
          ..write('lastAccessedAt: $lastAccessedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CacheSettingsTable extends CacheSettings
    with TableInfo<$CacheSettingsTable, CacheSetting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CacheSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _maxBytesMeta = const VerificationMeta(
    'maxBytes',
  );
  @override
  late final GeneratedColumn<int> maxBytes = GeneratedColumn<int>(
    'max_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(4 * 1024 * 1024 * 1024),
  );
  @override
  List<GeneratedColumn> get $columns => [id, maxBytes];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cache_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<CacheSetting> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('max_bytes')) {
      context.handle(
        _maxBytesMeta,
        maxBytes.isAcceptableOrUnknown(data['max_bytes']!, _maxBytesMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CacheSetting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CacheSetting(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      maxBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}max_bytes'],
      )!,
    );
  }

  @override
  $CacheSettingsTable createAlias(String alias) {
    return $CacheSettingsTable(attachedDatabase, alias);
  }
}

class CacheSetting extends DataClass implements Insertable<CacheSetting> {
  /// 单行标识，固定取 1，作主键。
  final int id;

  /// 缓存总字节上限，默认 4 GiB。
  final int maxBytes;
  const CacheSetting({required this.id, required this.maxBytes});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['max_bytes'] = Variable<int>(maxBytes);
    return map;
  }

  CacheSettingsCompanion toCompanion(bool nullToAbsent) {
    return CacheSettingsCompanion(id: Value(id), maxBytes: Value(maxBytes));
  }

  factory CacheSetting.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CacheSetting(
      id: serializer.fromJson<int>(json['id']),
      maxBytes: serializer.fromJson<int>(json['maxBytes']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'maxBytes': serializer.toJson<int>(maxBytes),
    };
  }

  CacheSetting copyWith({int? id, int? maxBytes}) =>
      CacheSetting(id: id ?? this.id, maxBytes: maxBytes ?? this.maxBytes);
  CacheSetting copyWithCompanion(CacheSettingsCompanion data) {
    return CacheSetting(
      id: data.id.present ? data.id.value : this.id,
      maxBytes: data.maxBytes.present ? data.maxBytes.value : this.maxBytes,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CacheSetting(')
          ..write('id: $id, ')
          ..write('maxBytes: $maxBytes')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, maxBytes);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CacheSetting &&
          other.id == this.id &&
          other.maxBytes == this.maxBytes);
}

class CacheSettingsCompanion extends UpdateCompanion<CacheSetting> {
  final Value<int> id;
  final Value<int> maxBytes;
  const CacheSettingsCompanion({
    this.id = const Value.absent(),
    this.maxBytes = const Value.absent(),
  });
  CacheSettingsCompanion.insert({
    this.id = const Value.absent(),
    this.maxBytes = const Value.absent(),
  });
  static Insertable<CacheSetting> custom({
    Expression<int>? id,
    Expression<int>? maxBytes,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (maxBytes != null) 'max_bytes': maxBytes,
    });
  }

  CacheSettingsCompanion copyWith({Value<int>? id, Value<int>? maxBytes}) {
    return CacheSettingsCompanion(
      id: id ?? this.id,
      maxBytes: maxBytes ?? this.maxBytes,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (maxBytes.present) {
      map['max_bytes'] = Variable<int>(maxBytes.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CacheSettingsCompanion(')
          ..write('id: $id, ')
          ..write('maxBytes: $maxBytes')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $SourceRecordsTable sourceRecords = $SourceRecordsTable(this);
  late final $CatalogCachesTable catalogCaches = $CatalogCachesTable(this);
  late final $CacheSettingsTable cacheSettings = $CacheSettingsTable(this);
  late final Index catalogCachesLruIdx = Index(
    'catalog_caches_lru_idx',
    'CREATE INDEX IF NOT EXISTS catalog_caches_lru_idx ON catalog_caches (last_accessed_at, cache_key, byte_size, resource_type)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    sourceRecords,
    catalogCaches,
    cacheSettings,
    catalogCachesLruIdx,
  ];
}

typedef $$SourceRecordsTableCreateCompanionBuilder =
    SourceRecordsCompanion Function({
      required String id,
      required String displayName,
      required String scriptVersion,
      required String scriptSha256,
      required String scriptFileName,
      required String importType,
      required int importedAt,
      required String runtimeStatus,
      Value<String> capabilitiesJson,
      Value<int> runtimeGeneration,
      Value<int?> activatedAt,
      Value<int?> lastCheckedAt,
      Value<String?> errorJson,
      Value<int> rowid,
    });
typedef $$SourceRecordsTableUpdateCompanionBuilder =
    SourceRecordsCompanion Function({
      Value<String> id,
      Value<String> displayName,
      Value<String> scriptVersion,
      Value<String> scriptSha256,
      Value<String> scriptFileName,
      Value<String> importType,
      Value<int> importedAt,
      Value<String> runtimeStatus,
      Value<String> capabilitiesJson,
      Value<int> runtimeGeneration,
      Value<int?> activatedAt,
      Value<int?> lastCheckedAt,
      Value<String?> errorJson,
      Value<int> rowid,
    });

class $$SourceRecordsTableFilterComposer
    extends Composer<_$AppDatabase, $SourceRecordsTable> {
  $$SourceRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scriptVersion => $composableBuilder(
    column: $table.scriptVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scriptSha256 => $composableBuilder(
    column: $table.scriptSha256,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scriptFileName => $composableBuilder(
    column: $table.scriptFileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get importType => $composableBuilder(
    column: $table.importType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get importedAt => $composableBuilder(
    column: $table.importedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get runtimeStatus => $composableBuilder(
    column: $table.runtimeStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get capabilitiesJson => $composableBuilder(
    column: $table.capabilitiesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get runtimeGeneration => $composableBuilder(
    column: $table.runtimeGeneration,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get activatedAt => $composableBuilder(
    column: $table.activatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastCheckedAt => $composableBuilder(
    column: $table.lastCheckedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorJson => $composableBuilder(
    column: $table.errorJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SourceRecordsTableOrderingComposer
    extends Composer<_$AppDatabase, $SourceRecordsTable> {
  $$SourceRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scriptVersion => $composableBuilder(
    column: $table.scriptVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scriptSha256 => $composableBuilder(
    column: $table.scriptSha256,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scriptFileName => $composableBuilder(
    column: $table.scriptFileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get importType => $composableBuilder(
    column: $table.importType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get importedAt => $composableBuilder(
    column: $table.importedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get runtimeStatus => $composableBuilder(
    column: $table.runtimeStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get capabilitiesJson => $composableBuilder(
    column: $table.capabilitiesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get runtimeGeneration => $composableBuilder(
    column: $table.runtimeGeneration,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get activatedAt => $composableBuilder(
    column: $table.activatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastCheckedAt => $composableBuilder(
    column: $table.lastCheckedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorJson => $composableBuilder(
    column: $table.errorJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SourceRecordsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SourceRecordsTable> {
  $$SourceRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scriptVersion => $composableBuilder(
    column: $table.scriptVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scriptSha256 => $composableBuilder(
    column: $table.scriptSha256,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scriptFileName => $composableBuilder(
    column: $table.scriptFileName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get importType => $composableBuilder(
    column: $table.importType,
    builder: (column) => column,
  );

  GeneratedColumn<int> get importedAt => $composableBuilder(
    column: $table.importedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get runtimeStatus => $composableBuilder(
    column: $table.runtimeStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get capabilitiesJson => $composableBuilder(
    column: $table.capabilitiesJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get runtimeGeneration => $composableBuilder(
    column: $table.runtimeGeneration,
    builder: (column) => column,
  );

  GeneratedColumn<int> get activatedAt => $composableBuilder(
    column: $table.activatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastCheckedAt => $composableBuilder(
    column: $table.lastCheckedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get errorJson =>
      $composableBuilder(column: $table.errorJson, builder: (column) => column);
}

class $$SourceRecordsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SourceRecordsTable,
          SourceRecordRow,
          $$SourceRecordsTableFilterComposer,
          $$SourceRecordsTableOrderingComposer,
          $$SourceRecordsTableAnnotationComposer,
          $$SourceRecordsTableCreateCompanionBuilder,
          $$SourceRecordsTableUpdateCompanionBuilder,
          (
            SourceRecordRow,
            BaseReferences<_$AppDatabase, $SourceRecordsTable, SourceRecordRow>,
          ),
          SourceRecordRow,
          PrefetchHooks Function()
        > {
  $$SourceRecordsTableTableManager(_$AppDatabase db, $SourceRecordsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SourceRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SourceRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SourceRecordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<String> scriptVersion = const Value.absent(),
                Value<String> scriptSha256 = const Value.absent(),
                Value<String> scriptFileName = const Value.absent(),
                Value<String> importType = const Value.absent(),
                Value<int> importedAt = const Value.absent(),
                Value<String> runtimeStatus = const Value.absent(),
                Value<String> capabilitiesJson = const Value.absent(),
                Value<int> runtimeGeneration = const Value.absent(),
                Value<int?> activatedAt = const Value.absent(),
                Value<int?> lastCheckedAt = const Value.absent(),
                Value<String?> errorJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SourceRecordsCompanion(
                id: id,
                displayName: displayName,
                scriptVersion: scriptVersion,
                scriptSha256: scriptSha256,
                scriptFileName: scriptFileName,
                importType: importType,
                importedAt: importedAt,
                runtimeStatus: runtimeStatus,
                capabilitiesJson: capabilitiesJson,
                runtimeGeneration: runtimeGeneration,
                activatedAt: activatedAt,
                lastCheckedAt: lastCheckedAt,
                errorJson: errorJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String displayName,
                required String scriptVersion,
                required String scriptSha256,
                required String scriptFileName,
                required String importType,
                required int importedAt,
                required String runtimeStatus,
                Value<String> capabilitiesJson = const Value.absent(),
                Value<int> runtimeGeneration = const Value.absent(),
                Value<int?> activatedAt = const Value.absent(),
                Value<int?> lastCheckedAt = const Value.absent(),
                Value<String?> errorJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SourceRecordsCompanion.insert(
                id: id,
                displayName: displayName,
                scriptVersion: scriptVersion,
                scriptSha256: scriptSha256,
                scriptFileName: scriptFileName,
                importType: importType,
                importedAt: importedAt,
                runtimeStatus: runtimeStatus,
                capabilitiesJson: capabilitiesJson,
                runtimeGeneration: runtimeGeneration,
                activatedAt: activatedAt,
                lastCheckedAt: lastCheckedAt,
                errorJson: errorJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SourceRecordsTable, SourceRecordRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SourceRecordsTable,
                    SourceRecordRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SourceRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SourceRecordsTable,
      SourceRecordRow,
      $$SourceRecordsTableFilterComposer,
      $$SourceRecordsTableOrderingComposer,
      $$SourceRecordsTableAnnotationComposer,
      $$SourceRecordsTableCreateCompanionBuilder,
      $$SourceRecordsTableUpdateCompanionBuilder,
      (
        SourceRecordRow,
        BaseReferences<_$AppDatabase, $SourceRecordsTable, SourceRecordRow>,
      ),
      SourceRecordRow,
      PrefetchHooks Function()
    >;
typedef $$CatalogCachesTableCreateCompanionBuilder =
    CatalogCachesCompanion Function({
      required String cacheKey,
      required String platformCode,
      required String adapterVersion,
      required String resourceType,
      required String varyFingerprint,
      required String body,
      required String headersJson,
      required int fetchedAt,
      required int lastValidatedAt,
      required int expiresAt,
      Value<int> byteSize,
      Value<int> accessCount,
      Value<int> lastAccessedAt,
      Value<int> rowid,
    });
typedef $$CatalogCachesTableUpdateCompanionBuilder =
    CatalogCachesCompanion Function({
      Value<String> cacheKey,
      Value<String> platformCode,
      Value<String> adapterVersion,
      Value<String> resourceType,
      Value<String> varyFingerprint,
      Value<String> body,
      Value<String> headersJson,
      Value<int> fetchedAt,
      Value<int> lastValidatedAt,
      Value<int> expiresAt,
      Value<int> byteSize,
      Value<int> accessCount,
      Value<int> lastAccessedAt,
      Value<int> rowid,
    });

class $$CatalogCachesTableFilterComposer
    extends Composer<_$AppDatabase, $CatalogCachesTable> {
  $$CatalogCachesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get cacheKey => $composableBuilder(
    column: $table.cacheKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platformCode => $composableBuilder(
    column: $table.platformCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get adapterVersion => $composableBuilder(
    column: $table.adapterVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resourceType => $composableBuilder(
    column: $table.resourceType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get varyFingerprint => $composableBuilder(
    column: $table.varyFingerprint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get headersJson => $composableBuilder(
    column: $table.headersJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fetchedAt => $composableBuilder(
    column: $table.fetchedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastValidatedAt => $composableBuilder(
    column: $table.lastValidatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get accessCount => $composableBuilder(
    column: $table.accessCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastAccessedAt => $composableBuilder(
    column: $table.lastAccessedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CatalogCachesTableOrderingComposer
    extends Composer<_$AppDatabase, $CatalogCachesTable> {
  $$CatalogCachesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get cacheKey => $composableBuilder(
    column: $table.cacheKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platformCode => $composableBuilder(
    column: $table.platformCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get adapterVersion => $composableBuilder(
    column: $table.adapterVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resourceType => $composableBuilder(
    column: $table.resourceType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get varyFingerprint => $composableBuilder(
    column: $table.varyFingerprint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get headersJson => $composableBuilder(
    column: $table.headersJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fetchedAt => $composableBuilder(
    column: $table.fetchedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastValidatedAt => $composableBuilder(
    column: $table.lastValidatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get accessCount => $composableBuilder(
    column: $table.accessCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastAccessedAt => $composableBuilder(
    column: $table.lastAccessedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CatalogCachesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CatalogCachesTable> {
  $$CatalogCachesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get cacheKey =>
      $composableBuilder(column: $table.cacheKey, builder: (column) => column);

  GeneratedColumn<String> get platformCode => $composableBuilder(
    column: $table.platformCode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get adapterVersion => $composableBuilder(
    column: $table.adapterVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get resourceType => $composableBuilder(
    column: $table.resourceType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get varyFingerprint => $composableBuilder(
    column: $table.varyFingerprint,
    builder: (column) => column,
  );

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get headersJson => $composableBuilder(
    column: $table.headersJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => column);

  GeneratedColumn<int> get lastValidatedAt => $composableBuilder(
    column: $table.lastValidatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get expiresAt =>
      $composableBuilder(column: $table.expiresAt, builder: (column) => column);

  GeneratedColumn<int> get byteSize =>
      $composableBuilder(column: $table.byteSize, builder: (column) => column);

  GeneratedColumn<int> get accessCount => $composableBuilder(
    column: $table.accessCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastAccessedAt => $composableBuilder(
    column: $table.lastAccessedAt,
    builder: (column) => column,
  );
}

class $$CatalogCachesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CatalogCachesTable,
          CatalogCacheRow,
          $$CatalogCachesTableFilterComposer,
          $$CatalogCachesTableOrderingComposer,
          $$CatalogCachesTableAnnotationComposer,
          $$CatalogCachesTableCreateCompanionBuilder,
          $$CatalogCachesTableUpdateCompanionBuilder,
          (
            CatalogCacheRow,
            BaseReferences<_$AppDatabase, $CatalogCachesTable, CatalogCacheRow>,
          ),
          CatalogCacheRow,
          PrefetchHooks Function()
        > {
  $$CatalogCachesTableTableManager(_$AppDatabase db, $CatalogCachesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CatalogCachesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CatalogCachesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CatalogCachesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> cacheKey = const Value.absent(),
                Value<String> platformCode = const Value.absent(),
                Value<String> adapterVersion = const Value.absent(),
                Value<String> resourceType = const Value.absent(),
                Value<String> varyFingerprint = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> headersJson = const Value.absent(),
                Value<int> fetchedAt = const Value.absent(),
                Value<int> lastValidatedAt = const Value.absent(),
                Value<int> expiresAt = const Value.absent(),
                Value<int> byteSize = const Value.absent(),
                Value<int> accessCount = const Value.absent(),
                Value<int> lastAccessedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CatalogCachesCompanion(
                cacheKey: cacheKey,
                platformCode: platformCode,
                adapterVersion: adapterVersion,
                resourceType: resourceType,
                varyFingerprint: varyFingerprint,
                body: body,
                headersJson: headersJson,
                fetchedAt: fetchedAt,
                lastValidatedAt: lastValidatedAt,
                expiresAt: expiresAt,
                byteSize: byteSize,
                accessCount: accessCount,
                lastAccessedAt: lastAccessedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String cacheKey,
                required String platformCode,
                required String adapterVersion,
                required String resourceType,
                required String varyFingerprint,
                required String body,
                required String headersJson,
                required int fetchedAt,
                required int lastValidatedAt,
                required int expiresAt,
                Value<int> byteSize = const Value.absent(),
                Value<int> accessCount = const Value.absent(),
                Value<int> lastAccessedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CatalogCachesCompanion.insert(
                cacheKey: cacheKey,
                platformCode: platformCode,
                adapterVersion: adapterVersion,
                resourceType: resourceType,
                varyFingerprint: varyFingerprint,
                body: body,
                headersJson: headersJson,
                fetchedAt: fetchedAt,
                lastValidatedAt: lastValidatedAt,
                expiresAt: expiresAt,
                byteSize: byteSize,
                accessCount: accessCount,
                lastAccessedAt: lastAccessedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CatalogCachesTable, CatalogCacheRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CatalogCachesTable,
                    CatalogCacheRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CatalogCachesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CatalogCachesTable,
      CatalogCacheRow,
      $$CatalogCachesTableFilterComposer,
      $$CatalogCachesTableOrderingComposer,
      $$CatalogCachesTableAnnotationComposer,
      $$CatalogCachesTableCreateCompanionBuilder,
      $$CatalogCachesTableUpdateCompanionBuilder,
      (
        CatalogCacheRow,
        BaseReferences<_$AppDatabase, $CatalogCachesTable, CatalogCacheRow>,
      ),
      CatalogCacheRow,
      PrefetchHooks Function()
    >;
typedef $$CacheSettingsTableCreateCompanionBuilder =
    CacheSettingsCompanion Function({Value<int> id, Value<int> maxBytes});
typedef $$CacheSettingsTableUpdateCompanionBuilder =
    CacheSettingsCompanion Function({Value<int> id, Value<int> maxBytes});

class $$CacheSettingsTableFilterComposer
    extends Composer<_$AppDatabase, $CacheSettingsTable> {
  $$CacheSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get maxBytes => $composableBuilder(
    column: $table.maxBytes,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CacheSettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $CacheSettingsTable> {
  $$CacheSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get maxBytes => $composableBuilder(
    column: $table.maxBytes,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CacheSettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CacheSettingsTable> {
  $$CacheSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get maxBytes =>
      $composableBuilder(column: $table.maxBytes, builder: (column) => column);
}

class $$CacheSettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CacheSettingsTable,
          CacheSetting,
          $$CacheSettingsTableFilterComposer,
          $$CacheSettingsTableOrderingComposer,
          $$CacheSettingsTableAnnotationComposer,
          $$CacheSettingsTableCreateCompanionBuilder,
          $$CacheSettingsTableUpdateCompanionBuilder,
          (
            CacheSetting,
            BaseReferences<_$AppDatabase, $CacheSettingsTable, CacheSetting>,
          ),
          CacheSetting,
          PrefetchHooks Function()
        > {
  $$CacheSettingsTableTableManager(_$AppDatabase db, $CacheSettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CacheSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CacheSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CacheSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> maxBytes = const Value.absent(),
          }) => CacheSettingsCompanion(id: id, maxBytes: maxBytes),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> maxBytes = const Value.absent(),
          }) => CacheSettingsCompanion.insert(id: id, maxBytes: maxBytes),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CacheSettingsTable, CacheSetting>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CacheSettingsTable,
                    CacheSetting
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CacheSettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CacheSettingsTable,
      CacheSetting,
      $$CacheSettingsTableFilterComposer,
      $$CacheSettingsTableOrderingComposer,
      $$CacheSettingsTableAnnotationComposer,
      $$CacheSettingsTableCreateCompanionBuilder,
      $$CacheSettingsTableUpdateCompanionBuilder,
      (
        CacheSetting,
        BaseReferences<_$AppDatabase, $CacheSettingsTable, CacheSetting>,
      ),
      CacheSetting,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$SourceRecordsTableTableManager get sourceRecords =>
      $$SourceRecordsTableTableManager(_db, _db.sourceRecords);
  $$CatalogCachesTableTableManager get catalogCaches =>
      $$CatalogCachesTableTableManager(_db, _db.catalogCaches);
  $$CacheSettingsTableTableManager get cacheSettings =>
      $$CacheSettingsTableTableManager(_db, _db.cacheSettings);
}
