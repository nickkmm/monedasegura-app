import '../models/models.dart';

/// Parsers for the schemas several areas share (`decision-api.yaml`).
/// Fields the app has but the API lacks ("Prototype-only") get neutral values.

typedef Json = Map<String, dynamic>;

Json asJson(Object? value) => (value as Map).cast<String, dynamic>();

List<Json> asJsonList(Object? value) => [
  for (final item in (value as List? ?? const [])) asJson(item),
];

DateTime parseTime(Object? value) => DateTime.parse(value as String).toLocal();

DateTime? parseTimeOrNull(Object? value) =>
    value == null ? null : parseTime(value);

double toDouble(Object? value) => (value as num).toDouble();

double? toDoubleOrNull(Object? value) => (value as num?)?.toDouble();

int toInt(Object? value) => (value as num).toInt();

UserRef userRefFromJson(Json json) =>
    UserRef(id: json['id'] as String, fullName: json['fullName'] as String);

UserRef? userRefOrNull(Object? json) =>
    json == null ? null : userRefFromJson(asJson(json));

AppUser appUserFromJson(Json json) => AppUser(
  id: json['id'] as String,
  fullName: json['fullName'] as String,
  email: json['email'] as String,
  active: json['active'] as bool? ?? true,
  roles: [
    for (final code in (json['roles'] as List? ?? const []))
      RoleCode.fromCode(code as String),
  ],
);

Customer customerFromJson(Json json) => Customer(
  id: json['id'] as String,
  maskedName: json['maskedName'] as String,
  maskedDocument: json['maskedDocument'] as String,
  homeCity: json['homeCity'] as String,
  createdAt: parseTime(json['createdAt']),
  transactions30d: 0,
  previousFrauds: 0,
);

/// `deviceId` is null for seed transactions; the app model wants a string.
Transaction transactionFromJson(Json json) => Transaction(
  id: json['id'] as String,
  customerId: json['customerId'] as String,
  deviceId: json['deviceId'] as String? ?? '',
  type: TransactionType.fromCode(json['type'] as String),
  category: json['category'] as String?,
  amount: toInt(json['amount']),
  currency: json['currency'] as String? ?? 'COP',
  latitude: toDouble(json['latitude']),
  longitude: toDouble(json['longitude']),
  counterparty: json['counterparty'] as String?,
  source: TransactionSource.fromCode(json['source'] as String),
  scenario: json['scenario'] == null
      ? null
      : Scenario.fromCode(json['scenario'] as String),
  occurredAt: parseTime(json['occurredAt']),
);

RuleHit ruleHitFromJson(Json json) => RuleHit(
  ruleId: json['ruleId'] as String,
  ruleCode: json['ruleCode'] as String,
  version: toInt(json['version']),
  action: RuleAction.fromCode(json['action'] as String),
  matched: json['matched'] as bool,
  shadow: json['shadow'] as bool,
);

Decision decisionFromJson(Json json) => Decision(
  id: json['id'] as String,
  transactionId: json['transactionId'] as String,
  kind: DecisionKind.fromCode(json['kind'] as String),
  verdict: Verdict.fromCode(json['verdict'] as String),
  score: toDoubleOrNull(json['score']),
  modelVersion: json['modelVersion'] as String?,
  degraded: json['degraded'] as bool? ?? false,
  features: {
    for (final entry in asJson(json['features'] ?? const {}).entries)
      if (entry.value != null) entry.key: entry.value as Object,
  },
  ruleHits: [
    for (final hit in asJsonList(json['ruleHits'])) ruleHitFromJson(hit),
  ],
  latencyMs: toInt(json['latencyMs'] ?? 0),
  decidedAt: parseTime(json['decidedAt']),
  caseId: json['caseId'] as String?,
);

/// The API has no device schema: a stand-in built from the transaction.
Device deviceFor(Transaction transaction) => Device(
  id: transaction.deviceId,
  fingerprint: transaction.deviceId.length >= 6
      ? 'fp-${transaction.deviceId.substring(0, 6)}'
      : '—',
  os: DeviceOs.ANDROID,
  firstSeenAt: transaction.occurredAt,
);
