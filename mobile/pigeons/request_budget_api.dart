import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/gen/request_budget_api.dart',
    kotlinOut: 'android/app/src/main/kotlin/top/mynora/noramusic/network/RequestBudgetPigeon.kt',
    kotlinOptions: KotlinOptions(package: 'top.mynora.noramusic.network'),
  ),
)
class BudgetRequest {
  BudgetRequest({
    required this.id,
    required this.platform,
    required this.host,
    required this.priority,
    required this.lane,
    required this.remainingMs,
  });
  String id;
  String platform;
  String host;
  int priority;
  int lane;
  int remainingMs;
}

class BudgetReply {
  BudgetReply({this.ticket, this.errorCode});
  String? ticket;
  String? errorCode;
}

@HostApi()
abstract class RequestBudgetApi {
  @async
  BudgetReply acquire(BudgetRequest request);
  void cancel(String id);
  void release(String ticket);
  void coolDown(String platform, String host, int durationMs);
}
