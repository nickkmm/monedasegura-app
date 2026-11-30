import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../app/nav_destination.dart';
import '../../data/domain_error.dart';
import '../../data/models/models.dart';
import '../../widgets/widgets.dart';
import 'simulator_page.dart';

/// The simulator: owns the configuration and the current run, sending one
/// transaction per timer tick and showing each decision as it arrives.
class SimulatorScreen extends StatefulWidget {
  const SimulatorScreen({super.key});

  @override
  State<SimulatorScreen> createState() => _SimulatorScreenState();
}

class _SimulatorScreenState extends State<SimulatorScreen> {
  static const Duration _tick = Duration(milliseconds: 400);
  static const int _maxCount = 50;

  final TextEditingController _countController = TextEditingController(
    text: '20',
  );

  Scenario _scenario = Scenario.ATO;
  String _customerId = '';
  String? _countError;
  int? _runNumber;
  int _runTotal = 0;
  List<SimulationEvent> _events = const [];
  RunState _state = RunState.idle;
  Timer? _timer;
  bool _starting = false;
  bool _inFlight = false;

  @override
  void initState() {
    super.initState();
    final customers = AppScope.read(context).customers;
    if (customers.isNotEmpty) {
      _customerId = customers
          .firstWhere(
            (c) => c.maskedName == 'Sofía V.',
            orElse: () => customers.first,
          )
          .id;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _countController.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_starting || _state == RunState.running) return;
    final count = int.tryParse(_countController.text.trim());
    if (count == null || count < 1 || count > _maxCount) {
      setState(() => _countError = 'Escribe un número entre 1 y 50.');
      return;
    }
    final store = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    _starting = true;
    try {
      final runNumber = await store.startRunAsync();
      final customerId = _scenario == Scenario.ORIGINATION
          ? (await store.createOriginationCustomerAsync()).id
          : _customerId;
      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _countError = null;
        _events = const [];
        _runTotal = count;
        _state = RunState.running;
        _runNumber = runNumber;
        _customerId = customerId;
      });
      _timer = Timer.periodic(_tick, (_) => _onTick());
    } on DomainError {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo iniciar la simulación.')),
      );
    } finally {
      _starting = false;
    }
  }

  Future<void> _onTick() async {
    // A tick that comes while the previous request is pending is skipped.
    if (_inFlight || _state != RunState.running) return;
    final store = AppScope.read(context);
    // Signing out clears the user before the route changes.
    if (!store.can(PermissionCode.SIMULATOR_RUN)) {
      _timer?.cancel();
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final runNumber = _runNumber!;
    _inFlight = true;
    try {
      final event = await store.simulateOneAsync(
        scenario: _scenario,
        customerId: _customerId,
        runNumber: runNumber,
        index: _events.length,
        runTotal: _runTotal,
      );
      // Stopped, left or restarted while the request was pending.
      if (!mounted || _state != RunState.running || _runNumber != runNumber) {
        return;
      }
      setState(() {
        _events = [event, ..._events];
        if (_events.length == _runTotal) {
          _timer?.cancel();
          _state = RunState.finished;
        }
      });
    } on DomainError {
      if (!mounted) return;
      _timer?.cancel();
      setState(() => _state = RunState.stopped);
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo simular la transacción.')),
      );
    } finally {
      _inFlight = false;
    }
  }

  void _stop() {
    _timer?.cancel();
    setState(() => _state = RunState.stopped);
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    return AppShell(
      active: NavDestination.simulator,
      title: 'Simulador',
      subtitle:
          'Crea transacciones de prueba para ver cómo responde el sistema',
      child: SimulatorPage(
        scenario: _scenario,
        customerId: _customerId,
        customers: store.customers,
        countController: _countController,
        countError: _countError,
        runNumber: _runNumber,
        runTotal: _runTotal,
        events: _events,
        state: _state,
        onScenario: (scenario) => setState(() => _scenario = scenario),
        onCustomer: (id) => setState(() => _customerId = id),
        onStart: _start,
        onStop: _stop,
      ),
    );
  }
}
