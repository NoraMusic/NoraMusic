import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// 音源脚本记录的持久化入口。
///
/// 只负责存取投影，不含运行时真相：数据库里的 `ready` 仅证明上一代次握手
/// 成功。进程重启后必须先 [demoteStaleReady] 再对外声明能力。
abstract interface class SourceRecordStore {
  /// 读取全部记录，按导入时间倒序。
  Future<List<SourceRecord>> loadAll();

  /// 按脚本 ID 读取单条记录，不存在返回 null。
  Future<SourceRecord?> byId(SourceScriptId id);

  /// 同哈希幂等查询：导入前先查，命中则不占额度、不重复落盘。
  Future<SourceRecord?> bySha256(String scriptSha256);

  /// 插入或按 [SourceRecord.id] 覆盖。
  Future<void> upsert(SourceRecord record);

  /// 按脚本 ID 删除记录。
  Future<void> delete(SourceScriptId id);

  /// 返回已导入记录总数，供额度校验使用。
  Future<int> count();

  /// 启动恢复：把 `ready` 降级为 `imported`、清空能力与激活时间；
  /// `failed` 保留错误。返回被降级的记录数。
  Future<int> demoteStaleReady();
}
