import '../models/models.dart';
import 'json_common.dart';

/// A `SimulationResult` (`decision-api.yaml`): the customer the run used (or
/// created, for ORIGINATION) and one event per decided transaction, in
/// submission order. Session events are not shown by the app.
({Customer customer, List<SimulationEvent> events}) simulationResultFromJson(
  Json json,
) {
  final customer = customerFromJson(asJson(json['customer']));
  return (
    customer: customer,
    events: [
      for (final result in asJsonList(json['results']))
        SimulationEvent(
          transaction: transactionFromJson(asJson(result['transaction'])),
          decision: decisionFromJson(asJson(result['decision'])),
          customer: customer,
        ),
    ],
  );
}
