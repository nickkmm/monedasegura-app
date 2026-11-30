import 'dart:convert';

import '../domain_error.dart';
import '../models/models.dart';
import 'api_store_base.dart';
import 'json_common.dart';
import 'json_rules.dart';

/// Rules and their versions: lifecycle, backtest, approval (agent C).
///
/// The first load fetches every rule's detail. Polling fetches the summaries
/// and re-fetches a detail only when its summary changed or the rule has a
/// version in SHADOW (whose stats move with live traffic). Every mutation
/// reloads its rule.
mixin ApiRules on ApiStoreBase {
  List<RuleView> _ruleViews = const [];

  /// The last `RuleSummary` seen per rule id, encoded, to spot changes.
  Map<String, String> _ruleSummaries = const {};

  @override
  List<RuleView> get rules => List.unmodifiable(_ruleViews);

  @override
  RuleView? ruleById(String id) {
    for (final view in _ruleViews) {
      if (view.rule.id == id) return view;
    }
    return null;
  }

  @override
  RuleView? ruleByCode(String code) {
    for (final view in _ruleViews) {
      if (view.rule.code == code) return view;
    }
    return null;
  }

  @override
  Future<void> loadAll({required bool initial}) async {
    await super.loadAll(initial: initial);
    final summaries = asJsonList(await client.get('/rules'));
    final encoded = {
      for (final summary in summaries)
        summary['id'] as String: jsonEncode(summary),
    };
    final cached = {for (final view in _ruleViews) view.rule.id: view};
    bool stale(String id) {
      final view = cached[id];
      return initial ||
          view == null ||
          _ruleSummaries[id] != encoded[id] ||
          view.versions.any((v) => v.status == RuleStatus.SHADOW);
    }

    final views = await Future.wait([
      for (final id in encoded.keys)
        stale(id) ? _fetchRule(id) : Future.value(cached[id]!),
    ]);
    _ruleViews = views;
    _ruleSummaries = encoded;
  }

  @override
  void clearCaches() {
    super.clearCaches();
    _ruleViews = const [];
    _ruleSummaries = const {};
  }

  Future<RuleView> _fetchRule(String id) async =>
      ruleViewFromJson(asJson(await client.get('/rules/$id')));

  @override
  Future<void> loadRule(String ruleId) async {
    final view = await _fetchRule(ruleId);
    final index = _ruleViews.indexWhere((v) => v.rule.id == ruleId);
    _ruleViews = index < 0 ? [..._ruleViews, view] : [..._ruleViews]
      ..[index] = view;
    // The next poll compares against a fresh summary.
    _ruleSummaries = {..._ruleSummaries}..remove(ruleId);
    notifyListeners();
  }

  @override
  Future<RuleView> createRuleAsync({
    required String code,
    required String name,
    String description = '',
    required List<Condition> conditions,
    required RuleAction action,
  }) async {
    final json = asJson(
      await client.post(
        '/rules',
        body: {
          'code': code,
          'name': name,
          'description': description,
          ...ruleVersionInput(conditions, action),
        },
      ),
    );
    final id = json['id'] as String;
    await loadRule(id);
    return ruleById(id)!;
  }

  @override
  Future<RuleVersion> createVersionAsync(String ruleId) async {
    final latest = ruleById(ruleId)?.latest;
    if (latest == null) {
      throw DomainError('not_found', 'Unknown rule $ruleId');
    }
    final created = ruleVersionFromJson(
      asJson(
        await client.post(
          '/rules/$ruleId/versions',
          body: ruleVersionInput(latest.conditions, latest.action),
        ),
      ),
    );
    await loadRule(ruleId);
    return ruleById(ruleId)?.version(created.version) ?? created;
  }

  @override
  Future<void> updateDraftAsync(
    String ruleId,
    int version, {
    required List<Condition> conditions,
    required RuleAction action,
  }) async {
    await client.patch(
      '/rules/$ruleId/versions/$version',
      body: ruleVersionInput(conditions, action),
    );
    await loadRule(ruleId);
  }

  /// The API cannot delete a draft; the editor hides the action.
  @override
  Future<void> deleteDraftAsync(String ruleId, int version) async =>
      throw const DomainError(
        'forbidden',
        'Deleting a draft is not supported by the API',
      );

  @override
  Future<void> startShadowAsync(String ruleId, int version) async {
    await client.post('/rules/$ruleId/versions/$version/shadow');
    await loadRule(ruleId);
  }

  @override
  Future<Backtest> runBacktestAsync(String ruleId, int version) async {
    final backtest = backtestFromJson(
      asJson(await client.post('/rules/$ruleId/versions/$version/backtest')),
    );
    await loadRule(ruleId);
    return backtest;
  }

  @override
  Future<void> submitForApprovalAsync(String ruleId, int version) async {
    await client.post('/rules/$ruleId/versions/$version/submit');
    await loadRule(ruleId);
  }

  @override
  Future<void> approveAsync(String ruleId, int version) async {
    await client.post('/rules/$ruleId/versions/$version/approve');
    await loadRule(ruleId);
  }

  @override
  Future<void> rejectAsync(String ruleId, int version, String reason) async {
    await client.post(
      '/rules/$ruleId/versions/$version/reject',
      body: {'reason': reason},
    );
    await loadRule(ruleId);
  }

  @override
  bool canApprove(RuleVersion v) {
    final user = currentUser;
    return user != null &&
        user.can(PermissionCode.RULE_APPROVE) &&
        v.status == RuleStatus.PENDING_APPROVAL &&
        user.id != v.createdBy.id;
  }

  /// Only filled for users who can list users (`USER_ADMIN`).
  @override
  List<AppUser> approversFor(RuleVersion v) => List.unmodifiable(
    users.where(
      (user) =>
          user.active &&
          user.can(PermissionCode.RULE_APPROVE) &&
          user.id != v.createdBy.id,
    ),
  );
}
