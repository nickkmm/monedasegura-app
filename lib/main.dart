import 'package:flutter/material.dart';

import 'app/app.dart';
import 'data/api/api_app_store.dart';
import 'data/api/api_client.dart';
import 'data/api/api_config.dart';
import 'data/app_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // With a backend configured the app runs on the decision-service; without
  // one (plain `flutter run`) it keeps the prototype's mock data.
  final baseUrl = await loadApiBaseUrl();
  final AppStore store = baseUrl == null
      ? AppStore.seeded()
      : ApiAppStore(ApiClient(baseUrl));
  runApp(MonedaSeguraApp(store: store));
}
