import 'package:shared_preferences/shared_preferences.dart';

/// In-memory preferences for a test, starting with [values].
Future<SharedPreferences> mockPrefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}
