import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mad_assignment_xiuta/accounts/account_service.dart';
import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/database_service.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';

const duplicateFacilityLocationMessage = 'This facility location already exists.';
const duplicateFacilityAreaMessage = 'This area already exists in this location.';
const duplicateFacilityCategoryMessage = 'This facility category already exists.';

class MaintenanceRepository {
  final supabase = Supabase.instance.client;
  final DatabaseService local;

  MaintenanceRepository(String userId)
      : local = DatabaseService(ownerId: userId);

  void _checkUser() {
    if (supabase.auth.currentUser?.id != local.ownerId) {
      throw StateError('Invalid user session.');
    }
  }

  String? _optionalText(String? value) {
    final text = value?.trim();

    if (text == null || text.isEmpty) {
      return null;
    }
    return text;
  }

  // Validate required fields
  void _validateRequired(List<String> values) {
    if (values.any((value) => value.trim().isEmpty)) {
      throw ArgumentError('Please fill in all required fields.');
    }
  }

  // Retrieve all remote Supabase records
  Future<List<Map<String, dynamic>>> _getRemote(
      String table,
      ) async {
    _checkUser();

    final List<Map<String, dynamic>> records = [];
    const pageSize = 500;
    int start = 0;

    while (true) {
      final data = await supabase
          .from(table)
          .select()
          .order(table == 'facility_room_categories' ? 'room_id' : 'id')
          .order(table == 'facility_room_categories' ? 'category_id' : 'id')
          .range(start, start + pageSize - 1)
          .timeout(const Duration(seconds: 10));

      records.addAll(data);
      if (data.length < pageSize) {
        break;
      }
      start += pageSize;
    }
    _checkUser();
    if (table != 'facility_room_categories') records.sort(
          (a, b) => (a['name'] as String)
          .compareTo(b['name'] as String),
    );
    return records;
  }

  // Replace local cache with latest remote records
  Future<void> _saveLocal(
      String table,
      List<Map<String, dynamic>> records,
      ) async {
    _checkUser();

    final db = await local.database;

    await db.transaction((txn) async {
      await txn.delete(
        table,
        where: 'owner_id = ?',
        whereArgs: [local.ownerId],
      );

      for (final record in records) {
        await txn.insert(
          table,
          {
            ...record,
            'owner_id': local.ownerId,
          },
        );
      }
    });
  }

  // Compare names/codes without case differences or unnecessary spaces.
  String _duplicateKey(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  // Check all existing records, including inactive records.
  // Rooms are unique within their venue, while venues/categories are global.
  Future<void> _saveUniqueFacility({
    required String table,
    required String name,
    String? code,
    String? locationId,
    String? excludingId,
    required String duplicateMessage,
    required Future<void> Function() save,
  }) async {
    final nameKey = _duplicateKey(name);
    final codeKey = code == null ? null : _duplicateKey(code);
    final records = await _getRemote(table);

    final duplicate = records.any((record) {
      if (excludingId != null && record['id'] == excludingId) return false;
      if (locationId != null && record['location_id'] != locationId) return false;
      return _duplicateKey(record['name'] as String) == nameKey ||
          (codeKey != null &&
              _duplicateKey(record['code'] as String) == codeKey);
    });

    if (duplicate) throw ArgumentError(duplicateMessage);

    try {
      await save();
    } on PostgrestException catch (error) {
      // The unique indexes catch simultaneous writes from another admin.
      if (error.code != '23505') rethrow;
      throw ArgumentError(duplicateMessage);
    }
  }

  // Insert a remote Supabase record
  Future<void> _insertRemote(
      String table,
      Map<String, dynamic> data,
      ) async {
    await AccountService(supabase).requireOnlineAdmin(ownerId: local.ownerId);

    await supabase
        .from(table)
        .insert(data)
        .select('id')
        .single()
        .timeout(const Duration(seconds: 10));
  }

  // Update a remote Supabase record
  Future<void> _updateRemote(
      String table,
      String id,
      Map<String, dynamic> data,
      ) async {
    await AccountService(supabase).requireOnlineAdmin(ownerId: local.ownerId);

    await supabase
        .from(table)
        .update(data)
        .eq('id', id)
        .select('id')
        .single()
        .timeout(const Duration(seconds: 10));
  }


  // ========================================
  // FACILITY LOCATION MANAGEMENT
  // ========================================
  // Retrieve locations from SQLite
  Future<List<FacilityLocationModel>>
  getLocalLocations() async {
    final data = await local.read(
      'facility_locations',
      orderBy: 'name ASC',
    );
    return data
        .map(FacilityLocationModel.fromJson)
        .toList();
  }

  // Retrieve locations from Supabase
  Future<List<FacilityLocationModel>>
  getRemoteLocations() async {
    final data = await _getRemote(
      'facility_locations',
    );
    return data
        .map(FacilityLocationModel.fromJson)
        .toList();
  }

  // Save locations into SQLite
  Future<void> saveLocalLocations(
      List<FacilityLocationModel> locations,
      ) async {
    await _saveLocal(
      'facility_locations',
      locations.map((item) => item.toMap()).toList(),
    );
  }

  // Add location
  Future<void> addLocation(
      String name,
      String code,
      String? description,
      ) async {
    _validateRequired([name, code]);
    await _saveUniqueFacility(
      table: 'facility_locations',
      name: name,
      code: code,
      duplicateMessage: duplicateFacilityLocationMessage,
      save: () => _insertRemote('facility_locations', {
        'name': name.trim(),
        'code': code.trim(),
        'description': _optionalText(description),
        'is_active': true,
      }),
    );
  }

  // Update location
  Future<void> updateLocation(
      String id,
      String name,
      String code,
      String? description, {
        bool? isActive,
      }
      ) async {
    _validateRequired([name, code]);
    await _saveUniqueFacility(
      table: 'facility_locations',
      name: name,
      code: code,
      excludingId: id,
      duplicateMessage: duplicateFacilityLocationMessage,
      save: () => _updateRemote('facility_locations', id, {
        'name': name.trim(),
        if (isActive != null) 'is_active': isActive,
        'code': code.trim(),
        'description': _optionalText(description),
      }),
    );
  }

  // Deactivate or reactivate location
  Future<void> updateLocationStatus(
      String id,
      bool isActive,
      ) async {
    await _updateRemote(
      'facility_locations',
      id,
      {
        'is_active': isActive,
      },
    );
  }


  // ========================================
  // FACILITY ROOM MANAGEMENT
  // ========================================
  // Retrieve rooms from SQLite
  Future<List<FacilityRoomModel>>
  getLocalRooms() async {
    final data = await local.read(
      'facility_rooms',
      orderBy: 'name ASC',
    );
    return data
        .map(FacilityRoomModel.fromJson)
        .toList();
  }

  // Retrieve rooms from Supabase
  Future<List<FacilityRoomModel>>
  getRemoteRooms() async {
    final data = await _getRemote(
      'facility_rooms',
    );
    return data
        .map(FacilityRoomModel.fromJson)
        .toList();
  }

  // Save rooms into SQLite
  Future<void> saveLocalRooms(
      List<FacilityRoomModel> rooms,
      ) async {
    await _saveLocal(
      'facility_rooms',
      rooms.map((item) => item.toMap()).toList(),
    );
  }

  // Add room
  Future<void> addRoom(
      String locationId,
      String name,
      String code,
      ) async {
    _validateRequired([locationId, name, code]);
    await _saveUniqueFacility(
      table: 'facility_rooms',
      name: name,
      code: code,
      locationId: locationId,
      duplicateMessage: duplicateFacilityAreaMessage,
      save: () => _insertRemote('facility_rooms', {
        'location_id': locationId,
        'name': name.trim(),
        'code': code.trim(),
        'is_active': true,
      }),
    );
  }

  // Update room
  Future<void> updateRoom(
      String id,
      String locationId,
      String name,
      String code, {
        bool? isActive,
      }
      ) async {
    _validateRequired([locationId, name, code]);
    await _saveUniqueFacility(
      table: 'facility_rooms',
      name: name,
      code: code,
      locationId: locationId,
      excludingId: id,
      duplicateMessage: duplicateFacilityAreaMessage,
      save: () => _updateRemote('facility_rooms', id, {
        'location_id': locationId,
        'name': name.trim(),
        if (isActive != null) 'is_active': isActive,
        'code': code.trim(),
      }),
    );
  }

  // Deactivate or reactivate room
  Future<void> updateRoomStatus(
      String id,
      bool isActive,
      ) async {
    await _updateRemote(
      'facility_rooms',
      id,
      {
        'is_active': isActive,
      },
    );
  }


  // ========================================
  // FACILITY CATEGORY MANAGEMENT
  // ========================================
  // Retrieve categories from SQLite
  Future<List<FacilityCategoryModel>>
  getLocalCategories() async {
    final data = await local.read(
      'facility_categories',
      orderBy: 'name ASC',
    );
    return data
        .map(FacilityCategoryModel.fromJson)
        .toList();
  }

  // Retrieve categories from Supabase
  Future<List<FacilityCategoryModel>>
  getRemoteCategories() async {
    final data = await _getRemote(
      'facility_categories',
    );
    return data
        .map(FacilityCategoryModel.fromJson)
        .toList();
  }

  // Save categories into SQLite
  Future<void> saveLocalCategories(
      List<FacilityCategoryModel> categories,
      ) async {
    await _saveLocal(
      'facility_categories',
      categories.map((item) => item.toMap()).toList(),
    );
  }

  // Add category
  Future<void> addCategory(
      String name,
      String? description,
      ) async {
    _validateRequired([name]);
    await _saveUniqueFacility(
      table: 'facility_categories',
      name: name,
      duplicateMessage: duplicateFacilityCategoryMessage,
      save: () => _insertRemote('facility_categories', {
        'name': name.trim(),
        'description': _optionalText(description),
        'is_active': true,
      }),
    );
  }

  // Update category
  Future<void> updateCategory(
      String id,
      String name,
      String? description, {
        bool? isActive,
      }
      ) async {
    _validateRequired([name]);
    await _saveUniqueFacility(
      table: 'facility_categories',
      name: name,
      excludingId: id,
      duplicateMessage: duplicateFacilityCategoryMessage,
      save: () => _updateRemote('facility_categories', id, {
        'name': name.trim(),
        if (isActive != null) 'is_active': isActive,
        'description': _optionalText(description),
      }),
    );
  }

  // Deactivate or reactivate category
  Future<void> updateCategoryStatus(
      String id,
      bool isActive,
      ) async {
    await _updateRemote(
      'facility_categories',
      id,
      {
        'is_active': isActive,
      },
    );
  }
  // ROOM-CATEGORY ASSIGNMENTS
  Future<List<FacilityRoomCategoryModel>> getLocalRoomCategories() async {
    final data = await local.read('facility_room_categories',
        orderBy: 'room_id, category_id');
    return data.map(FacilityRoomCategoryModel.fromJson).toList();
  }

  Future<List<FacilityRoomCategoryModel>> getRemoteRoomCategories() async {
    final data = await _getRemote('facility_room_categories');
    return data.map(FacilityRoomCategoryModel.fromJson).toList();
  }

  // Replace all four related caches in one local transaction.
  Future<void> saveFacilityCache(
      List<FacilityLocationModel> locations,
      List<FacilityRoomModel> rooms,
      List<FacilityCategoryModel> categories,
      List<FacilityRoomCategoryModel> assignments,
      ) async {
    _checkUser();
    final db = await local.database;
    final tables = <String, List<Map<String, dynamic>>>{
      'facility_locations': locations.map((x) => x.toMap()).toList(),
      'facility_rooms': rooms.map((x) => x.toMap()).toList(),
      'facility_categories': categories.map((x) => x.toMap()).toList(),
      'facility_room_categories': assignments.map((x) => x.toMap()).toList(),
    };
    await db.transaction((txn) async {
      for (final entry in tables.entries) {
        await txn.delete(entry.key, where: 'owner_id = ?',
            whereArgs: [local.ownerId]);
        for (final row in entry.value) {
          await txn.insert(entry.key, {...row, 'owner_id': local.ownerId});
        }
      }

      // Keep already-saved report names consistent with this facility refresh.
      // Use IDs, not the old name, and never change the report itself.
      final directoryKeys = {
        'facility_locations': 'report_locations',
        'facility_rooms': 'report_rooms',
        'facility_categories': 'report_categories',
      };
      final namesByTable = {
        for (final table in directoryKeys.keys)
          table: {
            for (final row in tables[table]!)
              row['id']: row['name'],
          },
      };

      // Update the admin report directories, preserving cached entries that
      // were not returned by this facility query.
      for (final entry in directoryKeys.entries) {
        final rows = await txn.query(
          'local_cache',
          where: 'owner_id = ? AND cache_key = ?',
          whereArgs: [local.ownerId, entry.value],
        );
        if (rows.isEmpty) continue;
        try {
          final cached = jsonDecode(rows.first['json_value'] as String);
          if (cached is! List) continue;
          final directory = <Object?, Map<String, dynamic>>{
            for (final row in cached.whereType<Map>())
              row['id']: Map<String, dynamic>.from(row),
            for (final row in tables[entry.key]!)
              row['id']: row,
          };
          await txn.update(
            'local_cache',
            {'json_value': jsonEncode(directory.values.toList()),
              'updated_at': DateTime.now().millisecondsSinceEpoch},
            where: 'owner_id = ? AND cache_key = ?',
            whereArgs: [local.ownerId, entry.value],
          );
        } on FormatException {
          // A corrupt old report cache must not block facility caching.
        }
      }

      // User report snapshots also contain names for offline display.
      final reportRows = await txn.query(
        'local_cache',
        where: 'owner_id = ? AND cache_key = ?',
        whereArgs: [local.ownerId, 'submitted_reports'],
      );
      if (reportRows.isNotEmpty) {
        try {
          final cached = jsonDecode(reportRows.first['json_value'] as String);
          if (cached is List) {
            final idByTable = {
              'facility_locations': 'location_id',
              'facility_rooms': 'room_id',
              'facility_categories': 'category_id',
            };
            bool changed = false;
            for (final report in cached.whereType<Map>()) {
              for (final entry in idByTable.entries) {
                final name = namesByTable[entry.key]![report[entry.value]];
                final relation = report[entry.key];
                if (name is String &&
                    (relation is! Map || relation['name'] != name)) {
                  report[entry.key] = {'name': name};
                  changed = true;
                }
              }
            }
            if (changed) {
              await txn.update(
                'local_cache',
                {'json_value': jsonEncode(cached),
                  'updated_at': DateTime.now().millisecondsSinceEpoch},
                where: 'owner_id = ? AND cache_key = ?',
                whereArgs: [local.ownerId, 'submitted_reports'],
              );
            }
          }
        } on FormatException {
          // The next successful report refresh will rebuild the cache.
        }
      }
    });
  }

  Future<void> saveRoomCategories(String roomId, List<String> categoryIds) async {
    await AccountService(supabase).requireOnlineAdmin(ownerId: local.ownerId);
    _validateRequired([roomId, ...categoryIds]);
    final existing = (await getRemoteRoomCategories())
        .where((x) => x.roomId == roomId)
        .map((x) => x.categoryId).toSet();
    final selected = categoryIds.toSet();
    final added = selected.difference(existing);
    final removed = existing.difference(selected);
    if (added.isNotEmpty) {
      _checkUser();
      await supabase.from('facility_room_categories').upsert(
        added.map((id) => {'room_id': roomId, 'category_id': id}).toList(),
        onConflict: 'room_id,category_id', ignoreDuplicates: true,
      ).timeout(const Duration(seconds: 10));
    }
    if (removed.isNotEmpty) {
      await AccountService(supabase).requireOnlineAdmin(ownerId: local.ownerId);
      await supabase.from('facility_room_categories').delete()
          .eq('room_id', roomId).inFilter('category_id', removed.toList())
          .timeout(const Duration(seconds: 10));
    }
    _checkUser();
    final actual = (await getRemoteRoomCategories())
        .where((x) => x.roomId == roomId).map((x) => x.categoryId).toSet();
    if (actual.length != selected.length || !actual.containsAll(selected)) {
      throw StateError('Assignment changes could not be confirmed.');
    }
  }

  // ==========================================
  // ANNOUNCEMENT LOCAL DATA
  // ==========================================

  // Retrieve announcements from SQLite
  Future<List<AnnouncementModel>> getLocalAnnouncements() async {
    _checkUser();
    final data = await local.read(
      'announcements',
      orderBy: 'created_at DESC',
    );
    return data.map(AnnouncementModel.fromJson).toList();
  }

  // Save latest announcements into SQLite
  Future<void> saveAnnouncementCache(
      List<AnnouncementModel> announcements,
      ) async {
    await _saveLocal(
      'announcements',
      announcements.map((item) => item.toMap()).toList(),
    );
  }

  // ==========================================
  // ANNOUNCEMENT REMOTE DATA
  // ==========================================
  // Retrieve announcements from Supabase
  Future<List<AnnouncementModel>> getRemoteAnnouncements() async {
    _checkUser();

    final records = <Map<String, dynamic>>[];
    const pageSize = 500;
    int start = 0;

    while (true) {
      final data = await supabase
          .from('announcements')
          .select()
          .order('created_at', ascending: false)
          .order('id')
          .range(start, start + pageSize - 1)
          .timeout(const Duration(seconds: 10));
      records.addAll(data);
      if (data.length < pageSize) {
        break;
      }
      start += pageSize;
    }
    _checkUser();
    return records.map(AnnouncementModel.fromJson).toList();
  }

  // ==========================================
  // ANNOUNCEMENT CRUD
  // ==========================================
  // Validate announcement information
  void _validateAnnouncement(
      String title,
      String content,
      String status,
      ) {
    _validateRequired([title, content]);
    if (title.trim().length > 100) {
      throw ArgumentError(
        'Title cannot exceed 100 characters.',
      );
    }
    if (content.trim().length > 500) {
      throw ArgumentError(
        'Content cannot exceed 500 characters.',
      );
    }
    if (status != 'draft' && status != 'published') {
      throw ArgumentError('Invalid announcement status.');
    }
  }

  // Create announcement or save as draft
  Future<void> addAnnouncement(
      String title,
      String content,
      String status,
      ) async {
    _validateAnnouncement(title, content, status);
    await _insertRemote(
      'announcements',
      {
        'title': title.trim(),
        'content': content.trim(),
        'status': status,
      },
    );
  }

  // Update existing announcement
  Future<void> updateAnnouncement(
      String id,
      String title,
      String content,
      String status,
      ) async {
    _validateRequired([id]);
    _validateAnnouncement(title, content, status);
    await _updateRemote(
      'announcements',
      id,
      {
        'title': title.trim(),
        'content': content.trim(),
        'status': status,
      },
    );
  }

  // Publish an existing draft
  Future<void> publishAnnouncement(String id) async {
    _validateRequired([id]);
    await _updateRemote(
      'announcements',
      id,
      {
        'status': 'published',
      },
    );
  }

  // Delete announcement
  Future<void> deleteAnnouncement(String id) async {
    await AccountService(supabase).requireOnlineAdmin(ownerId: local.ownerId);
    _validateRequired([id]);
    await supabase
        .from('announcements')
        .delete()
        .eq('id', id)
        .select('id')
        .single()
        .timeout(const Duration(seconds: 10));
  }

  // ==========================================
  // NOTIFICATION LOCAL DATA
  // ==========================================
  // Retrieve notifications from SQLite
  Future<List<NotificationModel>> getLocalNotifications() async {
    _checkUser();
    final data = await local.read(
      'notifications',
      where: 'user_id = ?',
      whereArgs: [local.ownerId],
      orderBy: 'created_at DESC',
    );
    return data.map(NotificationModel.fromJson).toList();
  }

  // Save latest notifications into SQLite
  Future<void> saveNotificationCache(
      List<NotificationModel> notifications,
      ) async {
    await _saveLocal(
      'notifications',
      notifications.map((item) => item.toMap()).toList(),
    );
  }

  // ==========================================
  // NOTIFICATION REMOTE DATA
  // ==========================================
  // Retrieve current user's notifications
  Future<List<NotificationModel>> getRemoteNotifications() async {
    _checkUser();
    final records = <Map<String, dynamic>>[];
    const pageSize = 500;
    int start = 0;

    while (true) {
      final data = await supabase
          .from('notifications')
          .select()
          .eq('user_id', local.ownerId)
          .order('created_at', ascending: false)
          .order('id')
          .range(start, start + pageSize - 1)
          .timeout(const Duration(seconds: 10));
      records.addAll(data);
      if (data.length < pageSize) {
        break;
      }
      start += pageSize;
    }
    _checkUser();
    return records.map(NotificationModel.fromJson).toList();
  }

  // ==========================================
  // NOTIFICATION UPDATE
  // ==========================================
  // Mark one notification as read
  Future<void> markNotificationAsRead(String id) async {
    _checkUser();
    final readAt = DateTime.now().toUtc().toIso8601String();
    await supabase
        .from('notifications')
        .update({
      'read_at': readAt,
    })
        .eq('id', id)
        .eq('user_id', local.ownerId)
        .isFilter('read_at', null)
        .timeout(const Duration(seconds: 10));
    _checkUser();
  }

  // Mark all notifications as read
  Future<void> markAllNotificationsAsRead() async {
    _checkUser();
    final readAt = DateTime.now().toUtc().toIso8601String();
    await supabase
        .from('notifications')
        .update({
      'read_at': readAt,
    })
        .eq('user_id', local.ownerId)
        .isFilter('read_at', null)
        .timeout(const Duration(seconds: 10));
    _checkUser();
  }
}


// ==========================================
// MAINTENANCE PROVIDER
// ==========================================
class MaintenanceProvider extends ChangeNotifier {
  final MaintenanceRepository repository;

  final bool readOnly;
  final OfflineStatus? offlineStatus;

  MaintenanceProvider(
      this.repository, {
        this.readOnly = false,
        this.offlineStatus,
      }) {
    _facilityOffline = readOnly || (offlineStatus?.isOffline ?? false);
    isAnnouncementCache = readOnly;
    offlineStatus?.addListener(_onConnectionChanged);
  }

  // Use the live connection status as well as the facility cache status.
  // After reconnecting, keep facilities read-only until a successful refresh.
  void _onConnectionChanged() {
    if (_disposed) return;
    if (offlineStatus?.isOffline == true) {
      _facilityOffline = true;
      errorMessage = 'Offline: showing saved facilities.';
    }
    notifyListeners();
  }

  List<FacilityLocationModel> locations = [];
  List<FacilityRoomModel> rooms = [];
  List<FacilityCategoryModel> categories = [];
  List<FacilityRoomCategoryModel> roomCategories = [];
  List<AnnouncementModel> announcements = [];
  List<NotificationModel> notifications = [];

  bool isLoading = false;
  bool isSaving = false;
  bool _facilityOffline = false;
  bool get isOffline =>
      readOnly || _facilityOffline || (offlineStatus?.isOffline ?? false);
  String? errorMessage;

  // Duplicate validation is handled by the popup, not the Retry banner.
  String? get facilityBannerMessage {
    const duplicateMessages = {
      duplicateFacilityLocationMessage,
      duplicateFacilityAreaMessage,
      duplicateFacilityCategoryMessage,
      'This name or code already exists.',
    };
    return duplicateMessages.contains(errorMessage) ? null : errorMessage;
  }

  bool _disposed = false;

  // Announcement states
  bool isLoadingAnnouncements = false;
  bool isSavingAnnouncement = false;
  bool isAnnouncementCache = false;
  String? announcementError;

  // Notification states
  bool isLoadingNotifications = false;
  bool isUpdatingNotification = false;
  bool isNotificationCache = false;
  String? notificationError;

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    offlineStatus?.removeListener(_onConnectionChanged);
    super.dispose();
  }

  // ========================================
  // FACILITY STATISTICS
  // ========================================
  int get totalLocations => locations.length;
  int get totalRooms => rooms.length;
  int get totalCategories => categories.length;

  List<FacilityLocationModel> get activeLocations =>
      locations
          .where((item) => item.isActive)
          .toList();

  List<FacilityRoomModel> get activeRooms =>
      rooms
          .where((room) =>
      room.isActive &&
          locations.any((location) =>
          location.id == room.locationId &&
              location.isActive))
          .toList();

  List<FacilityCategoryModel> get activeCategories =>
      categories
          .where((item) => item.isActive)
          .toList();

  // ========================================
  // FILTER FACILITY DATA
  // ========================================
  // Retrieve rooms belonging to a block
  List<FacilityRoomModel> getRoomsByLocation(
      String locationId,
      ) {
    return rooms
        .where((room) => room.locationId == locationId)
        .toList();
  }

  // Retrieve block name using location ID
  String getLocationName(String locationId) {
    for (final location in locations) {
      if (location.id == locationId) {
        return location.name;
      }
    }
    return 'Unknown Location';
  }


  // ========================================
  // OFFLINE-FIRST DATA LOADING
  // ========================================
  Future<void> loadFacilities() async {
    if (isLoading || isSaving || _disposed) {
      return;
    }
    await _refreshFacilities();
  }

  Future<void> _refreshFacilities() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      // Read local SQLite data
      try {
        final localLocations = await repository.getLocalLocations();
        final localRooms = await repository.getLocalRooms();
        final localCategories = await repository.getLocalCategories();

        final localAssignments = await repository.getLocalRoomCategories();
        if (_disposed) return;

        roomCategories = localAssignments;
        locations = localLocations;
        rooms = localRooms;
        categories = localCategories;
        notifyListeners();
      } catch (e) {
        debugPrint('Local database error: $e');
      }

      // Check the connection before refreshing remote data, including on Retry.
      if (offlineStatus != null) await offlineStatus!.refresh();
      if (_disposed) return;
      // Do not attempt to fetch remote data while the device is offline.
      if (readOnly || offlineStatus?.isOffline == true) {
        _facilityOffline = true;
        errorMessage = 'Offline: showing saved facilities.';
        return;
      }

      // Retrieve latest Supabase data
      try {
        final remoteLocations = await repository.getRemoteLocations();
        final remoteRooms = await repository.getRemoteRooms();
        final remoteCategories = await repository.getRemoteCategories();

        final remoteAssignments = await repository.getRemoteRoomCategories();
        if (_disposed) return;

        roomCategories = remoteAssignments;
        locations = remoteLocations;
        rooms = remoteRooms;
        categories = remoteCategories;
        _facilityOffline = offlineStatus?.isOffline ?? false;
        errorMessage = _facilityOffline ? 'Offline: showing saved facilities.' : null;
        notifyListeners();

        // Update SQLite cache
        try {
          await repository.saveFacilityCache(remoteLocations, remoteRooms,
              remoteCategories, remoteAssignments);
        } catch (e) {
          errorMessage =
          'Latest data loaded, but local cache update failed.';
          debugPrint('Cache error: $e');
        }
      } catch (e) {
        _facilityOffline = true;
        errorMessage =
        'Unable to refresh. Showing available saved data.';
        debugPrint('Remote database error: $e');
      }
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }


  // ========================================
  // COMMON SAVE FUNCTION
  // ========================================
  Future<bool> _save(
      Future<void> Function() action,
      ) async {
    if (isSaving || isLoading || _disposed) {
      return false;
    }

    if (isOffline || readOnly) {
      errorMessage = 'Connect to the Internet and refresh before saving.';
      notifyListeners();
      return false;
    }

    isSaving = true;
    errorMessage = null;
    notifyListeners();

    try {
      // Check again at submission time, even if the page was opened online.
      if (offlineStatus != null) await offlineStatus!.refresh();
      if (_disposed) return false;
      if (isOffline) {
        errorMessage = 'Connect to the Internet and refresh before saving.';
        return false;
      }

      // Save changes to Supabase. Repository writes also verify online admin access.
      await action();
      // Refresh local and remote data
      if (!_disposed) {
        await _refreshFacilities();
      }
      return true;
    } on AdminAccessException catch (e) {
      if (e.offline) _facilityOffline = true;
      errorMessage = e.message;
      return false;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        errorMessage = 'This name or code already exists.';
      } else if (e.code == '23503') {
        errorMessage = 'This facility is linked to existing records.';
      } else if (e.code == '42501') {
        errorMessage = 'You do not have permission to perform this action.';
      } else {
        errorMessage = 'Unable to save facility information.';
      }
      debugPrint('Supabase error: ${e.message}');
      return false;
    } on ArgumentError catch (e) {
      errorMessage = e.message.toString();
      return false;
    } catch (e) {
      if (e is TimeoutException ||
          e is ClientException ||
          e is AuthRetryableFetchException) {
        _facilityOffline = true;
        errorMessage =
        'Connection unavailable. Refresh before retrying this change.';
      } else {
        errorMessage = 'Unable to confirm the change. Refresh before retrying.';
      }
      debugPrint('Save error: $e');
      return false;
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }


  // ========================================
  // LOCATION PROVIDER FUNCTIONS
  // ========================================
  Future<bool> addLocation(
      String name,
      String code,
      String? description,
      ) async {
    return _save(
          () => repository.addLocation(
        name,
        code,
        description,
      ),
    );
  }

  Future<bool> updateLocation(
      String id,
      String name,
      String code,
      String? description, {
        bool? isActive,
      }
      ) async {
    return _save(
          () => repository.updateLocation(
        id,
        name,
        code,
        description,
        isActive: isActive,
      ),
    );
  }

  Future<bool> updateLocationStatus(
      String id,
      bool isActive,
      ) async {
    return _save(
          () => repository.updateLocationStatus(
        id,
        isActive,
      ),
    );
  }


  // ========================================
  // ROOM PROVIDER FUNCTIONS
  // ========================================
  Future<bool> addRoom(
      String locationId,
      String name,
      String code,
      ) async {
    return _save(
          () => repository.addRoom(
        locationId,
        name,
        code,
      ),
    );
  }

  Future<bool> updateRoom(
      String id,
      String locationId,
      String name,
      String code, {
        bool? isActive,
      }
      ) async {
    return _save(
          () => repository.updateRoom(
        id,
        locationId,
        name,
        code,
        isActive: isActive,
      ),
    );
  }

  Future<bool> updateRoomStatus(
      String id,
      bool isActive,
      ) async {
    return _save(
          () => repository.updateRoomStatus(
        id,
        isActive,
      ),
    );
  }


  // ========================================
  // CATEGORY PROVIDER FUNCTIONS
  // ========================================
  Future<bool> addCategory(
      String name,
      String? description,
      ) async {
    return _save(
          () => repository.addCategory(
        name,
        description,
      ),
    );
  }

  Future<bool> updateCategory(
      String id,
      String name,
      String? description, {
        bool? isActive,
      }
      ) async {
    return _save(
          () => repository.updateCategory(
        id,
        name,
        description,
        isActive: isActive,
      ),
    );
  }

  Future<bool> updateCategoryStatus(
      String id,
      bool isActive,
      ) async {
    return _save(
          () => repository.updateCategoryStatus(
        id,
        isActive,
      ),
    );
  }

  List<FacilityCategoryModel> getCategoriesByRoom(String roomId) {
    final ids = roomCategories.where((x) => x.roomId == roomId).map((x) => x.categoryId).toSet();
    return categories.where((x) => ids.contains(x.id)).toList();
  }

  List<FacilityCategoryModel> getActiveCategoriesByRoom(String roomId) {
    if (!activeRooms.any((room) => room.id == roomId)) return [];
    return getCategoriesByRoom(roomId).where((x) => x.isActive).toList();
  }

  List<FacilityRoomModel> getActiveRoomsByLocation(String locationId) => activeRooms.where((room) => room.locationId == locationId).toList();
  int getAssignedCategoryCount(String roomId) => getCategoriesByRoom(roomId).length;

  Future<bool> saveRoomCategories(String roomId, List<String> categoryIds) async {
    if (isSaving || isLoading || _disposed) return false;
    return _save(() async {
      try {
        await repository.saveRoomCategories(roomId, categoryIds);
      } catch (e) {
        // A remote request may have partially succeeded. Reload actual data.
        if (!_disposed) await _refreshFacilities();
        rethrow;
      }
    });
  }

  // ==========================================
  // ANNOUNCEMENT STATISTICS
  // ==========================================
  int get totalAnnouncements => announcements.length;
  int get publishedCount => announcements
      .where((item) => item.isPublished)
      .length;
  int get draftCount => announcements
      .where((item) => item.isDraft)
      .length;

  // Retrieve published announcements
  List<AnnouncementModel> get publishedAnnouncements =>
      announcements
          .where((item) => item.isPublished)
          .toList();
  // Retrieve draft announcements
  List<AnnouncementModel> get draftAnnouncements =>
      announcements
          .where((item) => item.isDraft)
          .toList();
  // Filter announcement list
  List<AnnouncementModel> filterAnnouncements(String filter) {
    if (filter == 'Published') {
      return publishedAnnouncements;
    }
    if (filter == 'Draft') {
      return draftAnnouncements;
    }
    return announcements;
  }

  // ==========================================
  // NOTIFICATION STATISTICS
  // ==========================================
  int get unreadCount => notifications
      .where((item) => !item.isRead)
      .length;
  List<NotificationModel> get unreadNotifications =>
      notifications
          .where((item) => !item.isRead)
          .toList();
  List<NotificationModel> filterNotifications(String filter) {
    if (filter == 'Unread') {
      return unreadNotifications;
    }
    if (filter == 'Announcements') {
      return notifications
          .where((item) => item.isAnnouncement)
          .toList();
    }
    if (filter == 'Report Updates') {
      return notifications
          .where((item) => item.isReportUpdate)
          .toList();
    }
    return notifications;
  }

  // ==========================================
  // LOAD ANNOUNCEMENTS - OFFLINE FIRST
  // ==========================================
  Future<void> loadAnnouncements() async {
    if (isLoadingAnnouncements || isSavingAnnouncement) {
      return;
    }
    isLoadingAnnouncements = true;
    announcementError = null;
    notifyListeners();
    try {
      // Retrieve local data first
      try {
        announcements = await repository.getLocalAnnouncements();
        isAnnouncementCache = true;
        notifyListeners();
      } catch (error) {
        debugPrint('Local announcement error: $error');
      }
      if (readOnly) {
        isAnnouncementCache = true;
        announcementError = 'Offline: showing saved announcements.';
        return;
      }
      // Retrieve latest remote data
      await _refreshAnnouncements();
    } catch (error) {
      isAnnouncementCache = true;
      announcementError = 'Could not refresh announcements. Showing available cached data.';
      debugPrint('Announcement load error: $error');
    } finally {
      isLoadingAnnouncements = false;
      notifyListeners();
    }
  }

  // Refresh remote data and local cache
  Future<void> _refreshAnnouncements() async {
    final data = await repository.getRemoteAnnouncements();
    announcements = data;
    isAnnouncementCache = false;
    try {
      await repository.saveAnnouncementCache(data);
    } catch (error) {
      announcementError = 'Announcements loaded, but local cache could not be updated.';
      debugPrint('Announcement cache error: $error');
    }
    notifyListeners();
  }

  // ==========================================
  // ANNOUNCEMENT SAVE OPERATION
  // ==========================================
  Future<bool> _saveAnnouncement(
      Future<void> Function() action,
      ) async {
    if (isSavingAnnouncement || isLoadingAnnouncements) {
      return false;
    }
    if (readOnly || isAnnouncementCache) {
      announcementError = 'Connect to the Internet and refresh before saving.';
      notifyListeners();
      return false;
    }
    isSavingAnnouncement = true;
    announcementError = null;
    notifyListeners();
    try {
      // Perform Supabase CRUD
      await action();
      // Refresh records after successful operation
      try {
        await _refreshAnnouncements();
      } catch (error) {
        isAnnouncementCache = true;
        announcementError = 'Changes saved, but the list could not be refreshed.';
        debugPrint('Announcement refresh error: $error');
      }
      return true;
    } on AdminAccessException catch (error) {
      if (error.offline) isAnnouncementCache = true;
      announcementError = error.message;
      return false;
    } catch (error) {
      announcementError = 'Could not save announcement. Please refresh and try again.';
      debugPrint('Announcement save error: $error');
      return false;
    } finally {
      isSavingAnnouncement = false;
      notifyListeners();
    }
  }

  // Create announcement or draft
  Future<bool> addAnnouncement(
      String title,
      String content,
      String status,
      ) async {
    return _saveAnnouncement(
          () => repository.addAnnouncement(
        title,
        content,
        status,
      ),
    );
  }

  // Edit announcement
  Future<bool> updateAnnouncement(
      String id,
      String title,
      String content,
      String status,
      ) async {
    return _saveAnnouncement(
          () => repository.updateAnnouncement(
        id,
        title,
        content,
        status,
      ),
    );
  }

  // Publish draft
  Future<bool> publishAnnouncement(String id) async {
    return _saveAnnouncement(
          () => repository.publishAnnouncement(id),
    );
  }

  // Delete announcement
  Future<bool> deleteAnnouncement(String id) async {
    return _saveAnnouncement(
          () => repository.deleteAnnouncement(id),
    );
  }

  // ==========================================
  // LOAD NOTIFICATIONS - OFFLINE FIRST
  // ==========================================
  Future<void> loadNotifications() async {
    if (isLoadingNotifications || isUpdatingNotification) {
      return;
    }
    isLoadingNotifications = true;
    notificationError = null;
    notifyListeners();
    try {
      // Retrieve local notifications
      try {
        notifications = await repository.getLocalNotifications();
        isNotificationCache = true;
        notifyListeners();
      } catch (error) {
        debugPrint('Local notification error: $error');
      }
      // Retrieve latest Supabase notifications
      await _refreshNotifications();
    } catch (error) {
      isNotificationCache = true;
      notificationError = 'Could not refresh notifications. Showing available cached data.';
      debugPrint('Notification load error: $error');
    } finally {
      isLoadingNotifications = false;
      notifyListeners();
    }
  }

  // Refresh notifications and update SQLite
  Future<void> _refreshNotifications() async {
    final data = await repository.getRemoteNotifications();
    notifications = data;
    isNotificationCache = false;
    try {
      await repository.saveNotificationCache(data);
    } catch (error) {
      notificationError = 'Notifications loaded, but local cache could not be updated.';
      debugPrint('Notification cache error: $error');
    }
    notifyListeners();
  }

  // ==========================================
  // NOTIFICATION READ STATUS
  // ==========================================
  Future<bool> _updateNotification(
      Future<void> Function() action,
      ) async {
    if (isUpdatingNotification || isLoadingNotifications) {
      return false;
    }
    isUpdatingNotification = true;
    notificationError = null;
    notifyListeners();
    try {
      // Update remote notification
      await action();
      // Retrieve latest notification status
      try {
        await _refreshNotifications();
      } catch (error) {
        isNotificationCache = true;
        notificationError = 'Read status updated, but refresh failed.';
        debugPrint('Notification refresh error: $error');
      }
      return true;
    } catch (error) {
      notificationError = 'Could not update notification. Please check your connection.';
      debugPrint('Notification update error: $error');
      return false;
    } finally {
      isUpdatingNotification = false;
      notifyListeners();
    }
  }

  // Mark one notification as read
  Future<bool> markNotificationAsRead(String id) async {
    return _updateNotification(
          () => repository.markNotificationAsRead(id),
    );
  }

  // Mark all notifications as read
  Future<bool> markAllNotificationsAsRead() async {
    return _updateNotification(
          () => repository.markAllNotificationsAsRead(),
    );
  }

}

