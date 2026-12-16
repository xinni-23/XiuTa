import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mad_assignment_xiuta/database_service.dart';
import 'package:mad_assignment_xiuta/draft_model.dart';

class AccountProfile {
  const AccountProfile(this.values, {this.isCached = false});

  final bool isCached;

  final Map<String, dynamic> values;
  String get id => values['id'] as String;
  String get role => values['role'] as String;
  bool get active => values['is_active'] == true;
  bool get isAdmin => role == 'admin';
  String get name => field('full_name');
  String get email => field('email');
  String get institutionId => field('institutional_id');
  String get avatarPath => field('avatar_path');
  String field(String key) => values[key] as String? ?? '';
}

// Administrative changes must be confirmed by the server, not queued locally.
class AdminAccessException implements Exception {
  const AdminAccessException(this.message, {this.offline = false});
  final String message;
  final bool offline;

  @override
  String toString() => message;
}

// An unresolved report already exists for this facility selection.
class DuplicateReportException implements Exception {
  const DuplicateReportException([
    this.message = 'A report for this venue, class and category is already '
        'pending or in progress. Please wait until it is resolved.',
  ]);

  final String message;

  @override
  String toString() => message;
}

class AccountService {
  const AccountService([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get supabase => _client ?? Supabase.instance.client;
  GoTrueClient get auth => supabase.auth;

  // Report names come from the current facility records, not a fixed snapshot.
  static const reportFacilityColumns =
      'location_id, room_id, category_id, '
      'facility_locations(name), facility_rooms(name), facility_categories(name)';

  // Skip the remote request when the device has no network interface.
  // A connected Wi-Fi network may still have no Internet, so requests also
  // have a timeout and handle transport errors.
  Future<void> _checkConnection() async {
    List<ConnectivityResult>? results;
    try {
      results = await Connectivity().checkConnectivity()
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // If connectivity cannot be checked, try the actual server request.
    }
    if (results != null && results.every((r) => r == ConnectivityResult.none)) {
      throw ClientException('No network connection.');
    }
  }

  bool _isNetworkError(Object error) =>
      error is ClientException ||
          error is TimeoutException ||
          error is AuthRetryableFetchException;

  // Store the user directory separately for each authenticated administrator.
  static const _accountsCacheKey = 'admin_user_accounts';

  Future<void> _clearCachedAccounts(String id) async {
    try {
      await DatabaseService(ownerId: id).delete(
        'local_cache', 'cache_key = ?', [_accountsCacheKey],
      );
    } catch (_) {
      // Local storage might be unavailable.
    }
  }

  Future<void> _clearCachedProfile(String id) async {
    await _clearCachedAccounts(id);
    try {
      await DatabaseService(ownerId: id).delete(
        'local_cache', 'cache_key = ?', ['account_profile'],
      );
    } catch (_) {
      // Local storage might be unavailable.
    }
  }

  Future<AccountProfile?> currentProfile() async {
    final id = auth.currentUser?.id;
    if (id == null || auth.currentSession == null) return null;
    final local = DatabaseService(ownerId: id);
    try {
      await _checkConnection();
      final row = await supabase
          .from('profiles')
          .select()
          .eq('id', id)
          .maybeSingle()
          .timeout(const Duration(seconds: 10));
      if (auth.currentUser?.id != id || auth.currentSession == null) return null;
      if (row == null) {
        await _clearCachedProfile(id);
        return null;
      }
      if (row['role'] == 'admin' && row['is_active'] == true) {
        final verified = await auth.getUser()
            .timeout(const Duration(seconds: 10));
        if (verified.user?.id != id || auth.currentUser?.id != id ||
            auth.currentSession == null) {
          await _clearCachedProfile(id);
          return null;
        }
      }
      if (row['role'] != 'admin' || row['is_active'] != true) {
        await _clearCachedAccounts(id);
      }
      try {
        await local.cacheJson('account_profile', row);
      } catch (_) {
        // The account still works online if local storage is unavailable.
      }
      return AccountProfile(row);
    } catch (error) {
      if (!_isNetworkError(error) &&
          (error is AuthException ||
              (error is PostgrestException &&
                  {'42501', 'PGRST301', 'PGRST302', 'PGRST303'}.contains(error.code)))) {
        await _clearCachedProfile(id);
        rethrow;
      }
      try {
        final cached = await local.readCachedJson('account_profile');
        if (cached is Map &&
            cached['id'] == id &&
            auth.currentUser?.id == id &&
            auth.currentSession != null) {
          final profile = AccountProfile(
            Map<String, dynamic>.from(cached), isCached: true,
          );
          // Admins may view cached data only after an actual network failure.
          // Never fall back to admin access when Supabase denies the request.
          if (!profile.isAdmin || _isNetworkError(error)) return profile;
        }
      } catch (_) {
        // Report the original profile-load error below.
      }
      rethrow;
    }
  }

  // Check the CURRENT user and their live role before every admin write.
  // This deliberately does not call currentProfile(), which can use SQLite.
  Future<void> requireOnlineAdmin({String? ownerId}) async {
    final id = auth.currentUser?.id;
    if (id == null || auth.currentSession == null ||
        (ownerId != null && ownerId != id)) {
      throw const AdminAccessException('Please sign in again.');
    }
    try {
      await _checkConnection();
      final verified = await auth.getUser()
          .timeout(const Duration(seconds: 10));
      if (verified.user?.id != id) {
        await _clearCachedProfile(id);
        throw const AdminAccessException('Please sign in again.');
      }
      final profile = await supabase.from('profiles')
          .select('role,is_active').eq('id', id).maybeSingle()
          .timeout(const Duration(seconds: 10));
      if (auth.currentUser?.id != id || auth.currentSession == null) {
        throw const AdminAccessException('Your account has changed. Sign in again.');
      }
      if (profile == null || profile['role'] != 'admin' ||
          profile['is_active'] != true) {
        await _clearCachedProfile(id);
        throw const AdminAccessException('Your administrator access is no longer active.');
      }
    } catch (error) {
      if (error is AdminAccessException) rethrow;
      if (_isNetworkError(error)) {
        throw const AdminAccessException(
          'Connect to the Internet to make administrative changes.',
          offline: true,
        );
      }
      if (error is AuthException ||
          (error is PostgrestException &&
              {'42501', 'PGRST301', 'PGRST302', 'PGRST303'}.contains(error.code))) {
        await _clearCachedProfile(id);
      }
      throw const AdminAccessException(
        'Could not verify administrator access. Please sign in again or retry online.',
      );
    }
  }

  Future<void> signIn(String identifier, String password) async {
    await _checkConnection();
    final value = identifier.trim();
    if (value.contains('@')) {
      await auth.signInWithPassword(email: value, password: password);
      return;
    }

    final response = await supabase.functions.invoke(
      'sign-in-with-id',
      body: {'student_id': value.toUpperCase(), 'password': password},
    );
    final session = response.data;
    if (session is! Map ||
        session['access_token'] is! String ||
        session['refresh_token'] is! String) {
      throw StateError('Invalid sign-in response.');
    }
    await auth.setSession(
      session['refresh_token'] as String,
      accessToken: session['access_token'] as String,
    );
  }

  Future<void> requestRecovery(String email) async {
    await auth.resetPasswordForEmail(
      email,
      redirectTo: 'xiuta://auth-callback',
    );
  }

  Future<void> resendActivationCode(String email) async {
    await auth.resend(type: OtpType.signup, email: email.trim().toLowerCase());
  }

  Future<void> verifyCode(
      String email,
      String code, {
        required bool invite,
      }) async {
    final response = await auth.verifyOTP(
      email: email,
      token: code,
      type: invite ? OtpType.invite : OtpType.recovery,
    );
    if (response.session == null) throw StateError('No verified session');
  }

  Future<void> setPassword(String password) async {
    await auth.updateUser(UserAttributes(password: password));
  }

  Future<void> changePassword(String current, String replacement) async {
    final email = auth.currentUser?.email;
    if (email == null) throw StateError('No active account');
    await signIn(email, current);
    await setPassword(replacement);
  }

  Future<void> signOut() async {
    final id = auth.currentUser?.id;
    // Do not retain the cached student/staff directory after explicit logout.
    if (id != null) await _clearCachedAccounts(id);
    try {
      await auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // If the local session has already been cleared, sign-out succeeded
      // on this device even if the server could not be reached.
      if (auth.currentSession != null) rethrow;
    }
  }

  Future<void> updateOwnProfile(String id, Map<String, dynamic> fields) async {
    await supabase.from('profiles').update(fields).eq('id', id).select('id').single();
    await _updateCachedProfile(id, fields);
  }

  Future<void> _updateCachedProfile(
      String id,
      Map<String, dynamic> fields,
      ) async {
    try {
      final local = DatabaseService(ownerId: id);
      final cached = await local.readCachedJson('account_profile');
      if (cached is Map) {
        await local.cacheJson('account_profile', {
          ...Map<String, dynamic>.from(cached),
          ...fields,
        });
      }
    } catch (_) {
      // Profile updates are already stored remotely.
    }
  }

  // Only the fields needed for the offline directory are stored locally.
  // Phone, faculty and programme details are fetched for the online editor.
  Future<List<AccountProfile>?> getLocalAccounts() async {
    final id = auth.currentUser?.id;
    if (id == null || auth.currentSession == null) return null;

    final local = DatabaseService(ownerId: id);
    final cachedProfile = await local.readCachedJson('account_profile');
    if (cachedProfile is! Map ||
        cachedProfile['id'] != id ||
        cachedProfile['role'] != 'admin' ||
        cachedProfile['is_active'] != true) {
      return null;
    }

    final cached = await local.readCachedJson(_accountsCacheKey);
    if (auth.currentUser?.id != id || auth.currentSession == null) return null;
    if (cached is! List) return null;

    return cached.whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .where((row) => row['role'] == 'student' || row['role'] == 'staff')
        .map((row) => AccountProfile(row, isCached: true))
        .toList();
  }

  // Read and save the full directory, not only the current search result.
  Future<List<AccountProfile>> getRemoteAccounts() async {
    final id = auth.currentUser?.id;
    if (id == null) throw const AdminAccessException('Please sign in again.');

    await requireOnlineAdmin(ownerId: id);
    final local = DatabaseService(ownerId: id);
    final rows = <Map<String, dynamic>>[];

    try {
      for (var start = 0; ; start += 100) {
        _checkOwner(local);
        final page = await supabase.from('profiles')
            .select('id,institutional_id,full_name,email,role,is_active,faculty,programme,phone')
            .inFilter('role', ['student', 'staff'])
            .order('full_name').order('id').range(start, start + 99)
            .timeout(const Duration(seconds: 10));
        rows.addAll(page);
        if (page.length < 100) break;
      }
      _checkOwner(local);
      if (auth.currentSession == null) {
        throw const AdminAccessException('Please sign in again.');
      }
    } catch (error) {
      if (_isNetworkError(error)) {
        throw const AdminAccessException(
          'Unable to connect. Showing saved user accounts.',
          offline: true,
        );
      }
      if (error is AuthException ||
          (error is PostgrestException &&
              {'42501', 'PGRST301', 'PGRST302', 'PGRST303'}.contains(error.code))) {
        await _clearCachedProfile(id);
      }
      rethrow;
    }

    try {
      await local.cacheJson(_accountsCacheKey, rows.map((row) => {
        'id': row['id'],
        'institutional_id': row['institutional_id'],
        'full_name': row['full_name'],
        'email': row['email'],
        'role': row['role'],
        'is_active': row['is_active'],
      }).toList());
    } catch (_) {
      // A failed cache write should not stop the online directory.
    }

    if (auth.currentUser?.id != id || auth.currentSession == null) {
      await _clearCachedAccounts(id);
      throw const AdminAccessException('Please sign in again.');
    }
    return rows.map((row) => AccountProfile(row)).toList();
  }

  // Retain the original method for existing callers.
  Future<List<AccountProfile>> accounts(
      String search,
      String? role,
      int offset,
      ) async {
    final rows = await getRemoteAccounts();
    final query = search.trim().toLowerCase();
    final filtered = rows.where((profile) {
      return (role == null || profile.role == role) &&
          (profile.name.toLowerCase().contains(query) ||
              profile.email.toLowerCase().contains(query) ||
              profile.institutionId.toLowerCase().contains(query));
    });
    return filtered.skip(offset).take(30).toList();
  }

  void _checkOwner(DatabaseService store) {
    if (auth.currentUser?.id != store.ownerId) throw StateError('Account changed.');
  }

  Future<void> _uploadPhoto(DatabaseService store, String path, Uint8List bytes) async {
    _checkOwner(store);
    await supabase.storage.from('report-photos').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg')).catchError((Object error) {
      if (error is StorageException && error.statusCode == '409') return path;
      throw error;
    });
  }

  // Compatibility with reports queued by the previous single-photo editor.
  Future<String?> uploadQueuedPhoto(DatabaseService store, String requestId) async {
    _checkOwner(store);
    final cached = await store.readCachedJson('photo_$requestId');
    if (cached is! String || cached.isEmpty) return null;
    final path = '${store.ownerId}/$requestId.jpg';
    await _uploadPhoto(store, path, base64Decode(cached));
    return path;
  }

  Future<void> validateQueuedFacility(
      DatabaseService store,
      OfflineReport report,
      ) async {
    _checkOwner(store);
    final location = await supabase
        .from('facility_locations')
        .select('id')
        .eq('id', report.locationId)
        .eq('is_active', true)
        .maybeSingle();
    final room = await supabase
        .from('facility_rooms')
        .select('id')
        .eq('id', report.roomId)
        .eq('location_id', report.locationId)
        .eq('is_active', true)
        .maybeSingle();
    final category = await supabase
        .from('facility_categories')
        .select('id')
        .eq('id', report.categoryId)
        .eq('is_active', true)
        .maybeSingle();
    final assignment = await supabase
        .from('facility_room_categories')
        .select('room_id, category_id')
        .eq('room_id', report.roomId)
        .eq('category_id', report.categoryId)
        .maybeSingle();
    _checkOwner(store);
    if (location == null ||
        room == null ||
        category == null ||
        assignment == null) {
      throw StateError(
        'Invalid or inactive facility selection. Please update the report before syncing.',
      );
    }
  }

  // Refresh the status AND linked facility names when opening a saved report.
  Future<Map<String, dynamic>?> getOwnReportStatus(String reportId) async {
    final owner = auth.currentUser?.id;
    if (owner == null) return null;
    await _checkConnection();
    final row = await supabase
        .from('facility_reports')
        .select('id, status, updated_at, $reportFacilityColumns')
        .eq('id', reportId)
        .eq('reporter_id', owner)
        .maybeSingle()
        .timeout(const Duration(seconds: 10));
    if (auth.currentUser?.id != owner) return null;
    return row;
  }

  // This view contains only active facility combinations, not other users'
  // details. The database unique index remains the final duplicate check.
  Future<void> checkReportDuplicate({
    required String locationId,
    required String roomId,
    required String categoryId,
    bool allowOffline = false,
  }) async {
    try {
      await _checkConnection();
      final rows = await supabase.from('active_report_facilities')
          .select('location_id')
          .eq('location_id', locationId)
          .eq('room_id', roomId)
          .eq('category_id', categoryId)
          .limit(1)
          .timeout(const Duration(seconds: 10));
      if (rows.isNotEmpty) throw const DuplicateReportException();
    } catch (error) {
      // When submitting offline, queue locally and check again at sync time.
      if (allowOffline && _isNetworkError(error)) return;
      rethrow;
    }
  }

  // A report rejected as a duplicate must not be retried automatically after
  // the original report is completed. Return it to Drafts with its photos.
  Future<void> restoreDuplicateReportAsDraft(
      DatabaseService store,
      OfflineReport report,
      ) async {
    _checkOwner(store);
    final db = await store.database;
    await db.transaction((txn) async {
      final owner = store.ownerId;
      final queued = await txn.query(
        'pending_reports',
        where: 'owner_id = ? AND request_id = ?',
        whereArgs: [owner, report.requestId],
      );
      if (queued.isEmpty) return;
      final saved = OfflineReport.fromMap(queued.single);
      final draftId = await txn.insert('report_drafts', {
        'owner_id': owner,
        'building': saved.locationName,
        'room': saved.roomName,
        'category': saved.categoryName,
        'description': saved.description,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      });
      final photos = await txn.query(
        'pending_report_photos',
        where: 'owner_id = ? AND request_id = ?',
        whereArgs: [owner, report.requestId],
        orderBy: 'created_at, id',
      );
      for (final photo in photos) {
        await txn.insert('draft_photos', {
          'owner_id': owner,
          'id': photo['id'],
          'draft_id': draftId,
          'photo_bytes': photo['photo_bytes'],
          'created_at': photo['created_at'],
        });
      }

      // Preserve a photo from the older single-photo offline queue, if present.
      final legacy = await txn.query(
        'local_cache',
        where: 'owner_id = ? AND cache_key = ?',
        whereArgs: [owner, 'photo_${report.requestId}'],
      );
      if (legacy.isNotEmpty) {
        final encoded = jsonDecode(legacy.single['json_value'] as String);
        if (encoded is String && encoded.isNotEmpty) {
          await txn.insert('draft_photos', {
            'owner_id': owner,
            'id': '${report.requestId}-legacy',
            'draft_id': draftId,
            'photo_bytes': base64Decode(encoded),
            'created_at': saved.createdAt,
          });
        }
      }
      await txn.delete('pending_report_photos',
          where: 'owner_id = ? AND request_id = ?',
          whereArgs: [owner, report.requestId]);
      await txn.delete('pending_reports',
          where: 'owner_id = ? AND request_id = ?',
          whereArgs: [owner, report.requestId]);
      await txn.delete('local_cache',
          where: 'owner_id = ? AND cache_key = ?',
          whereArgs: [owner, 'photo_${report.requestId}']);
    });
  }

  Future<void> syncQueuedReport(DatabaseService store, OfflineReport report) async {
    _checkOwner(store);
    Future<Map<String, dynamic>?> findReport() => supabase
        .from('facility_reports')
        .select('id,photo_path')
        .eq('reporter_id', store.ownerId)
        .eq('client_request_id', report.requestId)
        .maybeSingle()
        .timeout(const Duration(seconds: 10));

    // First recover an already-submitted request. Retrying a photo upload
    // must not mistake the user's own existing report for a duplicate.
    var remote = await findReport();
    if (remote == null) {
      try {
        await checkReportDuplicate(
          locationId: report.locationId,
          roomId: report.roomId,
          categoryId: report.categoryId,
        );
      } on DuplicateReportException {
        remote = await findReport();
        if (remote == null) rethrow;
      }
      if (remote == null) await validateQueuedFacility(store, report);
    }
    _checkOwner(store);
    final photos = (await store.read('pending_report_photos', where: 'request_id = ?', whereArgs: [report.requestId], orderBy: 'created_at, id')).map(PendingReportPhoto.fromMap).toList();
    if (photos.length > 3) throw StateError('Too many photos.');
    final legacyPath = await uploadQueuedPhoto(store, report.requestId);
    final paths = <String>[];
    for (final photo in photos) {
      final path = '${store.ownerId}/${report.requestId}/${photo.id}.jpg';
      await _uploadPhoto(store, path, photo.photoBytes);
      paths.add(path);
    }
    _checkOwner(store);
    if (remote == null) {
      try {
        remote = await supabase.from('facility_reports').insert({
          'client_request_id': report.requestId,
          'location_id': report.locationId,
          'room_id': report.roomId,
          'category_id': report.categoryId,
          'description': report.description,
          'photo_path': legacyPath,
        }).select('id,photo_path').single();
      } on PostgrestException catch (error) {
        if (error.code != '23505') rethrow;
        remote = await findReport();
        if (remote == null) {
          if (!error.message.contains('facility_reports_one_active_per_facility')) {
            rethrow;
          }

          // The database may reject a report even after the earlier check
          // if another user submitted the same combination concurrently.
          // Remove only this request's uploads, when storage permits it.
          try {
            _checkOwner(store);
            final uploaded = [if (legacyPath != null) legacyPath, ...paths];
            if (uploaded.isNotEmpty) {
              await supabase.storage.from('report-photos').remove(uploaded)
                  .timeout(const Duration(seconds: 5));
            }
          } catch (_) {
            // Storage cleanup is best effort; local photos are still saved.
          }
          throw const DuplicateReportException();
        }
      }
    }
    final reportId = remote!['id'] as String;
    for (final path in paths) {
      _checkOwner(store);
      final existing = await supabase.from('report_photos').select('id').eq('report_id', reportId).eq('photo_path', path).maybeSingle();
      if (existing != null) continue;
      try {
        await supabase.from('report_photos').insert({'report_id': reportId, 'photo_path': path});
      } on PostgrestException catch (error) {
        if (error.code != '23505') rethrow;
        final found = await supabase.from('report_photos').select('id').eq('report_id', reportId).eq('photo_path', path).maybeSingle();
        if (found == null) rethrow;
      }
    }
    final db = await store.database;
    await db.transaction((txn) async {
      await txn.delete('pending_report_photos', where: 'owner_id = ? AND request_id = ?', whereArgs: [store.ownerId, report.requestId]);
      await txn.delete('pending_reports', where: 'owner_id = ? AND request_id = ?', whereArgs: [store.ownerId, report.requestId]);
      await txn.delete('local_cache', where: 'owner_id = ? AND cache_key = ?', whereArgs: [store.ownerId, 'photo_${report.requestId}']);
    });
  }

  Future<List<Map<String, dynamic>>> getFaculties() async {
    final rows = await supabase
        .from('faculties')
        .select('id, name')
        .eq('is_active', true)
        .order('name');

    print('Faculty records: $rows');

    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> getProgrammes(
      String facultyId,
      ) async {
    final rows = await supabase
        .from('programmes')
        .select('id, faculty_id, name')
        .eq('faculty_id', facultyId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(rows);
  }

  Future<String> invite(Map<String, String> fields) async {
    await requireOnlineAdmin();
    final response = await supabase.functions.invoke(
      'activate-account',
      body: fields,
    );

    final data = response.data;

    if (response.status < 200 || response.status >= 300) {
      throw StateError(
        data is Map
            ? data['message']?.toString() ?? 'Account creation failed.'
            : 'Account creation failed.',
      );
    }

    if (data is! Map || data['institutional_id'] is! String) {
      throw StateError('Invalid account creation response.');
    }

    return data['institutional_id'] as String;
  }

  Future<void> updateAccount(String id, Map<String, String> fields) async {
    await requireOnlineAdmin();
    await supabase.rpc<dynamic>(
      'admin_edit_account',
      params: {
        'target_id': id,
        'new_name': fields['full_name'],
        'new_faculty': fields['faculty'],
        'new_programme': fields['programme'],
        'new_phone': fields['phone'],
      },
    );
  }

  Future<void> setActive(String id, bool active) async {
    await requireOnlineAdmin();
    await supabase.rpc<dynamic>(
      'admin_set_account_active',
      params: {'target_id': id, 'active': active},
    );
  }
}

String accountError(Object error, String fallback) {
  if (error is AdminAccessException) return error.message;
  if (error is ClientException || error is TimeoutException ||
      error is AuthRetryableFetchException) {
    return 'No Internet connection. Please connect and try again.';
  }
  if (error is PostgrestException && error.message.isNotEmpty) {
    return error.message;
  }
  if (error is FunctionException) {
    final details = error.details;
    if (details is Map && details['message'] is String) {
      return details['message'] as String;
    }
  }
  if (error is AuthException) {
    return switch (error.code) {
      'invalid_credentials' => 'Check your Login ID or email and password.',
      'otp_expired' => 'That code has expired or is invalid.',
      'weak_password' => 'Choose a stronger password.',
      'same_password' =>
      'Choose a password different from your current password.',
      'over_email_send_rate_limit' || 'over_request_rate_limit' =>
      'Too many requests. Wait a moment and try again.',
      _ => fallback,
    };
  }
  return fallback;
}
