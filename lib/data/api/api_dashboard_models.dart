import '../mock/mock_seed.dart';
import '../models/models.dart';
import 'api_store_base.dart';
import 'json_common.dart';
import 'json_dashboard_models.dart';

/// Dashboard metrics and models: list, retrain (agent B).
mixin ApiDashboardModels on ApiStoreBase {
  DashboardMetrics? _metrics;
  ModelVersion? _metricsActiveModel;
  List<ModelVersion> _models = const [];

  @override
  DashboardMetrics get metrics => _metrics ?? MockSeed.emptyMetrics(now);

  @override
  List<ModelVersion> get models => List.unmodifiable(_models);

  /// The ACTIVE model from the registry; without `MODEL_READ`, the one the
  /// dashboard metrics carry.
  @override
  ModelVersion? get activeModel {
    for (final model in _models) {
      if (model.status == ModelStatus.ACTIVE) return model;
    }
    return _metricsActiveModel;
  }

  @override
  Future<void> loadAll({required bool initial}) async {
    await super.loadAll(initial: initial);
    // Both reload on every poll: the dashboard is live and the
    // decision-service may activate a model by itself.
    await Future.wait([_reloadMetrics(), _reloadModels()]);
  }

  Future<void> _reloadMetrics() async {
    if (!can(PermissionCode.DASHBOARD_READ)) {
      _metrics = null;
      _metricsActiveModel = null;
      return;
    }
    final json = asJson(await client.get('/dashboard/metrics'));
    _metrics = dashboardMetricsFromJson(json, now);
    _metricsActiveModel = dashboardActiveModelFromJson(json);
  }

  Future<void> _reloadModels() async {
    if (!can(PermissionCode.MODEL_READ)) {
      _models = const [];
      return;
    }
    final models = [
      for (final json in asJsonList(await client.get('/models')))
        modelVersionFromJson(json),
    ];
    models.sort((a, b) => _versionNumber(b).compareTo(_versionNumber(a)));
    _models = models;
  }

  static int _versionNumber(ModelVersion model) =>
      int.tryParse(model.version.replaceFirst(RegExp(r'^v'), '')) ?? 0;

  @override
  void clearCaches() {
    super.clearCaches();
    _metrics = null;
    _metricsActiveModel = null;
    _models = const [];
  }

  /// Can take a few minutes: the scoring-service builds the features first.
  @override
  Future<ModelVersion> retrainNowAsync() async {
    final created = modelVersionFromJson(
      asJson(await client.post('/models/retrain')),
    );
    await _reloadModels();
    if (can(PermissionCode.DASHBOARD_READ)) await _reloadMetrics();
    notifyListeners();
    return created;
  }
}
