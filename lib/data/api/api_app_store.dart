import 'api_cases.dart';
import 'api_dashboard_models.dart';
import 'api_rules.dart';
import 'api_simulator.dart';
import 'api_store_base.dart';

/// The [AppStore] backed by the decision-service.
class ApiAppStore extends ApiStoreBase
    with ApiCases, ApiDashboardModels, ApiRules, ApiSimulator {
  ApiAppStore(super.client, {super.clock});
}
