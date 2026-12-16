import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mad_assignment_xiuta/accounts/account_service.dart';
import 'package:mad_assignment_xiuta/database_service.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';

// Remote and local report data management.
class AdminReportRepository {
  final supabase = Supabase.instance.client;
  final DatabaseService local;

  AdminReportRepository(String userId)
      : local = DatabaseService(ownerId: userId);

  void _checkUser() {
    if (supabase.auth.currentUser?.id != local.ownerId) {
      throw StateError('Invalid user session.');
    }
  }

  Future<List<Map<String, dynamic>>> _fetch(String table, {String columns = '*'}) async {
    _checkUser();
    final records = <Map<String, dynamic>>[];
    const pageSize = 500;

    for (int start = 0; ; start += pageSize) {
      final rows = await supabase
          .from(table)
          .select(columns)
          .order('id')
          .range(start, start + pageSize - 1)
          .timeout(const Duration(seconds: 20));

      records.addAll(rows);
      if (rows.length < pageSize) break;
    }

    _checkUser();
    return records;
  }

  Future<AdminReportData> getRemoteData() async {
    final reports = await _fetch('facility_reports');
    final photos = await _fetch('report_photos');
    final history = await _fetch('report_status_history');
    final profiles = await _fetch('profiles', columns: 'id,institutional_id,full_name,role');
    final locations = await _fetch('facility_locations');
    final rooms = await _fetch('facility_rooms');
    final categories = await _fetch('facility_categories');

    return AdminReportData(
      reports: reports.map(ReportModel.fromJson).toList(),
      photos: photos.map(ReportPhotoModel.fromJson).toList(),
      history: history.map(ReportHistoryModel.fromJson).toList(),
      profiles: profiles.map(_reporterFields).toList(),
      locations: locations.map(FacilityLocationModel.fromJson).toList(),
      rooms: rooms.map(FacilityRoomModel.fromJson).toList(),
      categories: categories.map(FacilityCategoryModel.fromJson).toList(),
    );
  }

  // Only retain the profile fields required by report management.
  Map<String, dynamic> _reporterFields(Map<String, dynamic> row) {
    return {
      'id': row['id'],
      'institutional_id': row['institutional_id'],
      'full_name': row['full_name'],
      'role': row['role'],
    };
  }

  Future<AdminReportData> getLocalData() async {
    _checkUser();
    final db = await local.database;

    return db.transaction((txn) async {
      Future<List<Map<String, dynamic>>> read(String table) async {
        return txn.query(
          table,
          where: 'owner_id = ?',
          whereArgs: [local.ownerId],
        );
      }

      final reports = await read('facility_reports');
      final history = await read('report_status_history');
      Future<List<Map<String, dynamic>>> readDirectory(String key) async {
        final rows = await txn.query('local_cache',
            where: 'owner_id = ? AND cache_key = ?',
            whereArgs: [local.ownerId, key]);
        return rows.isEmpty ? [] : decodeReporterDirectory(rows.first['json_value'] as String);
      }
      final photos = await readDirectory('report_photos');
      final locations = await readDirectory('report_locations');
      final rooms = await readDirectory('report_rooms');
      final categories = await readDirectory('report_categories');
      final cached = await txn.query(
        'local_cache',
        where: 'owner_id = ? AND cache_key = ?',
        whereArgs: [local.ownerId, 'reporter_directory'],
      );
      final profiles = cached.isEmpty
          ? <Map<String, dynamic>>[]
          : decodeReporterDirectory(cached.first['json_value'] as String);

      return AdminReportData(
        reports: reports.map(ReportModel.fromJson).toList(),
        photos: photos.map(ReportPhotoModel.fromJson).toList(),
        history: history.map(ReportHistoryModel.fromJson).toList(),
        profiles: profiles,
        locations: locations.map(FacilityLocationModel.fromJson).toList(),
        rooms: rooms.map(FacilityRoomModel.fromJson).toList(),
        categories: categories.map(FacilityCategoryModel.fromJson).toList(),
      );
    });
  }

  Future<void> saveLocalData(AdminReportData data) async {
    _checkUser();
    final db = await local.database;

    // Do not replace facility caches owned by MaintenanceRepository.
    final tables = <String, List<Map<String, dynamic>>>{
      'facility_reports': data.reports.map((r) => r.toMap()).toList(),
      'report_status_history': data.history.map((h) => h.toMap()).toList(),
    };

    await db.transaction((txn) async {
      for (final entry in tables.entries) {
        await txn.delete(
          entry.key,
          where: 'owner_id = ?',
          whereArgs: [local.ownerId],
        );

        for (final row in entry.value) {
          await txn.insert(entry.key, {...row, 'owner_id': local.ownerId});
        }
      }

      final directories = <String, Object>{
        'reporter_directory': data.profiles,
        'report_photos': data.photos.map((p) => p.toMap()).toList(),
        'report_locations': data.locations.map((r) => r.toMap()).toList(),
        'report_rooms': data.rooms.map((r) => r.toMap()).toList(),
        'report_categories': data.categories.map((r) => r.toMap()).toList(),
      };

      for (final entry in directories.entries) {
        await txn.delete('local_cache',
            where: 'owner_id = ? AND cache_key = ?',
            whereArgs: [local.ownerId, entry.key]);
        await txn.insert('local_cache', {
          'owner_id': local.ownerId,
          'cache_key': entry.key,
          'json_value': jsonEncode(entry.value),
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        });
      }
    });
  }

  // Update only the expected current status to prevent stale writes.
  // The database trigger validates the transition and creates history
  // and notification records in the same transaction.
  Future<ReportModel?> updateStatus({
    required String reportId,
    required String currentStatus,
    required String nextStatus,
    required String remark,
  }) async {
    _checkUser();

    final text = remark.trim();

    if (!allowedReportStatuses(currentStatus).contains(nextStatus)) {
      throw ArgumentError('This status change is not allowed.');
    }
    if (nextStatus == 'rejected' && text.isEmpty) {
      throw ArgumentError('Please enter a rejection reason.');
    }
    if (text.runes.length > 500) {
      throw ArgumentError('Remarks must not exceed 500 characters.');
    }

    await AccountService(supabase).requireOnlineAdmin(ownerId: local.ownerId);
    final updated = await supabase
        .from('facility_reports')
        .update({
      'status': nextStatus,
      'admin_remark': text.isEmpty ? null : text,
      'rejection_reason': nextStatus == 'rejected' ? text : null,
    })
        .eq('id', reportId)
        .eq('status', currentStatus)
        .select()
        .maybeSingle()
        .timeout(const Duration(seconds: 20));

    _checkUser();
    return updated == null ? null : ReportModel.fromJson(updated);
  }

  Future<List<ReportHistoryModel>> getReportHistory(String reportId) async {
    _checkUser();
    final rows = await supabase
        .from('report_status_history')
        .select()
        .eq('report_id', reportId)
        .timeout(const Duration(seconds: 20));
    _checkUser();
    return rows.map(ReportHistoryModel.fromJson).toList();
  }

  Future<String> getPhotoUrl(String path) async {
    _checkUser();
    return supabase.storage.from('report-photos').createSignedUrl(path, 3600);
  }
}

// A snapshot shared by the dashboard and report pages.
class ReportPhotoModel {
  final String id, reportId, photoPath, createdAt;
  const ReportPhotoModel({required this.id, required this.reportId, required this.photoPath, required this.createdAt});
  factory ReportPhotoModel.fromJson(Map<String, dynamic> row) => ReportPhotoModel(id: row['id'] as String, reportId: row['report_id'] as String, photoPath: row['photo_path'] as String, createdAt: row['created_at'] as String);
  Map<String, dynamic> toMap() => {'id': id, 'report_id': reportId, 'photo_path': photoPath, 'created_at': createdAt};
}

class AdminReportData {
  final List<ReportPhotoModel> photos;
  final List<ReportModel> reports;
  final List<ReportHistoryModel> history;
  final List<Map<String, dynamic>> profiles;
  final List<FacilityLocationModel> locations;
  final List<FacilityRoomModel> rooms;
  final List<FacilityCategoryModel> categories;

  const AdminReportData({
    this.reports = const [],
    this.photos = const [],
    this.history = const [],
    this.profiles = const [],
    this.locations = const [],
    this.rooms = const [],
    this.categories = const [],
  });

  AdminReportData withUpdatedReport(
      ReportModel updated,
      List<ReportHistoryModel>? updatedHistory,
      ) {
    return AdminReportData(
      reports: [
        for (final report in reports)
          report.id == updated.id ? updated : report,
      ],
      history: updatedHistory == null
          ? history
          : [
        ...history.where((entry) => entry.reportId != updated.id),
        ...updatedHistory,
      ],
      photos: photos,
      profiles: profiles,
      locations: locations,
      rooms: rooms,
      categories: categories,
    );
  }
}

List<Map<String, dynamic>> decodeReporterDirectory(String value) {
  return (jsonDecode(value) as List)
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList();
}

// Shared transition rules for the repository and provider.
List<String> allowedReportStatuses(String currentStatus) {
  switch (currentStatus) {
    case 'pending':
      return ['in_progress', 'rejected'];
    case 'in_progress':
      return ['completed'];
    default:
      return [];
  }
}

// State management for the admin dashboard and report pages.
class AdminReportProvider extends ChangeNotifier {
  final AdminReportRepository repository;
  AdminReportData _data = const AdminReportData();

  bool isLoading = false;
  bool isSaving = false;
  bool isOffline = false;
  String? errorMessage;
  String? cacheWarning;
  bool _disposed = false;
  bool _reloadRequested = false;

  final bool readOnly;

  AdminReportProvider(this.repository, {this.readOnly = false}) {
    isOffline = readOnly;
  }

  List<ReportModel> get reports => List.unmodifiable(_data.reports);
  int get totalReports => _data.reports.length;
  int countStatus(String status) =>
      _data.reports.where((report) => report.status == status).length;

  List<ReportModel> get recentReports =>
      filterReports().take(3).toList();

  List<String> getPhotoPaths(String reportId) {
    final photos = _data.photos.where((p) => p.reportId == reportId).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final legacy = getReport(reportId)?.photoPath;
    return <String>{if (legacy != null && legacy.trim().isNotEmpty) legacy, ...photos.map((p) => p.photoPath)}.toList();
  }

  ReportModel? getReport(String id) {
    for (final report in _data.reports) {
      if (report.id == id) return report;
    }
    return null;
  }

  String getLocationName(String id) {
    for (final location in _data.locations) {
      if (location.id == id) return location.name;
    }
    return 'Unknown location';
  }

  String getRoomName(String id) {
    for (final room in _data.rooms) {
      if (room.id == id) return room.name;
    }
    return 'Unknown room';
  }

  String getCategoryName(String id) {
    for (final category in _data.categories) {
      if (category.id == id) return category.name;
    }
    return 'Unknown category';
  }

  Map<String, dynamic>? getProfile(String id) {
    for (final profile in _data.profiles) {
      if (profile['id'] == id) return Map.unmodifiable(profile);
    }
    return null;
  }

  List<ReportHistoryModel> getHistory(String reportId) {
    return _data.history.where((h) => h.reportId == reportId).toList()
      ..sort((a, b) => _date(a.createdAt).compareTo(_date(b.createdAt)));
  }

  DateTime _date(String value) =>
      DateTime.tryParse(value) ?? DateTime.fromMillisecondsSinceEpoch(0);

  List<ReportModel> filterReports({
    String search = '',
    String status = 'all',
    bool newestFirst = true,
  }) {
    final query = search.trim().toLowerCase();
    final result = _data.reports.where((report) {
      final matchesStatus = status == 'all' || report.status == status;
      final text = [
        report.reportCode,
        report.description,
        getLocationName(report.locationId),
        getRoomName(report.roomId),
        getCategoryName(report.categoryId),
        getProfile(report.reporterId)?['full_name'] ?? '',
      ].join(' ').toLowerCase();

      return matchesStatus && text.contains(query);
    }).toList();

    result.sort((a, b) => newestFirst
        ? _date(b.createdAt).compareTo(_date(a.createdAt))
        : _date(a.createdAt).compareTo(_date(b.createdAt)));
    return result;
  }

  Future<void> loadReports() async {
    if (isSaving || _disposed) return;
    if (isLoading) {
      // A facility rename may have happened after the current load started.
      _reloadRequested = true;
      return;
    }
    isLoading = true;
    errorMessage = null;
    cacheWarning = null;
    notifyListeners();

    try {
      try {
        _data = await repository.getLocalData();
        notifyListeners();
      } catch (e) {
        debugPrint('Local report read error: $e');
        cacheWarning = 'Saved reports could not be loaded.';
      }

      if (readOnly) {
        errorMessage = 'Offline: showing saved reports.';
      } else {
        await _refreshRemote();
      }
    } finally {
      isLoading = false;
      notifyListeners();
      if (_reloadRequested && !_disposed) {
        _reloadRequested = false;
        await loadReports();
      }
    }
  }

  Future<void> _refreshRemote() async {
    try {
      _data = await repository.getRemoteData();
      isOffline = false;
      errorMessage = null;
    } catch (e) {
      debugPrint('Remote report refresh error: $e');
      isOffline = true;
      errorMessage = 'Unable to refresh reports. Showing available data.';
      return;
    }

    try {
      await repository.saveLocalData(_data);
      cacheWarning = null;
    } catch (e) {
      debugPrint('Local report cache error: $e');
      cacheWarning = 'Reports loaded, but could not be saved locally.';
    }
  }

  List<String> allowedStatuses(String currentStatus) =>
      allowedReportStatuses(currentStatus);

  Future<bool> updateStatus({
    required String reportId,
    required String nextStatus,
    String? expectedStatus,
    String remark = '',
  }) async {
    if (isSaving || isLoading || _disposed) return false;
    final report = getReport(reportId);
    final text = remark.trim();
    errorMessage = null;

    if (isOffline || readOnly) {
      errorMessage = 'Refresh reports before updating a status.';
    } else if (report == null ||
        (expectedStatus != null && report.status != expectedStatus) ||
        !allowedStatuses(report.status).contains(nextStatus)) {
      errorMessage = 'This status change is not allowed.';
    } else if (nextStatus == 'rejected' && text.isEmpty) {
      errorMessage = 'Please enter a rejection reason.';
    } else if (text.runes.length > 500) {
      errorMessage = 'Remarks must not exceed 500 characters.';
    }

    if (errorMessage != null) {
      notifyListeners();
      return false;
    }

    isSaving = true;
    notifyListeners();

    try {
      final ReportModel? updated;
      try {
        updated = await repository.updateStatus(
          reportId: reportId,
          currentStatus: report!.status,
          nextStatus: nextStatus,
          remark: text,
        );
      } on AdminAccessException catch (e) {
        if (e.offline) isOffline = true;
        errorMessage = e.message;
        return false;
      } catch (e) {
        debugPrint('Report status update error: $e');
        await _refreshRemote();
        errorMessage = e is PostgrestException && e.code == '42501'
            ? 'Your account does not have permission to update this report.'
            : 'Unable to confirm the status update. Check the latest status before retrying.';
        return false;
      }

      if (updated == null) {
        await _refreshRemote();
        errorMessage = getReport(reportId)?.status != report.status && !isOffline
            ? 'This report changed. Reopen it to see the latest status.'
            : 'The update was blocked. Refresh the report and check your access.';
        return false;
      }

      _data = _data.withUpdatedReport(updated, null);
      notifyListeners();

      try {
        final history = await repository.getReportHistory(reportId);
        _data = _data.withUpdatedReport(updated, history);
      } catch (e) {
        debugPrint('Updated report history could not be loaded: $e');
        errorMessage = 'Refresh the report to see the latest status history.';
      }

      try {
        await repository.saveLocalData(_data);
        cacheWarning = null;
      } catch (e) {
        debugPrint('Updated report could not be cached: $e');
        cacheWarning = 'The report was updated, but could not be saved locally.';
      }
      return true;
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }

  Future<String> getPhotoUrl(String path) => repository.getPhotoUrl(path);

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
