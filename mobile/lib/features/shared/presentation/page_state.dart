import 'package:flutter/foundation.dart';

/// Standard page states used by all feature pages.
///
/// P0-04 establishes the interface; P0-05 fills in real data and transitions.
@immutable
sealed class PageState<T> {
  const PageState();
}

class PageInitial<T> extends PageState<T> {
  const PageInitial();
}

class PageLoading<T> extends PageState<T> {
  const PageLoading();
}

class PageContent<T> extends PageState<T> {
  const PageContent(this.data);

  final T data;
}

class PageEmpty<T> extends PageState<T> {
  const PageEmpty(this.message);

  final String message;
}

class PageError<T> extends PageState<T> {
  const PageError(this.message, {this.canRetry = true});

  final String message;
  final bool canRetry;
}

class PageUnavailable<T> extends PageState<T> {
  const PageUnavailable(this.reason);

  final String reason;
}
