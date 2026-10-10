import 'package:flutter/foundation.dart';

/// 所有功能页面共用的标准页面状态。
///
/// P0-04 建立该接口；P0-05 接入真实数据与状态流转。
@immutable
sealed class PageState<T> {
  /// 页面状态基类的常量构造。
  const PageState();
}

/// 初始态：尚未开始加载。
class PageInitial<T> extends PageState<T> {
  /// 创建初始态。
  const PageInitial();
}

/// 加载中：正在获取页面数据。
class PageLoading<T> extends PageState<T> {
  /// 创建加载中态。
  const PageLoading();
}

/// 内容态：携带已加载的页面数据 [data]。
class PageContent<T> extends PageState<T> {
  /// 创建内容态，附带数据。
  const PageContent(this.data);

  final T data;
}

/// 空态：加载成功但没有可展示的内容，[message] 为面向用户的说明。
class PageEmpty<T> extends PageState<T> {
  /// 创建空态，附带提示文案。
  const PageEmpty(this.message);

  final String message;
}

/// 错误态：加载失败，[message] 为可展示的错误信息，
/// [canRetry] 标记是否提供重试入口。
class PageError<T> extends PageState<T> {
  /// 创建错误态；默认允许重试。
  const PageError(this.message, {this.canRetry = true});

  final String message;
  final bool canRetry;
}

/// 不可用态：功能在当前环境不可用，[reason] 说明原因。
class PageUnavailable<T> extends PageState<T> {
  /// 创建不可用态，附带原因说明。
  const PageUnavailable(this.reason);

  final String reason;
}
