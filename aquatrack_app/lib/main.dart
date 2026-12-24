import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/di/app_providers.dart';
import 'core/error/crash_reporter.dart';
import 'core/error/error_handler.dart';
import 'shared/storage/hive_storage_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/font_licenses.dart';
import 'core/services/app_service.dart';

Future<void> main() async {
  // Ensure Flutter bindings are initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Nobody reads the device log of an installed app, but other tools can.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};

  // Register OFL notices for bundled Be Vietnam Pro & Bricolage Grotesque fonts.
  registerFontLicenses();

  // Initialize global error handling
  AppErrorHandler.initialize();

  // After our own handlers: Sentry wraps them and still calls them.
  await CrashReporter.initialize();

  // Set production error widget
  if (kReleaseMode) {
    ErrorWidget.builder = (FlutterErrorDetails details) {
      return ProductionErrorWidget(details);
    };
  }

  // Set system UI overlay style
  SystemChrome.setSystemUIOverlayStyle(AppTheme.systemUiOverlayStyle);

  // Shared container so eager init warms the same providers the app uses.
  final container = ProviderContainer();

  try {
    // Initialize Hive storage (existing)
    await HiveStorageService.initialize();

    // Initialize app services for authentication (legacy stack)
    await AppService().initialize();

    // Initialize new DI stack (network/storage/apiClient). Best-effort:
    // components also self-initialize lazily, so a failure here is non-fatal.
    await container.read(appInitializationProvider.future);

    debugPrint('App services initialized - Authentication enabled');
  } catch (error, stack) {
    AppErrorHandler.handleProviderError('App Initialization', error, stack);
    // Continue with app launch even if some services fail
  }

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const AquaTrackApp(),
    ),
  );
}
