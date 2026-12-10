import 'dart:convert';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseService {
  final String ownerId;
  DatabaseService({required this.ownerId});

  static Future<Database>? _opening;
  Future<Database> get database => _opening ??= _open();

  static Future<Database> _open() async {
    try {
      return await openDatabase(
        join(await getDatabasesPath(), 'xiuta.db'),
        version: 6,
        onCreate: (db, version) => _createTables(db),
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 6) {
            await _upgradeNotifications(db);
          }
          await _createTables(db);
        },
      );
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  // Local copies of Supabase tables
  static Future<void> _createTables(Database db) async {
    // Report Drafts
    await db.execute('''
      CREATE TABLE IF NOT EXISTS report_drafts (
        id INTEGER PRIMARY KEY,
        owner_id TEXT NOT NULL,
        building TEXT NOT NULL,
        room TEXT NOT NULL,
        category TEXT NOT NULL,
        description TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    // Pending Reports
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_reports (
        request_id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        location_id TEXT NOT NULL,
        room_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        location_name TEXT NOT NULL,
        room_name TEXT NOT NULL,
        category_name TEXT NOT NULL,
        description TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    // Local Cache
    await db.execute('''
      CREATE TABLE IF NOT EXISTS local_cache (
        owner_id TEXT NOT NULL,
        cache_key TEXT NOT NULL,
        json_value TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (owner_id, cache_key)
      )
    ''');

    // Report Drafts Index
    await db.execute('''
      CREATE INDEX IF NOT EXISTS report_drafts_owner
      ON report_drafts(owner_id, updated_at)
    ''');

    // Pending Reports Index
    await db.execute('''
      CREATE INDEX IF NOT EXISTS pending_reports_owner
      ON pending_reports(owner_id, created_at)
    ''');

    // Facility Locations
    await db.execute('''
      CREATE TABLE IF NOT EXISTS facility_locations (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        name TEXT NOT NULL,
        code TEXT NOT NULL,
        description TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY (owner_id, id),
        UNIQUE (owner_id, code)
      )
    ''');

    // Facility Rooms
    await db.execute('''
      CREATE TABLE IF NOT EXISTS facility_rooms (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        location_id TEXT NOT NULL,
        name TEXT NOT NULL,
        code TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY (owner_id, id),
        UNIQUE (owner_id, location_id, code)
      )
    ''');

    // Facility Categories
    await db.execute('''
      CREATE TABLE IF NOT EXISTS facility_categories (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        name TEXT NOT NULL,
        description TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY (owner_id, id),
        UNIQUE (owner_id, name)
      )
    ''');

    // Facility Room Categories
    await db.execute('''
      CREATE TABLE IF NOT EXISTS facility_room_categories (
        owner_id TEXT NOT NULL,
        room_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        PRIMARY KEY (owner_id, room_id, category_id)
      )
    ''');

    // Facility Rooms Index
    await db.execute('''
      CREATE INDEX IF NOT EXISTS facility_rooms_location
      ON facility_rooms(owner_id, location_id)
    ''');

    // Facility Room Categories Index
    await db.execute('''
      CREATE INDEX IF NOT EXISTS room_categories_category
      ON facility_room_categories(owner_id, category_id)
    ''');

    // Facility Reports
    await db.execute('''
      CREATE TABLE IF NOT EXISTS facility_reports (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        client_request_id TEXT NOT NULL,
        report_code TEXT NOT NULL,
        reporter_id TEXT NOT NULL,
        location_id TEXT NOT NULL,
        room_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        description TEXT NOT NULL,
        photo_path TEXT,
        status TEXT NOT NULL DEFAULT 'pending',
        admin_remark TEXT,
        rejection_reason TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        completed_at TEXT,
        PRIMARY KEY (owner_id, id)
      )
    ''');

    // Report Status History
    await db.execute('''
      CREATE TABLE IF NOT EXISTS report_status_history (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        report_id TEXT NOT NULL,
        changed_by TEXT NOT NULL,
        old_status TEXT NOT NULL,
        new_status TEXT NOT NULL,
        remark TEXT,
        created_at TEXT NOT NULL,
        PRIMARY KEY (owner_id, id)
      )
    ''');

    // Notifications
    await db.execute('''
      CREATE TABLE IF NOT EXISTS notifications (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        report_id TEXT,
        announcement_id TEXT,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        type TEXT NOT NULL DEFAULT 'report_update',
        created_by TEXT,
        read_at TEXT,
        created_at TEXT NOT NULL,
        PRIMARY KEY (owner_id, id)
      )
    ''');

    // Announcements
    await db.execute('''
      CREATE TABLE IF NOT EXISTS announcements (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'draft',
        created_by TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        published_at TEXT,
        PRIMARY KEY (owner_id, id)
      )
    ''');

    // Notifications Index
    await db.execute('''
      CREATE INDEX IF NOT EXISTS notifications_owner_recent
      ON notifications(owner_id, created_at)
    ''');

    // Announcements Index
    await db.execute('''
      CREATE INDEX IF NOT EXISTS announcements_owner_recent
      ON announcements(owner_id, created_at)
    ''');

    // Account Profiles
    await db.execute('''
      CREATE TABLE IF NOT EXISTS profiles (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        institutional_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        email TEXT NOT NULL,
        role TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        faculty TEXT,
        programme TEXT,
        date_of_birth TEXT,
        phone TEXT,
        address TEXT,
        created_at TEXT NOT NULL,
        avatar_path TEXT,
        PRIMARY KEY (owner_id, id)
      )
    ''');

    // Report Photos
    await db.execute('''
      CREATE TABLE IF NOT EXISTS report_photos (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        report_id TEXT NOT NULL,
        photo_path TEXT NOT NULL,
        created_at TEXT NOT NULL,
        PRIMARY KEY(owner_id,
        id),
        UNIQUE(owner_id,
        report_id,
        photo_path)
      )
    ''');

    // Pending Report Photos
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_report_photos (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        request_id TEXT NOT NULL,
        photo_bytes BLOB NOT NULL,
        created_at TEXT NOT NULL,
        PRIMARY KEY(owner_id,
        id)
      )
    ''');

    // Draft Photos
    await db.execute('''
      CREATE TABLE IF NOT EXISTS draft_photos (
        owner_id TEXT NOT NULL,
        id TEXT NOT NULL,
        draft_id INTEGER NOT NULL,
        photo_bytes BLOB NOT NULL,
        created_at TEXT NOT NULL,
        PRIMARY KEY(owner_id,
        id)
      )
    ''');

    // Report Photos Index
    await db.execute('''
    CREATE INDEX IF NOT EXISTS report_photos_report 
    ON report_photos(owner_id, report_id)
    ''');

    // Pending Photos Photos Index
    await db.execute('''
    CREATE INDEX IF NOT EXISTS pending_photos_request 
    ON pending_report_photos(owner_id, request_id)
    ''');

    // Draft Photos Index
    await db.execute('''
    CREATE INDEX IF NOT EXISTS draft_photos_draft 
    ON draft_photos(owner_id, draft_id)
    ''');
  }

  // ==========================================
  // DATABASE MIGRATION
  // ==========================================
  // Upgrade notifications table from version 5 to 6
  static Future<void> _upgradeNotifications(
      Database db,
  ) async {
    // Check whether the old table exists
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master "
          "WHERE type = 'table' AND name = 'notifications'",
    );
    if (tables.isEmpty) return;
    // Rename existing table
    await db.execute('''
      ALTER TABLE notifications
      RENAME TO notifications_old
    ''');

    // Create updated notifications table
    await db.execute('''
    CREATE TABLE notifications (
      owner_id TEXT NOT NULL,
      id TEXT NOT NULL,
      user_id TEXT NOT NULL,
      report_id TEXT,
      announcement_id TEXT,
      title TEXT NOT NULL,
      body TEXT NOT NULL,
      type TEXT NOT NULL DEFAULT 'report_update',
      created_by TEXT,
      read_at TEXT,
      created_at TEXT NOT NULL,
      PRIMARY KEY (owner_id, id)
      )
    ''');

    // Copy existing notifications
    await db.execute('''
      INSERT INTO notifications (
        owner_id,
        id,
        user_id,
        report_id,
        title,
        body,
        read_at,
        created_at,
        type
     )
      SELECT
        owner_id,
        id,
        user_id,
        report_id,
        title,
        body,
        read_at,
        created_at,
        'report_update'
      FROM notifications_old
    ''');

    // Remove old table after copying records
    await db.execute('''
      DROP TABLE notifications_old
    ''');
  }

  // ==========================================
  // LOCAL DATABASE CRUD FUNCTIONS
  // ==========================================
  // Insert records
  Future<int> insert(
      String table,
      Map<String, Object?> data,
      ) async {
    final db = await database;
    return db.insert(
      table,
      {
        ...data,
        'owner_id': ownerId,
      },
    );
  }

  // Read records
  Future<List<Map<String, Object?>>> read(
      String table, {
        String? where,
        List<Object?>? whereArgs,
        String? orderBy,
      }) async {
    final db = await database;
    return db.query(
      table,
      where: where == null
          ? 'owner_id = ?'
          : 'owner_id = ? AND ($where)',
      whereArgs: [ownerId, ...?whereArgs],
      orderBy: orderBy,
    );
  }

  // Update records
  Future<int> update(
      String table,
      Map<String, Object?> data,
      String where,
      List<Object?> whereArgs,
      ) async {
    final db = await database;
    return db.update(
      table,
      {
        ...data,
        'owner_id': ownerId,
      },
      where: 'owner_id = ? AND ($where)',
      whereArgs: [ownerId, ...whereArgs],
    );
  }

  // Delete records
  Future<int> delete(String table, String where, List<Object?> whereArgs) async {
    final db = await database;
    return db.transaction((txn) async {
      if (table == 'report_drafts') {
        final rows = await txn.query(
            table, columns: ['id'],
            where: 'owner_id = ? AND ($where)',
            whereArgs: [ownerId, ...whereArgs]
        );
        for (final row in rows) {
          await txn.delete(
              'draft_photos',
              where: 'owner_id = ? AND draft_id = ?',
              whereArgs: [ownerId, row['id']]
          );
        }
      }
      return txn.delete(
          table,
          where: 'owner_id = ? AND ($where)',
          whereArgs: [ownerId, ...whereArgs]
      );
    });
  }


  // ==========================================
  // LOCAL JSON CACHE
  // ==========================================
  // Compatibility for existing student and account caches
  Future<void> cacheJson(
      String key,
      Object value,
      ) async {
    final db = await database;
    await db.insert(
      'local_cache',
      {
        'owner_id': ownerId,
        'cache_key': key,
        'json_value': jsonEncode(value),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // Read cached JSON
  Future<Object?> readCachedJson(String key) async {
    final rows = await read(
      'local_cache',
      where: 'cache_key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty
        ? null
        : jsonDecode(rows.first['json_value'] as String);
  }
}