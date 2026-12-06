/// Application-level errors.
sealed class Failure implements Exception {
  const Failure();

  String get message;
}

final class NetworkFailure extends Failure {
  const NetworkFailure();

  @override
  String get message => "You're offline. Check your connection and try again.";
}

final class TimeoutFailure extends Failure {
  const TimeoutFailure();

  @override
  String get message => "The server is taking too long. Please try again.";
}

final class ServerFailure extends Failure {
  const ServerFailure([this.statusCode]);

  final int? statusCode;

  @override
  String get message =>
      "The server couldn't complete the request. Please try again later.";
}

final class ParsingFailure extends Failure {
  const ParsingFailure([this.details]);

  final String? details;

  @override
  String get message => 'We received unexpected data. Please try again later.';
}

/// The generated meal plan could not be used.
final class InvalidMealPlanFailure extends Failure {
  const InvalidMealPlanFailure([this.details]);

  /// Developer-facing reason, useful in logs and tests. Never shown in the UI.
  final String? details;

  @override
  String get message =>
      "We couldn't create a valid meal plan. Please try again.";
}

/// Reading or writing local storage (e.g. favorites) failed.
final class StorageFailure extends Failure {
  const StorageFailure([this.error]);

  final Object? error;

  @override
  String get message => "We couldn't save your favorites. Please try again.";
}

final class UnknownFailure extends Failure {
  const UnknownFailure([this.error]);

  final Object? error;

  @override
  String get message => 'Something went wrong. Please try again.';
}
