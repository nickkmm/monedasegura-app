import '../models/models.dart';
import 'json_common.dart';

/// Parsers for the cases schemas of `decision-api.yaml`.

/// The parts of a CaseSummary that change over a case's life; a detail is
/// fetched again when this key changes.
String caseSummaryKey(Json json) => [
  json['status'],
  asJsonOrNull(json['assignedTo'])?['id'],
  json['label'],
  json['resolvedAt'],
].join('|');

Json? asJsonOrNull(Object? value) => value == null ? null : asJson(value);

/// A CaseDetail as the app's [CaseView].
CaseView caseViewFromJson(Json json) {
  final transaction = transactionFromJson(asJson(json['transaction']));
  final decision = decisionFromJson(asJson(json['decision']));
  return CaseView(
    fraudCase: FraudCase(
      id: json['id'] as String,
      decisionId: decision.id,
      status: CaseStatus.fromCode(json['status'] as String),
      label: json['label'] == null
          ? null
          : CaseLabel.fromCode(json['label'] as String),
      notes: json['notes'] as String?,
      assignedTo: userRefOrNull(json['assignedTo']),
      openedAt: parseTime(json['openedAt']),
      resolvedAt: parseTimeOrNull(json['resolvedAt']),
    ),
    transaction: transaction,
    decision: decision,
    customer: customerFromJson(asJson(json['customer'])),
    device: deviceFor(transaction),
  );
}
