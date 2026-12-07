import 'package:shared_preferences/shared_preferences.dart';

/// Server address. Default can be baked in with:
///   flutter build apk --dart-define=API_URL=https://api.example.com
/// The user can also change it on the login screen (saved on the phone).
const String _defaultApiUrl = String.fromEnvironment('API_URL', defaultValue: '');

String apiUrl = _defaultApiUrl;

Future<void> loadApiUrl() async {
  final saved = (await SharedPreferences.getInstance()).getString('apiUrl');
  if (saved != null && saved.isNotEmpty) apiUrl = saved;
}

Future<void> saveApiUrl(String url) async {
  var u = url.trim();
  while (u.endsWith('/')) {
    u = u.substring(0, u.length - 1);
  }
  if (u.isNotEmpty && !u.startsWith('http')) u = 'https://$u';
  apiUrl = u;
  await (await SharedPreferences.getInstance()).setString('apiUrl', u);
}
