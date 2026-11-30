import '../models/models.dart';
import 'api_store_base.dart';
import 'json_cases.dart';
import 'json_common.dart';

/// The queue order of `model.md` §7 (same as the mock store): BLOCK first,
/// then score descending with null last, then oldest first.
int _compareQueueOrder(CaseView a, CaseView b) {
  final byVerdict = b.verdict.index.compareTo(a.verdict.index);
  if (byVerdict != 0) return byVerdict;

  final scoreA = a.score;
  final scoreB = b.score;
  if (scoreA != scoreB) {
    if (scoreA == null) return 1;
    if (scoreB == null) return -1;
    return scoreB.compareTo(scoreA);
  }
  return a.openedAt.compareTo(b.openedAt);
}

/// Cases: the queue, the case detail, take and resolve (agent A).
///
/// `GET /cases` returns summaries, while the screens need the full
/// [CaseView]; each listed case's detail is cached by id and fetched again
/// only when its summary changes.
mixin ApiCases on ApiStoreBase {
  /// Full details by case id (listed cases plus any opened by URL).
  final Map<String, CaseView> _details = {};

  /// The summary key each cached detail was fetched for.
  final Map<String, String> _detailKeys = {};

  /// Ids of the open (OPEN, IN_REVIEW) and recently resolved cases.
  List<String> _openIds = const [];
  List<String> _resolvedIds = const [];

  static const _openPageSize = 100;
  static const _resolvedPageSize = 50;

  List<CaseView> _views(List<String> ids) => [
    for (final id in ids) ?_details[id],
  ];

  List<CaseView> _queued(bool Function(CaseView) test) {
    final queue = _views(_openIds).where(test).toList()
      ..sort(_compareQueueOrder);
    return List.unmodifiable(queue);
  }

  static bool _isOpen(CaseView view) =>
      view.status == CaseStatus.OPEN || view.status == CaseStatus.IN_REVIEW;

  static bool _isUnassigned(CaseView view) =>
      view.status == CaseStatus.OPEN && view.assignedTo == null;

  @override
  List<CaseView> get openCases => _queued(_isOpen);

  @override
  List<CaseView> get unassignedCases => _queued(_isUnassigned);

  @override
  List<CaseView> get myCases {
    final userId = currentUser?.id;
    if (userId == null) return const [];
    return _queued(
      (view) =>
          view.status == CaseStatus.IN_REVIEW && view.assignedTo?.id == userId,
    );
  }

  @override
  List<CaseView> get resolvedToday {
    final today = now;
    final resolved = _views(_resolvedIds).where((view) {
      final resolvedAt = view.resolvedAt;
      return view.status == CaseStatus.RESOLVED &&
          resolvedAt != null &&
          resolvedAt.year == today.year &&
          resolvedAt.month == today.month &&
          resolvedAt.day == today.day;
    }).toList()..sort((a, b) => b.resolvedAt!.compareTo(a.resolvedAt!));
    return List.unmodifiable(resolved);
  }

  @override
  List<CaseView> get recentCases {
    final open = _views(_openIds).where(_isOpen).toList()
      ..sort((a, b) => b.openedAt.compareTo(a.openedAt));
    return List.unmodifiable(open.take(3));
  }

  @override
  CaseView? caseById(String id) => _details[id];

  @override
  int get openCaseCount => _views(_openIds).where(_isOpen).length;

  @override
  int get unassignedCaseCount => _views(_openIds).where(_isUnassigned).length;

  @override
  Future<void> loadAll({required bool initial}) async {
    await super.loadAll(initial: initial);
    await _reloadCases();
  }

  @override
  void clearCaches() {
    super.clearCaches();
    _details.clear();
    _detailKeys.clear();
    _openIds = const [];
    _resolvedIds = const [];
  }

  @override
  Future<void> loadCase(String caseId) async {
    await _fetchDetail(caseId);
    notifyListeners();
  }

  @override
  Future<void> takeCaseAsync(String caseId) async {
    await client.post('/cases/$caseId/take');
    await _fetchDetail(caseId);
    await _reloadCases();
    notifyListeners();
  }

  @override
  Future<void> resolveCaseAsync(
    String caseId,
    CaseLabel label, {
    String? notes,
  }) async {
    await client.post(
      '/cases/$caseId/resolve',
      body: {'label': label.code, 'notes': ?notes},
    );
    await _fetchDetail(caseId);
    await _reloadCases();
    notifyListeners();
  }

  Future<void> _fetchDetail(String caseId) async {
    final json = asJson(await client.get('/cases/$caseId'));
    _details[caseId] = caseViewFromJson(json);
    _detailKeys[caseId] = caseSummaryKey(json);
  }

  /// Lists the open and resolved cases, then fetches, concurrently, the
  /// details that are missing or whose summary changed.
  Future<void> _reloadCases() async {
    final pages = await Future.wait([
      client.get(
        '/cases',
        query: {
          'status': [CaseStatus.OPEN.code, CaseStatus.IN_REVIEW.code],
          'size': _openPageSize,
        },
      ),
      client.get(
        '/cases',
        query: {
          'status': [CaseStatus.RESOLVED.code],
          'size': _resolvedPageSize,
        },
      ),
    ]);
    final open = asJsonList(asJson(pages[0])['items']);
    final resolved = asJsonList(asJson(pages[1])['items']);

    final stale = <String>{
      for (final summary in [...open, ...resolved])
        if (_detailKeys[summary['id']] != caseSummaryKey(summary))
          summary['id'] as String,
    };
    await Future.wait(stale.map(_fetchDetail));

    _openIds = [for (final summary in open) summary['id'] as String];
    _resolvedIds = [for (final summary in resolved) summary['id'] as String];
  }
}
