import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aquatrack_app/core/error/crash_reporter.dart';
import 'package:aquatrack_app/core/error/error_handler.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

class _RecordingTransport implements Transport {
  final sent = <SentryEnvelope>[];

  @override
  Future<SentryId?> send(SentryEnvelope envelope) async {
    sent.add(envelope);
    return envelope.header.eventId;
  }
}

DioException _dio(DioExceptionType type, {Object? error}) => DioException(
      requestOptions: RequestOptions(path: '/x'),
      type: type,
      error: error,
    );

void main() {
  test('a report carries the crash but no user data', () async {
    final transport = _RecordingTransport();
    await Sentry.init((options) {
      options
        ..dsn = 'https://public@o0.ingest.de.sentry.io/1'
        ..beforeSend = CrashReporter.beforeSend
        ..transport = transport;
    });
    addTearDown(Sentry.close);

    await Sentry.addBreadcrumb(Breadcrumb(message: 'uống 350 ml'));
    await Sentry.configureScope(
      (scope) => scope.setUser(SentryUser(id: 'u1', email: 'an@example.com')),
    );
    await Sentry.captureException(
      const FormatException(
          'Bad reply', '{"weight": 72.5, "email": "an@x.vn"}'),
      stackTrace: StackTrace.current,
    );
    await Sentry.captureException(const SocketException('offline'));

    expect(transport.sent, hasLength(1), reason: 'offline is not a crash');
    final bytes = <int>[];
    await transport.sent.single
        .envelopeStream(SentryOptions(dsn: ''))
        .forEach(bytes.addAll);
    final payload = utf8.decode(bytes);
    expect(payload, contains('Bad reply'));
    expect(payload, contains('crash_reporter_test.dart'));
    for (final secret in ['72.5', 'an@', 'uống 350', '"u1"']) {
      expect(payload, isNot(contains(secret)));
    }
  });

  test('configure turns off every optional kind of collection', () {
    final options = SentryFlutterOptions();
    CrashReporter.configure(options);

    expect(options.sendDefaultPii, isFalse);
    expect(options.attachScreenshot, isFalse);
    expect(options.enablePrintBreadcrumbs, isFalse);
    expect(options.enableUserInteractionBreadcrumbs, isFalse);
    expect(options.enableAutoNativeBreadcrumbs, isFalse);
    expect(options.tracesSampleRate, isNull);
    expect(options.replay.sessionSampleRate, 0);
    expect(options.replay.onErrorSampleRate, 0);
  });

  test('on-screen text in Flutter error details is dropped', () {
    final event = SentryEvent();
    event.contexts['flutter_error_details'] = {
      'library': 'widgets library',
      'information': 'Text("Xin chào An")',
    };
    final sent = CrashReporter.beforeSend(event, Hint())!;
    expect(
        sent.contexts['flutter_error_details'], {'library': 'widgets library'});
  });

  test('only connectivity problems are ignored', () {
    bool ignored(Object? e) => CrashReporter.isConnectivityProblem(e);

    expect(ignored(_dio(DioExceptionType.connectionTimeout)), isTrue);
    expect(
        ignored(
            _dio(DioExceptionType.unknown, error: const SocketException('x'))),
        isTrue);
    expect(ignored(TimeoutException('x')), isTrue);

    expect(ignored(_dio(DioExceptionType.badResponse)), isFalse);
    expect(
        ignored(_dio(DioExceptionType.unknown, error: TypeError())), isFalse);
    expect(ignored(StateError('x')), isFalse);
    expect(ignored(null), isFalse);
  });

  test('type errors keep the type names', () {
    Object? error;
    try {
      (null as dynamic) as String;
    } catch (e) {
      error = e;
    }
    final event = SentryEvent(
      throwable: error,
      exceptions: [SentryException(type: 'TypeError', value: '$error')],
    );
    final sent = CrashReporter.beforeSend(event, Hint())!;
    expect(sent.exceptions!.single.value, contains("'String'"));
  });

  test('scrubMessage keeps the first line without quoted values', () {
    expect(CrashReporter.scrubMessage('Bad state: no "An Nguyen" here\nmore'),
        'Bad state: no [removed] here');
    expect(CrashReporter.scrubMessage('\n'), '');
    expect(CrashReporter.scrubMessage('x' * 900), hasLength(300));
  });

  testWidgets('the error placeholder fits any spot, even without a theme',
      (tester) async {
    final details = FlutterErrorDetails(exception: StateError('x'));
    await tester.pumpWidget(ProductionErrorWidget(details));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [ProductionErrorWidget(details)],
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      Center(
          child: SizedBox.square(
              dimension: 20, child: ProductionErrorWidget(details))),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('mở lại'), findsOneWidget);
  });
}
