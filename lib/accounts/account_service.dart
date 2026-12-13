import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mad_assignment_xiuta/database_service.dart';
import 'package:mad_assignment_xiuta/draft_model.dart';

class AccountProfile {
  const AccountProfile(this.values);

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

class AccountService {
  const AccountService([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get supabase => _client ?? Supabase.instance.client;
  GoTrueClient get auth => supabase.auth;

  Future<AccountProfile?> currentProfile() async {
    final id = auth.currentUser?.id;
    if (id == null) return null;
    final local = DatabaseService(ownerId: id);
    try {
      final row = await supabase
          .from('profiles')
          .select()
          .eq('id', id)
          .maybeSingle();
      if (row == null) return null;
      try {
        await local.cacheJson('account_profile', row);
      } catch (_) {
        // The account still works online if local storage is unavailable.
      }
      return AccountProfile(row);
    } catch (_) {
      try {
        final cached = await local.readCachedJson('account_profile');
        if (cached is Map) {
          final profile = AccountProfile(Map<String, dynamic>.from(cached));
          // Admin operations must always validate against Supabase.
          if (!profile.isAdmin) return profile;
        }
      } catch (_) {
        // Report the original profile-load error below.
      }
      rethrow;
    }
  }

  Future<void> signIn(String identifier, String password) async {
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

  Future<void> signOut() => auth.signOut(scope: SignOutScope.local);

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

  Future<List<AccountProfile>> accounts(
      String search,
      String? role,
      int offset,
      ) async {
    // Practical 11: read rows directly, then filter the small campus user list.
    final rows = <Map<String, dynamic>>[];
    for (var start = 0; ; start += 100) {
      final page = await supabase.from('profiles').select()
          .inFilter('role', ['student', 'staff'])
          .order('full_name').order('id').range(start, start + 99);
      rows.addAll(page);
      if (page.length < 100) break;
    }
    final query = search.trim().toLowerCase();
    final filtered = rows.map((row) => AccountProfile(row)).where((profile) {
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

  Future<void> syncQueuedReport(DatabaseService store, OfflineReport report) async {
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
    final existingReport = await supabase
        .from('facility_reports')
        .select('id')
        .eq('reporter_id', store.ownerId)
        .eq('client_request_id', report.requestId)
        .maybeSingle();

    if (existingReport == null) {
      await validateQueuedFacility(store, report);
    }

    Future<Map<String, dynamic>?> findReport() => supabase.from('facility_reports').select('id,photo_path').eq('reporter_id', store.ownerId).eq('client_request_id', report.requestId).maybeSingle();
    var remote = await findReport();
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
        if (remote == null) rethrow;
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
    await supabase.rpc<dynamic>(
      'admin_set_account_active',
      params: {'target_id': id, 'active': active},
    );
  }
}

String accountError(Object error, String fallback) {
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
