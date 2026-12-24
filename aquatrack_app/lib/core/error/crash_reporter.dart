import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show NetworkImageLoadException;
import 'package:sentry_flutter/sentry_flutter.dart';

import '../config/app_config.dart';

/// Sends crashes to Sentry, with nothing in them that identifies the user.
///
/// The privacy policy and Play's Data safety form describe exactly what is
/// configured here; change them together.
class CrashReporter {
  CrashReporter._();

  static const int _maxMessage = 300;
  static final _token = RegExp(r'\beyJ[\w-]+\.[\w-]+\.[\w-]*');
  static final _email =
      RegExp(r'''[^\s@'"<>()\[\]=,;:]+@[^\s@'"<>()\[\]=,;:]+''');
  static final _doubleQuoted = RegExp(r'"[^"]*"');
  static final _singleQuoted = RegExp(r"'[^']*'");

  /// Never throws and never blocks startup on the network.
  static Future<void> initialize() async {
    if (AppConfig.sentryDsn.isEmpty) return;
    try {
      await SentryFlutter.init(configure);
    } catch (error) {
      debugPrint('Crash reporting unavailable: ${error.runtimeType}');
    }
  }

  @visibleForTesting
  static void configure(SentryFlutterOptions options) {
    options
      ..dsn = AppConfig.sentryDsn
      ..environment = kReleaseMode ? 'production' : 'development'
      ..debug = false
      ..beforeSend = beforeSend
      ..sendDefaultPii = false
      ..attachScreenshot = false
      // The app prints drinks and profile data while debugging; keep all of
      // it, taps included, out of reports.
      ..enablePrintBreadcrumbs = false
      ..enableUserInteractionBreadcrumbs = false
      ..enableAutoNativeBreadcrumbs = false
      ..maxBreadcrumbs = 0
      // Crashes only, no performance tracing.
      ..tracesSampleRate = null
      ..enableAutoPerformanceTracing = false
      ..enableUserInteractionTracing = false;
    options.replay
      ..sessionSampleRate = 0
      ..onErrorSampleRate = 0;
  }

  /// Report an error the app already recovered from.
  static void report(Object error, StackTrace? stack) {
    unawaited(Sentry.captureException(error, stackTrace: stack));
  }

  @visibleForTesting
  static SentryEvent? beforeSend(SentryEvent event, Hint hint) {
    if (isConnectivityProblem(event.throwable)) return null;

    // These quote type and member names, which is the clue needed to fix them.
    final error = event.throwable;
    final quotesCode = error is TypeError || error is NoSuchMethodError;
    for (final exception in event.exceptions ?? const <SentryException>[]) {
      final value = exception.value;
      if (value != null) {
        exception.value = scrubMessage(value, keepQuotes: quotesCode);
      }
    }

    // Widget descriptions can quote on-screen text.
    final details = event.contexts['flutter_error_details'];
    if (details is Map) {
      event.contexts['flutter_error_details'] = {
        for (final entry in details.entries)
          if (entry.key != 'information') entry.key: entry.value,
      };
    }
    event
      ..user = null
      ..breadcrumbs = null;
    return event;
  }

  /// Being offline is normal for a phone, not a bug to report.
  @visibleForTesting
  static bool isConnectivityProblem(Object? error) {
    if (error is DioException) {
      return error.type != DioExceptionType.badResponse &&
          (error.type != DioExceptionType.unknown ||
              isConnectivityProblem(error.error));
    }
    return error is SocketException ||
        error is HandshakeException ||
        error is TimeoutException ||
        error is NetworkImageLoadException;
  }

  /// First line only, without quoted values, emails or tokens. Parsers put
  /// the text they failed on in the following lines.
  @visibleForTesting
  static String scrubMessage(String message, {bool keepQuotes = false}) {
    var line = message
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    for (final pattern in [
      _token,
      _email,
      if (!keepQuotes) ...[_doubleQuoted, _singleQuoted],
    ]) {
      line = line.replaceAll(pattern, '[removed]');
    }
    return line.length > _maxMessage ? line.substring(0, _maxMessage) : line;
  }
}
