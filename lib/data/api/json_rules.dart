import '../models/models.dart';
import 'json_common.dart';

/// Parsers and request bodies for the rules schemas of `decision-api.yaml`.

Object _conditionValue(ConditionOp op, Object? value) {
  if (op == ConditionOp.inList) {
    final items = value is List ? value : [value];
    return [for (final item in items) '$item'];
  }
  return value ?? '';
}

Condition conditionFromJson(Json json) {
  final op = ConditionOp.fromCode(json['op'] as String);
  return Condition(
    json['feature'] as String,
    op,
    _conditionValue(op, json['value']),
  );
}

Json conditionToJson(Condition condition) => {
  'feature': condition.feature,
  'op': condition.op.code,
  'value': condition.value,
};

/// The `RuleVersionInput` body: a `ConditionSet` and an action.
Json ruleVersionInput(List<Condition> conditions, RuleAction action) => {
  'condition': {
    'all': [for (final condition in conditions) conditionToJson(condition)],
  },
  'action': action.code,
};

ShadowStats? shadowStatsFromJson(Object? value) {
  if (value == null) return null;
  final json = asJson(value);
  return ShadowStats(
    since: parseTime(json['since']),
    evaluated: toInt(json['evaluated']),
    matched: toInt(json['matched']),
    verdictChanges: toInt(json['verdictChanges']),
  );
}

BacktestCounts? backtestCountsFromJson(Object? value) {
  if (value == null) return null;
  final json = asJson(value);
  return BacktestCounts(
    truePositives: toInt(json['truePositives']),
    falsePositives: toInt(json['falsePositives']),
    falseNegatives: toInt(json['falseNegatives']),
    trueNegatives: toInt(json['trueNegatives']),
  );
}

Backtest backtestFromJson(Json json) => Backtest(
  runAt: parseTime(json['runAt']),
  casesEvaluated: toInt(json['casesEvaluated']),
  candidate: backtestCountsFromJson(json['candidate'])!,
  active: backtestCountsFromJson(json['active']),
);

RuleVersion ruleVersionFromJson(Json json) => RuleVersion(
  ruleId: json['ruleId'] as String,
  version: toInt(json['version']),
  conditions: [
    for (final condition in asJsonList(
      asJson(json['condition'] ?? const {})['all'],
    ))
      conditionFromJson(condition),
  ],
  action: RuleAction.fromCode(json['action'] as String),
  status: RuleStatus.fromCode(json['status'] as String),
  createdBy: userRefFromJson(asJson(json['createdBy'])),
  createdAt: parseTime(json['createdAt']),
  approvedBy: userRefOrNull(json['approvedBy']),
  approvedAt: parseTimeOrNull(json['approvedAt']),
  rejectionReason: json['rejectionReason'] as String?,
  shadowStats: shadowStatsFromJson(json['shadowStats']),
  backtest: json['backtest'] == null
      ? null
      : backtestFromJson(asJson(json['backtest'])),
);

/// A `RuleDetail`. Versions newest first; the rule's creation time is its
/// oldest version's (the API has no rule `createdAt`).
RuleView ruleViewFromJson(Json json) {
  final versions = [
    for (final version in asJsonList(json['versions']))
      ruleVersionFromJson(version),
  ]..sort((a, b) => b.version.compareTo(a.version));
  return RuleView(
    rule: Rule(
      id: json['id'] as String,
      code: json['code'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      createdAt: versions.isEmpty ? DateTime.now() : versions.last.createdAt,
    ),
    versions: versions,
  );
}
