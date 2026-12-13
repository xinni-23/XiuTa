import 'package:flutter_test/flutter_test.dart';
import 'package:mad_assignment_xiuta/admin/admin_report_service.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';

class _ReportRepository extends Fake implements AdminReportRepository {
  final pending = ReportModel(
    id: 'report-id',
    clientRequestId: 'request-id',
    reportCode: 'REPORT-1',
    reporterId: 'reporter-id',
    locationId: 'location-id',
    roomId: 'room-id',
    categoryId: 'category-id',
    description: 'Light needs repair',
    status: 'pending',
    createdAt: '2026-12-13T00:00:00Z',
    updatedAt: '2026-12-13T00:00:00Z',
  );
  AdminReportData? cached;
  var directoryAvailable = true;

  @override
  Future<AdminReportData> getLocalData() async => const AdminReportData();

  @override
  Future<AdminReportData> getRemoteData() async {
    if (!directoryAvailable) throw StateError('Directory request failed');
    return AdminReportData(reports: [pending]);
  }

  @override
  Future<ReportModel?> updateStatus({
    required String reportId,
    required String currentStatus,
    required String nextStatus,
    required String remark,
  }) async => ReportModel.fromJson({
    ...pending.toMap(),
    'status': nextStatus,
    'admin_remark': remark,
  });

  @override
  Future<List<ReportHistoryModel>> getReportHistory(String reportId) async {
    throw StateError('History request failed');
  }

  @override
  Future<void> saveLocalData(AdminReportData data) async => cached = data;
}

void main() {
  test('Keeps the saved status when report history is unavailable', () async {
    final repository = _ReportRepository();
    final provider = AdminReportProvider(repository);
    addTearDown(provider.dispose);
    await provider.loadReports();
    repository.directoryAvailable = false;

    final skippedStep = await provider.updateStatus(
      reportId: repository.pending.id,
      nextStatus: 'completed',
    );
    expect(skippedStep, isFalse);

    final saved = await provider.updateStatus(
      reportId: repository.pending.id,
      nextStatus: 'in_progress',
      remark: 'Maintenance assigned',
    );

    expect(saved, isTrue);
    expect(provider.getReport(repository.pending.id)?.status, 'in_progress');
    expect(
      provider.getReport(repository.pending.id)?.adminRemark,
      'Maintenance assigned',
    );
    expect(repository.cached?.reports.single.status, 'in_progress');
    expect(provider.isOffline, isFalse);
  });
}
