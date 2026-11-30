import '../domain_error.dart';
import '../models/models.dart';
import 'api_store_base.dart';
import 'json_common.dart';
import 'json_simulator.dart';

/// The simulator: runs through POST /simulator/runs (agent D).
///
/// The screen asks for one event per tick; each tick is one call with
/// `count: 1`. Some scenarios decide several transactions per call (ATO two
/// transfers, CARD_FRAUD at least three, ORIGINATION three), so the extra
/// events of a call are queued and served on the next ticks of the same run
/// before calling the API again. Leftovers are dropped when a new run starts
/// (they are already stored and decided in the backend).
///
/// ORIGINATION always creates a brand-new customer server-side and ignores
/// `customerId`, so a run cannot continue with the same customer: each call
/// creates one customer and yields its three transfers.
/// [createOriginationCustomerAsync] makes the first call, so the customer it
/// returns is the real one, and queues its events for the first ticks.
mixin ApiSimulator on ApiStoreBase {
  static const int _pageSize = 100; // the contract's maximum `size`
  static const int _maxRunCount = 50; // the contract's maximum `count`

  List<Customer> _customers = const [];
  int _runCounter = 0;
  final List<SimulationEvent> _pending = [];
  String? _pendingKey;

  @override
  List<Customer> get customers => List.unmodifiable(_customers);

  @override
  Customer? customerById(String id) {
    for (final customer in _customers) {
      if (customer.id == id) return customer;
    }
    return null;
  }

  @override
  int get nextRunNumber => _runCounter + 1;

  @override
  Future<void> loadAll({required bool initial}) async {
    await super.loadAll(initial: initial);
    if (!initial) return;
    if (!can(PermissionCode.SIMULATOR_RUN)) {
      _customers = const [];
      return;
    }
    final loaded = <Customer>[];
    for (var page = 0; ; page++) {
      final json = asJson(
        await client.get(
          '/customers',
          query: {'page': page, 'size': _pageSize},
        ),
      );
      final items = asJsonList(json['items']);
      loaded.addAll(items.map(customerFromJson));
      if (items.length < _pageSize || loaded.length >= toInt(json['total'])) {
        break;
      }
    }
    _customers = loaded;
  }

  @override
  void clearCaches() {
    super.clearCaches();
    _customers = const [];
    _runCounter = 0;
    _pending.clear();
    _pendingKey = null;
  }

  @override
  Future<int> startRunAsync() async {
    _requireSimulator();
    _runCounter++;
    _pending.clear();
    _pendingKey = null;
    notifyListeners();
    return _runCounter;
  }

  @override
  Future<Customer> createOriginationCustomerAsync() async {
    _requireSimulator();
    final result = await _run(Scenario.ORIGINATION, null);
    _queue(_key(Scenario.ORIGINATION, null, _runCounter), result.events);
    notifyListeners();
    return result.customer;
  }

  @override
  Future<SimulationEvent> simulateOneAsync({
    required Scenario scenario,
    required String customerId,
    required int runNumber,
    required int index,
    int runTotal = 1,
  }) async {
    _requireSimulator();
    final origination = scenario == Scenario.ORIGINATION;
    final key = _key(scenario, origination ? null : customerId, runNumber);
    if (_pendingKey != key || _pending.isEmpty) {
      // NORMAL asks for the rest of the run in one call: the backend spaces
      // one call's transactions 15 minutes apart, while separate calls all
      // land at "now" and trip VELOCITY_1H.
      final count = scenario == Scenario.NORMAL
          ? (runTotal - index).clamp(1, _maxRunCount)
          : 1;
      final result = await _run(
        scenario,
        origination ? null : customerId,
        count: count,
      );
      _queue(key, result.events);
    }
    if (_pending.isEmpty) {
      throw const DomainError(
        'unavailable',
        'The simulator produced no transaction',
      );
    }
    final event = _pending.removeAt(0);
    notifyListeners();
    return event;
  }

  Future<({Customer customer, List<SimulationEvent> events})> _run(
    Scenario scenario,
    String? customerId, {
    int count = 1,
  }) async {
    final result = simulationResultFromJson(
      asJson(
        await client.post(
          '/simulator/runs',
          body: {
            'scenario': scenario.code,
            'customerId': ?customerId,
            'count': count,
          },
        ),
      ),
    );
    if (customerById(result.customer.id) == null) {
      _customers = [result.customer, ..._customers];
    }
    return result;
  }

  void _queue(String key, List<SimulationEvent> events) {
    _pendingKey = key;
    _pending
      ..clear()
      ..addAll(events);
  }

  static String _key(Scenario scenario, String? customerId, int runNumber) =>
      '$runNumber/${scenario.name}/${customerId ?? ''}';

  void _requireSimulator() {
    if (!can(PermissionCode.SIMULATOR_RUN)) {
      throw const DomainError('forbidden', 'SIMULATOR_RUN is required');
    }
  }
}
