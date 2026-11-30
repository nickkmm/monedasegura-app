import '../mock/mock_seed.dart';
import '../models/models.dart';
import 'json_common.dart';

/// Parsers for `ModelVersion` and `DashboardMetrics` (`decision-api.yaml`).

ModelVersion modelVersionFromJson(Json json) {
  final metrics = asJson(json['metrics'] ?? const {});
  final gate = json['qualityGate'];
  return ModelVersion(
    id: json['id'] as String,
    version: json['version'] as String,
    algorithm: json['algorithm'] as String? ?? 'LIGHTGBM',
    trigger: ModelTrigger.fromCode(json['trigger'] as String),
    trainedBy: userRefOrNull(json['trainedBy']),
    status: ModelStatus.fromCode(json['status'] as String),
    metrics: ModelMetrics(
      prAuc: toDoubleOrNull(metrics['prAuc']) ?? 0,
      precision: toDoubleOrNull(metrics['precision']) ?? 0,
      recall: toDoubleOrNull(metrics['recall']) ?? 0,
      featureImportance: {
        for (final entry in asJson(
          metrics['featureImportance'] ?? const {},
        ).entries)
          if (entry.value != null) entry.key: toDouble(entry.value),
      },
    ),
    qualityGate: gate == null ? null : _qualityGateFromJson(asJson(gate)),
    trainedAt: parseTime(json['trainedAt']),
    trainingRows: toInt(metrics['rows'] ?? 0),
    fraudsSeen: toInt(metrics['positives'] ?? 0),
  );
}

QualityGate _qualityGateFromJson(Json json) => QualityGate(
  passed: json['passed'] as bool? ?? false,
  checks: [
    for (final check in asJsonList(json['checks']))
      (
        name: check['name'] as String,
        passed: check['passed'] as bool? ?? false,
      ),
  ],
);

/// The API has no hourly breakdown nor yesterday's count: 24 empty buckets
/// and `previousDecisions = 0` (the dashboard then hides the comparison).
DashboardMetrics dashboardMetricsFromJson(Json json, DateTime now) {
  final verdicts = asJson(json['verdicts'] ?? const {});
  final latency = asJson(json['latencyMs'] ?? const {});
  return DashboardMetrics(
    from: parseTime(json['from']),
    to: parseTime(json['to']),
    decisions: toInt(json['decisions'] ?? 0),
    verdicts: {
      for (final verdict in Verdict.values)
        verdict: toInt(verdicts[verdict.code] ?? 0),
    },
    latencyP50: toInt(latency['p50'] ?? 0),
    latencyP95: toInt(latency['p95'] ?? 0),
    latencyP99: toInt(latency['p99'] ?? 0),
    degradedRate: toDoubleOrNull(json['degradedRate']) ?? 0,
    openCases: toInt(json['openCases'] ?? 0),
    alerts: [
      for (final alert in asJsonList(json['alerts']))
        DashboardAlert(
          type: alert['type'] as String,
          message: alert['message'] as String? ?? '',
          at: parseTime(alert['at']),
        ),
    ],
    previousDecisions: 0,
    hourly: MockSeed.emptyMetrics(now).hourly,
  );
}

/// The `activeModel` embedded in the metrics, or null.
ModelVersion? dashboardActiveModelFromJson(Json json) {
  final model = json['activeModel'];
  return model == null ? null : modelVersionFromJson(asJson(model));
}
