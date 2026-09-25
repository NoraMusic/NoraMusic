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

  /// Map<SourceCode, SourceCapability> 的 JSON 投影。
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

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $SourceRecordsTable sourceRecords = $SourceRecordsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [sourceRecords];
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

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$SourceRecordsTableTableManager get sourceRecords =>
      $$SourceRecordsTableTableManager(_db, _db.sourceRecords);
}
