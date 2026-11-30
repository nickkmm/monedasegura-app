import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app_store.dart';
import '../domain_error.dart';
import '../mock/mock_seed.dart';
import '../models/models.dart';
import 'api_client.dart';
import 'json_common.dart';

/// The session part of the API-backed store. Each area (cases, dashboard and
/// models, rules, simulator) is a mixin on this class that keeps its own cache,
/// overrides the [AppStore] getters the screens read, and loads its data in
/// [loadAll]. Getters stay synchronous: they read the caches, and every
/// change reloads them and notifies.
abstract class ApiStoreBase extends AppStore {
  ApiStoreBase(this.client, {DateTime Function()? clock})
    : super(
        seed: MockSeed.empty((clock ?? DateTime.now)()),
        clock: clock ?? DateTime.now,
      );

  final ApiClient client;
  AppUser? _user;
  List<AppUser> _users = const [];
  Timer? _poll;
  bool _refreshing = false;
  bool _loadedOnce = false;

  /// How often the open screens pick up what the simulator or others changed.
  static const pollInterval = Duration(seconds: 5);

  // Session

  @override
  AppUser? get currentUser => _user;

  @override
  bool can(PermissionCode p) => _user?.can(p) ?? false;

  @override
  List<AppUser> get users => List.unmodifiable(_users);

  @override
  AppUser? userById(String id) {
    for (final user in _users) {
      if (user.id == id) return user;
    }
    return null;
  }

  /// Null for wrong credentials; throws [DomainError] `unavailable` when the
  /// backend cannot be reached.
  @override
  Future<AppUser?> signInAsync(String email, String password) async {
    final Json json;
    try {
      json = asJson(
        await client.post(
          '/auth/login',
          body: {'email': email.trim(), 'password': password},
        ),
      );
    } on DomainError catch (error) {
      if (error.code == 'unauthorized' || error.code == 'invalid') return null;
      rethrow;
    }
    client.token = json['accessToken'] as String;
    _user = appUserFromJson(asJson(json['user']));
    _loadedOnce = false;
    await refresh();
    _poll?.cancel();
    _poll = Timer.periodic(pollInterval, (_) => refresh());
    notifyListeners();
    return _user;
  }

  @override
  void signOut() {
    _poll?.cancel();
    _poll = null;
    client.token = null;
    _user = null;
    clearCaches();
    notifyListeners();
  }

  /// Reloads every area. Errors are logged and keep the previous data; an
  /// expired token signs out.
  @override
  Future<void> refresh() async {
    if (_user == null || _refreshing) return;
    _refreshing = true;
    try {
      await loadAll(initial: !_loadedOnce);
      _loadedOnce = true;
    } on DomainError catch (error) {
      debugPrint('Refresh failed: $error');
      if (error.code == 'unauthorized') {
        _refreshing = false;
        signOut();
        return;
      }
    } finally {
      _refreshing = false;
    }
    if (_user != null) notifyListeners();
  }

  /// Each mixin overrides this, calls `super.loadAll` first, then loads its
  /// own data. [initial] is true on the first load after signing in; polling
  /// passes false, so an area can skip data that only its own actions change.
  @protected
  @mustCallSuper
  Future<void> loadAll({required bool initial}) async {
    if (initial && can(PermissionCode.USER_ADMIN)) {
      _users = [
        for (final json in asJsonList(await client.get('/users')))
          appUserFromJson(json),
      ];
    }
  }

  /// Each mixin overrides this, calls super, and empties its caches.
  @protected
  @mustCallSuper
  void clearCaches() {
    _users = const [];
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }
}
