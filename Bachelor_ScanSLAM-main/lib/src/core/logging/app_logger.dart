import 'dart:developer' as developer;

/// Minimal logger wrapper to avoid scattered `print` calls.
class AppLogger {
  const AppLogger();

  void info(String message, {Object? data}) {
    developer.log(message, name: 'app', level: 800, error: data);
  }

  void warning(String message, {Object? error, StackTrace? stackTrace}) {
    developer.log(
      message,
      name: 'app',
      level: 900,
      error: error,
      stackTrace: stackTrace,
    );
  }

  void error(String message, {Object? error, StackTrace? stackTrace}) {
    developer.log(
      message,
      name: 'app',
      level: 1000,
      error: error,
      stackTrace: stackTrace,
    );
  }
}
