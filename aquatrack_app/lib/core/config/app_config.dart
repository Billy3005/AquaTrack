import 'package:flutter/foundation.dart' show kDebugMode, kReleaseMode;

/// Application configuration constants
class AppConfig {
  // Private constructor to prevent instantiation
  AppConfig._();

  // API Configuration.
  // Debug builds hit the local backend; release/profile builds (the APK we
  // ship to users) hit the deployed Railway backend over HTTPS. isDebug is
  // true only in debug builds (asserts are stripped from release/profile).
  static const String _devApiBaseUrl = 'http://localhost:8001';
  static const String _prodApiBaseUrl =
      'https://aquatrack-production-62b3.up.railway.app';
  static String get apiBaseUrl => isDebug ? _devApiBaseUrl : _prodApiBaseUrl;
  static const String apiVersion = 'v1';

  static const Duration apiTimeout =
      Duration(seconds: 90); // Increased for AI responses
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout =
      Duration(seconds: 90); // Increased for AI responses

  // Crash reporting. This address can only receive reports, not read them.
  // Off in debug unless passed with --dart-define=SENTRY_DSN=...
  static const String sentryDsn = String.fromEnvironment(
    'SENTRY_DSN',
    defaultValue: kReleaseMode
        ? 'https://d1daa61ba68e37cd3df01916429ecf74@o4512654884536320.ingest.de.sentry.io/4512654888337488'
        : '',
  );

  // Authentication
  static const String accessTokenKey = 'access_token';
  static const String refreshTokenKey = 'refresh_token';
  static const String userDataKey = 'user_data';
  static const Duration tokenRefreshThreshold = Duration(minutes: 5);

  // App Settings
  static const String appName = 'Wafubi';
  static const bool enableLogging = true;
  static const bool enableAnalytics = false;

  // Hydration Defaults
  static const int defaultDailyGoalMl = 2000;
  static const int minDailyGoalMl = 1000;
  static const int maxDailyGoalMl = 5000;
  static const int quickLogAmounts = 250; // Default quick log amount

  // Gamification
  static const int baseXpPerMl = 1; // 1 XP per 100ml
  static const List<int> quickLogOptions = [150, 250, 350, 500];

  // Cache Configuration
  static const Duration cacheExpiration = Duration(minutes: 15);
  static const int maxCacheSize = 50; // Number of cached responses

  // Network Configuration
  static const int maxRetries = 3;
  static const Duration retryDelay = Duration(seconds: 2);

  // Development/Debug Settings. Network logs print request bodies (login
  // passwords included), so both are compiled out of release builds.
  static const bool enableDebugLogging = kDebugMode;
  static const bool enableNetworkLogs = kDebugMode;

  // Environment Detection
  static bool get isDebug {
    bool debug = false;
    assert(debug = true);
    return debug;
  }

  static bool get isProduction => !isDebug;

  // API Endpoints Helper
  static String get fullApiUrl => '$apiBaseUrl/api/$apiVersion';

  /// Get configuration based on environment
  static Map<String, dynamic> get config => {
        'apiBaseUrl': apiBaseUrl,
        'apiTimeout': apiTimeout.inMilliseconds,
        'enableLogging': enableLogging && isDebug,
        'enableAnalytics': enableAnalytics && isProduction,
        'maxRetries': maxRetries,
      };
}
