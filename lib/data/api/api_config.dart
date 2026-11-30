import 'dart:convert';

import 'package:http/http.dart' as http;

/// The API base URL: `--dart-define=API_BASE_URL=...` first, else
/// `apiBaseUrl` from the `config.json` the container writes. Null means
/// there is no backend, and the app runs on its mock data.
Future<String?> loadApiBaseUrl() async {
  const fromDefine = String.fromEnvironment('API_BASE_URL');
  if (fromDefine.isNotEmpty) return fromDefine;
  try {
    final response = await http.get(Uri.base.resolve('config.json'));
    if (response.statusCode != 200) return null;
    final json = jsonDecode(response.body);
    final url = json is Map ? json['apiBaseUrl'] : null;
    return url is String && url.isNotEmpty ? url : null;
  } catch (_) {
    return null;
  }
}
