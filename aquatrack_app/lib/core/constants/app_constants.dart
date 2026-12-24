/// Wafubi Business Logic Constants
class AppConstants {
  // Hydration coefficients (Log Drink screen; mirrors backend HYDRATION_FACTORS).
  // Regular tea, coffee, and sports drink hydrate on par with water (Killer et
  // al. 2014, PLoS ONE; Maughan et al. 2016, AJCN). Juice (0.90), smoothie
  // (0.85), and other (0.90) are approximations of each drink's water content.
  static const hydrationCoeff = {
    'water': 1.00,
    'tea': 1.00,
    'coffee': 1.00,
    'sports_drink': 1.00,
    'juice': 0.90,
    'smoothie': 0.85,
    'other': 0.90,
  };

  // XP Events (Gamification system)
  static const xpEvents = {
    'log_drink': 20, // mỗi lần log (max 200 XP/ngày)
    'daily_goal_met': 50, // đạt 100% mục tiêu
    'streak_7': 100,
    'streak_30': 500,
    'total_100L': 200,
    'smart_scan_used': 5, // dùng AI scan
  };

  // Level thresholds
  static const levels = {
    1: (0, 'Water Newbie'),
    5: (500, 'Water Warrior'),
    7: (1000, 'Aqua Warrior'), // current in prototype
    10: (3000, 'Ocean Master'),
    15: (8000, 'Hydration Legend'),
  };

  // Quick log amounts (HomeScreen quick buttons)
  static const quickLogAmounts = [100, 250, 500];

  // Default daily goal calculation base
  static const dailyGoalBaseMultiplier = 35; // per kg body weight

  // Google Sign-In (ADR 0006): the OAuth *Web* client ID from Google Cloud
  // Console. On Android this is the serverClientId that makes the plugin
  // return an ID token; the backend verifies against the same value
  // (GOOGLE_CLIENT_ID in aquatrack_backend/.env). An OAuth client ID is a public
  // identifier (shipped in every build), not a secret, so it is safe to bake in
  // as the default. A --dart-define still overrides it for other environments.
  static const googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '704987942078-ddomgdr9bt3l6eecct6pd4sn9mmgt21v.apps.googleusercontent.com',
  );
}
