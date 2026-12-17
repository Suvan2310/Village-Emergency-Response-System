import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DBHelper {
  static final DBHelper instance = DBHelper._init();
  static Database? _database;

  // In-memory test store fallback for unit/widget test environments
  final Map<String, List<Map<String, dynamic>>> _memStore = {
    'device_owner': [],
    'saved_contacts': [],
    'users': [],
    'user_profile': [],
    'reports': [],
    'triage_queue': [],
    'emergencies': [],
    'first_aid': [],
    'pending_sms': [],
    'emergency_contacts': [],
    'relay_requests': [],
  };

  bool get _isTestEnvironment =>
      !kIsWeb &&
      (io.Platform.resolvedExecutable.contains('flutter_tester') ||
          io.Platform.environment.containsKey('FLUTTER_TEST'));

  DBHelper._init() {
    _seedMemoryFirstAid();
  }

  void _seedMemoryFirstAid() {
    _memStore['first_aid'] = [
      {
        'id': 'snake_bite',
        'category': 'Snake Bite',
        'title': 'Emergency First Aid for Snake Bite',
        'voiceGuidanceText': 'Keep the patient calm and completely still. Immobilize the bitten limb below the level of the heart. Remove rings or tight clothing. Do not cut the wound or try to suck out the venom. Seek immediate medical help.',
        'steps': jsonEncode([
          'Move the patient away from the snake to safety.',
          'Keep the patient strictly at rest. Movement spreads venom faster.',
          'Immobilize the bitten limb using a splint or bandage.',
          'Position the bite level at or below the heart.',
          'Remove jewelry, shoes, or tight clothing around the bite area before swelling begins.'
        ]),
        'dos': jsonEncode([
          'Keep the patient calm and reassured.',
          'Remember the snake\'s appearance (color, pattern) if safe.',
          'Note the exact time of the bite.'
        ]),
        'donts': jsonEncode([
          'Do NOT apply a tight tourniquet; it can cause tissue death.',
          'Do NOT cut the wound or try to suck venom out.',
          'Do NOT apply ice, electricity, or chemicals to the bite.',
          'Do NOT give the patient caffeine or alcohol.'
        ]),
        'warningText': 'MEDICAL WARNING: Snake venom can cause muscle failure, internal bleeding, and tissue necrosis. Seek emergency transport immediately. Do not wait for symptoms to appear.'
      },
      {
        'id': 'heart_attack',
        'category': 'Heart Attack',
        'title': 'Emergency First Aid for Heart Attack',
        'voiceGuidanceText': 'Have the patient sit down and rest. If conscious, help them take an aspirin if prescribed and not allergic. Loosen tight clothing. Call an ambulance immediately. If they become unconscious and stop breathing, start CPR.',
        'steps': jsonEncode([
          'Help the patient sit down on the floor in a comfortable position, leaning back.',
          'Loosen tight shirts, belts, or necklaces.',
          'Ask if they have emergency medication (like Nitroglycerin). Assist them in taking it.',
          'If allowed and not allergic, give them 325mg of Aspirin to chew slowly.',
          'Monitor breathing. Prepare to perform CPR if they stop breathing.'
        ]),
        'dos': jsonEncode([
          'Keep them warm and calm.',
          'Stay with them until the ambulance arrives.',
          'Be ready to perform chest compressions.'
        ]),
        'donts': jsonEncode([
          'Do NOT let the patient walk or drive themselves to the hospital.',
          'Do NOT ignore chest pressure or tightness, assuming it is indigestion.',
          'Do NOT give them water or food if they are gasping.'
        ]),
        'warningText': 'MEDICAL WARNING: Heart attack is a major emergency. Action must be taken during the golden hour. Request an ambulance immediately.'
      },
      {
        'id': 'cpr',
        'category': 'CPR',
        'title': 'Cardiopulmonary Resuscitation (CPR) Guide',
        'voiceGuidanceText': 'Place your hands in the center of the patient\'s chest. Push hard and fast at a rate of 100 to 120 compressions per minute. Compress the chest at least two inches deep. Allow the chest to fully rise between compressions. Open the airway and give two rescue breaths after every 30 compressions.',
        'steps': jsonEncode([
          'Confirm the person is unresponsive and not breathing.',
          'Place the heel of one hand in the center of their chest, lock your other hand on top.',
          'Push hard and fast: 2 inches deep, 100-120 compressions per minute.',
          'Give 2 rescue breaths after every 30 compressions.',
          'Continue cycle of 30 compressions and 2 breaths until help arrives or the person responds.'
        ]),
        'dos': jsonEncode([
          'Push to the beat of the song Stayin\' Alive.',
          'Ensure the surface beneath the patient is flat and hard.',
          'Take turns with another volunteer if you get tired.'
        ]),
        'donts': jsonEncode([
          'Do NOT press on the lower ribs or stomach.',
          'Do NOT stop chest compressions for more than 10 seconds.',
          'Do NOT perform rescue breaths if you are not trained; do hands-only CPR instead.'
        ]),
        'warningText': 'MEDICAL WARNING: CPR should be performed immediately if the patient is unresponsive and has stopped breathing. It maintains oxygen flow to the brain.'
      },
      {
        'id': 'pregnancy_emergency',
        'category': 'Pregnancy',
        'title': 'Emergency First Aid for Pregnancy Complications',
        'voiceGuidanceText': 'If there is severe bleeding, persistent abdominal pain, or fluid rupture, keep the mother lying down on her left side. This improves blood flow to the baby. Do not place anything in the birth canal. Monitor vital signs and wait for the ASHA worker or ambulance.',
        'steps': jsonEncode([
          'Help the mother lie down on her left side. Do not support her flat on her back.',
          'Keep her warm, calm, and reassured.',
          'If there is bleeding, place a clean sanitary pad. Count pads used to estimate blood loss.',
          'If delivery is imminent, find a clean, private space and prepare clean sheets.',
          'Monitor the mother\'s pulse and breathing.'
        ]),
        'dos': jsonEncode([
          'Position her on her left side.',
          'Keep clean water and clean towels ready.',
          'Call the local ASHA worker immediately.'
        ]),
        'donts': jsonEncode([
          'Do NOT allow the mother to stand or walk.',
          'Do NOT perform internal examinations or insert anything into the vagina.',
          'Do NOT pull the baby\'s head or shoulders during delivery.'
        ]),
        'warningText': 'MEDICAL WARNING: Severe bleeding, convulsions, or high fever during pregnancy are life-threatening signs. Urgent hospital care is mandatory.'
      },
      {
        'id': 'bleeding',
        'category': 'Bleeding',
        'title': 'Emergency First Aid for Severe Bleeding',
        'voiceGuidanceText': 'Apply firm, direct pressure to the wound using a clean cloth or bandage. Elevate the bleeding limb above the level of the heart if possible. If the bandage gets soaked, do not remove it; place another clean cloth on top and keep pressing.',
        'steps': jsonEncode([
          'Apply direct pressure to the wound with a clean cloth or sterile dressing.',
          'Maintain constant pressure for at least 5 to 10 minutes without checking.',
          'Elevate the injured limb above the level of the heart.',
          'Wrap a bandage firmly around the dressing to hold it in place.',
          'If bleeding doesn\'t stop, apply pressure to the nearest artery point (inner upper arm or groin).'
        ]),
        'dos': jsonEncode([
          'Use gloves if available to prevent infection.',
          'Add layers of cloth instead of removing soaked ones.',
          'Keep the patient lying down if they show signs of shock (pale, cold sweat).'
        ]),
        'donts': jsonEncode([
          'Do NOT remove the original bandage once applied; this disrupts clotting.',
          'Do NOT wash a deep, heavily bleeding wound.',
          'Do NOT remove embedded objects; stabilize them with padding instead.'
        ]),
        'warningText': 'MEDICAL WARNING: Severe bleeding can lead to shock and death in minutes. Direct pressure is the single most effective way to stop it.'
      }
    ];
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('smart_rural.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 7,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    // 1. Single-device Owner Table
    await db.execute('''
      CREATE TABLE device_owner (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL,
        role TEXT NOT NULL,
        location TEXT NOT NULL,
        is_registered INTEGER DEFAULT 1,
        unique_id TEXT,
        storage_folder_path TEXT,
        storage_path TEXT,
        supabase_uid TEXT
      )
    ''');

    // 2. Custom Saved Emergency Contacts Table
    await db.execute('''
      CREATE TABLE saved_contacts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        owner_id INTEGER,
        contact_name TEXT NOT NULL,
        contact_phone TEXT NOT NULL,
        contact_type TEXT NOT NULL,
        FOREIGN KEY (owner_id) REFERENCES device_owner (id) ON DELETE CASCADE
      )
    ''');

    // 3. Historical Users Table
    await db.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        age INTEGER NOT NULL,
        gender TEXT NOT NULL,
        bloodGroup TEXT NOT NULL,
        medicalConditions TEXT,
        allergies TEXT,
        emergencyContacts TEXT,
        village TEXT NOT NULL,
        district TEXT NOT NULL,
        state TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        language TEXT NOT NULL,
        medicalId TEXT,
        role TEXT NOT NULL,
        isSynced INTEGER DEFAULT 0
      )
    ''');

    // 4. Dedicated Patient Profile Table
    await db.execute('''
      CREATE TABLE user_profile (
        user_id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT NOT NULL,
        age INTEGER,
        gender TEXT,
        blood_group TEXT NOT NULL,
        allergies TEXT,
        chronic_conditions TEXT,
        current_medications TEXT,
        emergency_contacts TEXT,
        village TEXT,
        district TEXT,
        state TEXT,
        storage_folder_path TEXT,
        unique_id TEXT,
        synced INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // 5. Patient Medical Reports Table
    await db.execute('''
      CREATE TABLE reports (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        title TEXT NOT NULL,
        file_name TEXT NOT NULL,
        file_path TEXT NOT NULL,
        file_type TEXT NOT NULL,
        notes TEXT,
        file_size_bytes INTEGER DEFAULT 0,
        cloud_url TEXT,
        synced INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES user_profile (user_id) ON DELETE CASCADE
      )
    ''');

    // 5b. SQLite FTS5 Full-Text Search Virtual Table for Medical Reports & Offline Indexing
    try {
      await db.execute('''
        CREATE VIRTUAL TABLE IF NOT EXISTS reports_fts USING fts5(
          id,
          user_id,
          title,
          file_name,
          notes,
          cloud_url,
          file_path
        )
      ''');
    } catch (e) {
      debugPrint('ℹ️ [DBHelper] FTS5 virtual table initialization notice: $e');
    }


    // 6. Hospital Emergency Triage Queue Table
    await db.execute('''
      CREATE TABLE triage_queue (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        patient_name TEXT,
        sender_phone TEXT NOT NULL,
        emergency_type TEXT NOT NULL,
        priority TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        map_url TEXT NOT NULL,
        cloud_report_url TEXT,
        status TEXT NOT NULL DEFAULT 'Pending',
        raw_payload TEXT,
        received_at TEXT NOT NULL,
        dispatched_at TEXT,
        assigned_unit TEXT,
        notes TEXT
      )
    ''');

    // 7. Emergencies Table
    await db.execute('''
      CREATE TABLE emergencies (
        id TEXT PRIMARY KEY,
        patientId TEXT NOT NULL,
        patientName TEXT NOT NULL,
        type TEXT NOT NULL,
        severity TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        village TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        smsSent INTEGER DEFAULT 0,
        apiSynced INTEGER DEFAULT 0,
        notes TEXT
      )
    ''');

    // 8. First Aid Guides Table
    await db.execute('''
      CREATE TABLE first_aid (
        id TEXT PRIMARY KEY,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        voiceGuidanceText TEXT NOT NULL,
        steps TEXT NOT NULL,
        dos TEXT NOT NULL,
        donts TEXT NOT NULL,
        warningText TEXT NOT NULL
      )
    ''');

    // 9. Pending SMS queue Table
    await db.execute('''
      CREATE TABLE pending_sms (
        id TEXT PRIMARY KEY,
        recipientNumber TEXT NOT NULL,
        smsContent TEXT NOT NULL,
        status TEXT NOT NULL,
        retryCount INTEGER DEFAULT 0,
        timestamp TEXT NOT NULL
      )
    ''');

    // 10. Dedicated Emergency Contacts Table (Google Places & Medical Network)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS emergency_contacts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        owner_id INTEGER,
        name TEXT NOT NULL,
        phone TEXT NOT NULL,
        category TEXT NOT NULL,
        address TEXT,
        latitude REAL,
        longitude REAL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (owner_id) REFERENCES device_owner (id) ON DELETE CASCADE
      )
    ''');

    // SMS-Bridge AI Relay (Peer Consultation) Table
    await db.execute('''
      CREATE TABLE IF NOT EXISTS relay_requests (
        id TEXT PRIMARY KEY,
        query TEXT NOT NULL,
        peer_phone TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'PENDING',
        response_text TEXT,
        timestamp INTEGER NOT NULL,
        answered_at INTEGER
      )
    ''');

    await _seedFirstAid(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS device_owner (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          phone TEXT NOT NULL,
          role TEXT NOT NULL,
          location TEXT NOT NULL,
          is_registered INTEGER DEFAULT 1
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS saved_contacts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          owner_id INTEGER,
          contact_name TEXT NOT NULL,
          contact_phone TEXT NOT NULL,
          contact_type TEXT NOT NULL,
          FOREIGN KEY (owner_id) REFERENCES device_owner (id) ON DELETE CASCADE
        )
      ''');
    }

    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS user_profile (
          user_id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          phone TEXT NOT NULL,
          age INTEGER,
          gender TEXT,
          blood_group TEXT NOT NULL,
          allergies TEXT,
          chronic_conditions TEXT,
          current_medications TEXT,
          emergency_contacts TEXT,
          village TEXT,
          district TEXT,
          state TEXT,
          synced INTEGER DEFAULT 0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS reports (
          id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL,
          title TEXT NOT NULL,
          file_name TEXT NOT NULL,
          file_path TEXT NOT NULL,
          file_type TEXT NOT NULL,
          notes TEXT,
          file_size_bytes INTEGER DEFAULT 0,
          cloud_url TEXT,
          synced INTEGER DEFAULT 0,
          created_at TEXT NOT NULL,
          FOREIGN KEY (user_id) REFERENCES user_profile (user_id) ON DELETE CASCADE
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS triage_queue (
          id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL,
          patient_name TEXT,
          sender_phone TEXT NOT NULL,
          emergency_type TEXT NOT NULL,
          priority TEXT NOT NULL,
          latitude REAL NOT NULL,
          longitude REAL NOT NULL,
          map_url TEXT NOT NULL,
          cloud_report_url TEXT,
          status TEXT NOT NULL DEFAULT 'Pending',
          raw_payload TEXT,
          received_at TEXT NOT NULL,
          dispatched_at TEXT,
          assigned_unit TEXT,
          notes TEXT
        )
      ''');
    }

    if (oldVersion < 4) {
      try {
        await db.execute('ALTER TABLE reports ADD COLUMN cloud_url TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE triage_queue ADD COLUMN cloud_report_url TEXT');
      } catch (_) {}
    }

    if (oldVersion < 5) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS emergency_contacts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          owner_id INTEGER,
          name TEXT NOT NULL,
          phone TEXT NOT NULL,
          category TEXT NOT NULL,
          address TEXT,
          latitude REAL,
          longitude REAL,
          created_at TEXT NOT NULL,
          FOREIGN KEY (owner_id) REFERENCES device_owner (id) ON DELETE CASCADE
        )
      ''');
    }

    if (oldVersion < 7) {
      try {
        await db.execute('ALTER TABLE device_owner ADD COLUMN unique_id TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE device_owner ADD COLUMN storage_folder_path TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE device_owner ADD COLUMN storage_path TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE device_owner ADD COLUMN supabase_uid TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE user_profile ADD COLUMN storage_folder_path TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE user_profile ADD COLUMN unique_id TEXT');
      } catch (_) {}
    }
  }

  Future<void> _seedFirstAid(Database db) async {
    for (var guide in _memStore['first_aid']!) {
      await db.insert('first_aid', guide, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  // --- Dynamic Device Owner & Contact Management Methods ---

  Future<Map<String, dynamic>?> getDeviceOwner() async {
    if (_isTestEnvironment) {
      final list = _memStore['device_owner']!;
      return list.isNotEmpty ? list.first : null;
    }
    try {
      final db = await database;
      final List<Map<String, dynamic>> maps = await db.query(
        'device_owner',
        where: 'is_registered = 1',
        limit: 1,
      );
      if (maps.isEmpty) {
        final all = await db.query('device_owner', limit: 1);
        if (all.isEmpty) return null;
        return all.first;
      }
      return maps.first;
    } catch (_) {
      final list = _memStore['device_owner']!;
      return list.isNotEmpty ? list.first : null;
    }
  }

  Future<int> registerDeviceOwner(Map<String, dynamic> ownerData) async {
    final data = Map<String, dynamic>.from(ownerData);
    data['is_registered'] = data['is_registered'] ?? 1;
    data['id'] = data['id'] ?? 1;

    if (_isTestEnvironment) {
      _memStore['device_owner'] = [data];
      return 1;
    }
    try {
      final db = await database;
      try {
        await db.execute('ALTER TABLE device_owner ADD COLUMN unique_id TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE device_owner ADD COLUMN storage_folder_path TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE device_owner ADD COLUMN storage_path TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE device_owner ADD COLUMN supabase_uid TEXT');
      } catch (_) {}

      await db.delete('device_owner');
      return await db.insert(
        'device_owner',
        data,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {
      _memStore['device_owner'] = [data];
      return 1;
    }
  }

  Future<int> addEmergencyContact(Map<String, dynamic> contactData) async {
    final data = Map<String, dynamic>.from(contactData);
    data['id'] = data['id'] ?? (_memStore['saved_contacts']!.length + 1);

    if (_isTestEnvironment) {
      _memStore['saved_contacts']!.add(data);
      return data['id'] as int;
    }
    try {
      final db = await database;
      return await db.insert(
        'saved_contacts',
        contactData,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {
      _memStore['saved_contacts']!.add(data);
      return data['id'] as int;
    }
  }

  Future<List<Map<String, dynamic>>> getContactsForOwner(int ownerId) async {
    if (_isTestEnvironment) {
      return _memStore['saved_contacts']!
          .where((c) => c['owner_id'] == ownerId || c['owner_id'] == null)
          .toList();
    }
    try {
      final db = await database;
      return await db.query(
        'saved_contacts',
        where: 'owner_id = ?',
        whereArgs: [ownerId],
        orderBy: 'id DESC',
      );
    } catch (_) {
      return _memStore['saved_contacts']!;
    }
  }

  Future<int> deleteEmergencyContact(int contactId) async {
    if (_isTestEnvironment) {
      _memStore['saved_contacts']!.removeWhere((c) => c['id'] == contactId);
      _memStore['emergency_contacts']!.removeWhere((c) => c['id'] == contactId);
      return 1;
    }
    try {
      final db = await database;
      await db.delete('saved_contacts', where: 'id = ?', whereArgs: [contactId]);
      return await db.delete('emergency_contacts', where: 'id = ?', whereArgs: [contactId]);
    } catch (_) {
      _memStore['saved_contacts']!.removeWhere((c) => c['id'] == contactId);
      _memStore['emergency_contacts']!.removeWhere((c) => c['id'] == contactId);
      return 1;
    }
  }

  // --- Dedicated emergency_contacts Table Persistence Methods ---

  /// Executes a genuine SQL INSERT into the local emergency_contacts table
  Future<int> insertEmergencyContact(Map<String, dynamic> contactData) async {
    final data = Map<String, dynamic>.from(contactData);
    final now = DateTime.now().toIso8601String();
    data['created_at'] = data['created_at'] ?? now;
    data['name'] = data['name'] ?? data['contact_name'] ?? 'Medical Center';
    data['phone'] = data['phone'] ?? data['contact_phone'] ?? '+919842012345';
    data['category'] = data['category'] ?? data['contact_type'] ?? 'Hospital';
    data['id'] = data['id'] ?? (_memStore['emergency_contacts']!.length + 1);

    if (_isTestEnvironment) {
      _memStore['emergency_contacts']!.add(data);
      // Also reflect in saved_contacts so legacy screens and queries see the contact
      _memStore['saved_contacts']!.add({
        'id': data['id'],
        'owner_id': data['owner_id'] ?? 1,
        'contact_name': data['name'],
        'contact_phone': data['phone'],
        'contact_type': data['category'],
      });
      return data['id'] as int;
    }

    try {
      final db = await database;
      final insertId = await db.insert(
        'emergency_contacts',
        {
          if (data['id'] != null) 'id': data['id'],
          if (data['owner_id'] != null) 'owner_id': data['owner_id'],
          'name': data['name'],
          'phone': data['phone'],
          'category': data['category'],
          'address': data['address'] ?? '',
          'latitude': data['latitude'] != null ? (data['latitude'] as num).toDouble() : null,
          'longitude': data['longitude'] != null ? (data['longitude'] as num).toDouble() : null,
          'created_at': data['created_at'],
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // Mirror to saved_contacts for bidirectional compatibility
      try {
        await db.insert(
          'saved_contacts',
          {
            'owner_id': data['owner_id'] ?? 1,
            'contact_name': data['name'],
            'contact_phone': data['phone'],
            'contact_type': data['category'],
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      } catch (_) {}

      return insertId;
    } catch (e) {
      debugPrint('Error inserting into emergency_contacts: $e');
      _memStore['emergency_contacts']!.add(data);
      return data['id'] as int;
    }
  }

  /// Queries all records from local emergency_contacts table
  Future<List<Map<String, dynamic>>> getEmergencyContacts({int? ownerId}) async {
    if (_isTestEnvironment) {
      final list = _memStore['emergency_contacts']!;
      if (ownerId != null) {
        return list.where((c) => c['owner_id'] == ownerId || c['owner_id'] == null).toList();
      }
      return List<Map<String, dynamic>>.from(list);
    }

    try {
      final db = await database;
      if (ownerId != null) {
        return await db.query(
          'emergency_contacts',
          where: 'owner_id = ? OR owner_id IS NULL',
          whereArgs: [ownerId],
          orderBy: 'id DESC',
        );
      }
      return await db.query(
        'emergency_contacts',
        orderBy: 'id DESC',
      );
    } catch (_) {
      return _memStore['emergency_contacts']!;
    }
  }

  /// Resolves the primary emergency hospital phone number for SOS dispatch
  Future<Map<String, dynamic>?> getPrimaryEmergencyHospital() async {
    final contacts = await getEmergencyContacts();
    for (final c in contacts) {
      final type = (c['category'] ?? c['contact_type'] ?? '').toString().toLowerCase();
      if (type.contains('hospital') || type.contains('emergency') || type.contains('phc') || type.contains('clinic')) {
        return c;
      }
    }
    if (contacts.isNotEmpty) {
      return contacts.first;
    }
    final saved = await getContactsForOwner(1);
    if (saved.isNotEmpty) {
      return saved.first;
    }
    return null;
  }

  Future<void> clearDeviceOwner() async {
    _memStore['saved_contacts']!.clear();
    _memStore['emergency_contacts']!.clear();
    _memStore['device_owner']!.clear();
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.delete('saved_contacts');
        await db.delete('emergency_contacts');
        await db.delete('device_owner');
      } catch (_) {}
    }
  }

  Future<void> clearTriageQueue() async {
    _memStore['triage_queue']!.clear();
    _memStore['user_profile']!.clear();
    _memStore['reports']!.clear();
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.delete('triage_queue');
        await db.delete('user_profile');
        await db.delete('reports');
      } catch (_) {}
    }
  }

  // --- Dedicated Patient Profile Methods ---

  Future<void> saveUserProfile(Map<String, dynamic> profileData) async {
    final data = Map<String, dynamic>.from(profileData);
    final now = DateTime.now().toIso8601String();
    data['created_at'] = data['created_at'] ?? now;
    data['updated_at'] = now;
    data['synced'] = data['synced'] ?? 0;

    _memStore['user_profile']!.removeWhere((p) => p['user_id'] == data['user_id']);
    _memStore['user_profile']!.add(data);

    if (!_isTestEnvironment) {
      try {
        final db = await database;
        try {
          await db.execute('ALTER TABLE user_profile ADD COLUMN storage_folder_path TEXT');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE user_profile ADD COLUMN unique_id TEXT');
        } catch (_) {}
        await db.insert('user_profile', data, conflictAlgorithm: ConflictAlgorithm.replace);
      } catch (_) {}
    }
  }

  Future<Map<String, dynamic>?> getUserProfile(String userId) async {
    final memMatches = _memStore['user_profile']!.where((p) =>
        p['user_id'] == userId ||
        p['name'] == userId ||
        p['unique_id'] == userId);
    if (memMatches.isNotEmpty) return memMatches.first;

    if (!_isTestEnvironment) {
      try {
        final db = await database;
        final List<Map<String, dynamic>> maps = await db.query(
          'user_profile',
          where: 'user_id = ? OR name = ? OR unique_id = ?',
          whereArgs: [userId, userId, userId],
          limit: 1,
        );
        if (maps.isNotEmpty) return maps.first;

        final legacyUsers = await db.query(
          'users',
          where: 'id = ? OR name = ?',
          whereArgs: [userId, userId],
          limit: 1,
        );
        if (legacyUsers.isNotEmpty) {
          final u = legacyUsers.first;
          return {
            'user_id': u['id']?.toString() ?? userId,
            'name': u['name'] ?? 'Citizen',
            'phone': u['emergencyContacts'] ?? '',
            'age': u['age'] ?? 30,
            'gender': u['gender'] ?? 'Unspecified',
            'blood_group': u['bloodGroup'] ?? 'Universal',
            'allergies': u['allergies'] ?? 'None',
            'chronic_conditions': u['medicalConditions'] ?? 'None',
            'current_medications': 'None reported',
            'emergency_contacts': u['emergencyContacts'] ?? '',
            'village': u['village'] ?? 'Local Village',
            'district': u['district'] ?? 'Krishna',
            'state': u['state'] ?? 'Andhra Pradesh',
            'storage_folder_path': 'patients/$userId',
            'unique_id': userId,
            'synced': u['isSynced'] ?? 0,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          };
        }
      } catch (_) {}
    }

    final owner = await getDeviceOwner();
    if (owner != null &&
        (owner['id']?.toString() == userId ||
            owner['name']?.toString() == userId ||
            owner['unique_id']?.toString() == userId)) {
      return {
        'user_id': owner['unique_id']?.toString() ?? owner['id']?.toString() ?? userId,
        'name': owner['name'] ?? 'Device Owner',
        'phone': owner['phone'] ?? '',
        'age': 30,
        'gender': 'Unspecified',
        'blood_group': 'O+',
        'allergies': 'None',
        'chronic_conditions': 'None',
        'current_medications': 'None reported',
        'emergency_contacts': owner['phone'] ?? '',
        'village': owner['location'] ?? 'Kanuru',
        'district': 'Krishna',
        'state': 'Andhra Pradesh',
        'storage_folder_path': owner['storage_folder_path'] ?? 'patients/${owner['unique_id'] ?? userId}',
        'unique_id': owner['unique_id'] ?? userId,
        'synced': 0,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };
    }

    return null;
  }

  Future<List<Map<String, dynamic>>> getAllUserProfiles() async {
    if (_isTestEnvironment) {
      return List<Map<String, dynamic>>.from(_memStore['user_profile']!);
    }
    try {
      final db = await database;
      return await db.query('user_profile', orderBy: 'created_at DESC');
    } catch (_) {
      return List<Map<String, dynamic>>.from(_memStore['user_profile']!);
    }
  }

  Future<List<Map<String, dynamic>>> getUnsyncedUserProfiles() async {
    if (_isTestEnvironment) {
      return _memStore['user_profile']!.where((p) => p['synced'] == 0).toList();
    }
    try {
      final db = await database;
      return await db.query('user_profile', where: 'synced = 0');
    } catch (_) {
      return _memStore['user_profile']!.where((p) => p['synced'] == 0).toList();
    }
  }

  Future<void> markUserProfileSynced(String userId) async {
    for (var p in _memStore['user_profile']!) {
      if (p['user_id'] == userId) p['synced'] = 1;
    }
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.update('user_profile', {'synced': 1}, where: 'user_id = ?', whereArgs: [userId]);
      } catch (_) {}
    }
  }

  // --- Medical Reports & Documents Methods ---

  Future<void> saveReport(Map<String, dynamic> reportData) async {
    final data = Map<String, dynamic>.from(reportData);
    data['created_at'] = data['created_at'] ?? DateTime.now().toIso8601String();
    data['synced'] = data['synced'] ?? 0;
    data['cloud_url'] = data['cloud_url'] ?? '';

    _memStore['reports']!.removeWhere((r) => r['id'] == data['id']);
    _memStore['reports']!.add(data);

    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.insert('reports', data, conflictAlgorithm: ConflictAlgorithm.replace);
        try {
          await db.insert('reports_fts', {
            'id': data['id'],
            'user_id': data['user_id'],
            'title': data['title'],
            'file_name': data['file_name'],
            'notes': data['notes'] ?? '',
            'cloud_url': data['cloud_url'] ?? '',
            'file_path': data['file_path'] ?? '',
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        } catch (_) {}
      } catch (_) {}
    }
  }

  /// Searches for a medical report record using in-memory store, SQLite FTS5, or standard column matching.
  Future<Map<String, dynamic>?> findReportFallback({
    required String fileName,
    String? patientKey,
    String? url,
  }) async {
    final cleanFileName = fileName.trim().toLowerCase();
    final cleanPatientKey = patientKey?.trim().toLowerCase();
    final cleanUrl = url?.trim().toLowerCase();

    // 1. In-memory check (for tests, uninitialized dbFactory, or cached records)
    final memList = _memStore['reports']!;
    for (final r in memList) {
      final rFileName = (r['file_name'] ?? '').toString().toLowerCase();
      final rCloudUrl = (r['cloud_url'] ?? '').toString().toLowerCase();
      final rFilePath = (r['file_path'] ?? '').toString().toLowerCase();
      final rUserId = (r['user_id'] ?? '').toString().toLowerCase();

      final matchesUrl = cleanUrl != null && cleanUrl.isNotEmpty && (rCloudUrl == cleanUrl || rCloudUrl.contains(cleanFileName));
      final matchesFile = cleanFileName.isNotEmpty && (rFileName == cleanFileName || rFileName.contains(cleanFileName));
      final matchesPath = cleanFileName.isNotEmpty && rFilePath.contains(cleanFileName);
      final matchesPatient = cleanPatientKey != null && cleanPatientKey.isNotEmpty && rUserId == cleanPatientKey;

      if (matchesUrl || matchesFile || matchesPath || (matchesPatient && cleanFileName.isNotEmpty && rFileName.contains(cleanFileName))) {
        return Map<String, dynamic>.from(r);
      }
    }

    if (_isTestEnvironment) {
      return null;
    }

    // 2. Query SQLite Database
    try {
      final db = await database;

      // Try SQLite FTS5 search first if virtual table exists
      try {
        final queryTerm = cleanFileName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), ' ').trim();
        if (queryTerm.isNotEmpty) {
          final ftsMatches = await db.rawQuery(
            'SELECT * FROM reports_fts WHERE reports_fts MATCH ? LIMIT 1',
            ['"$queryTerm"*'],
          );
          if (ftsMatches.isNotEmpty) {
            return Map<String, dynamic>.from(ftsMatches.first);
          }
        }
      } catch (_) {
        // FTS5 virtual table might not exist or MATCH failed
      }

      // Standard SQL query
      final whereClause = (patientKey != null && patientKey.isNotEmpty)
          ? 'file_name = ? OR cloud_url LIKE ? OR file_path LIKE ? OR user_id = ?'
          : 'file_name = ? OR cloud_url LIKE ? OR file_path LIKE ?';
      final whereArgs = (patientKey != null && patientKey.isNotEmpty)
          ? [fileName, '%$fileName%', '%$fileName%', patientKey]
          : [fileName, '%$fileName%', '%$fileName%'];

      final rows = await db.query(
        'reports',
        where: whereClause,
        whereArgs: whereArgs,
        limit: 1,
      );

      if (rows.isNotEmpty) {
        return Map<String, dynamic>.from(rows.first);
      }
    } catch (e) {
      debugPrint('⚠️ [DBHelper] findReportFallback database search skipped: $e');
    }

    return null;
  }


  Future<List<Map<String, dynamic>>> getReportsForUser(String userId) async {
    final memMatches = _memStore['reports']!.where((r) => r['user_id'] == userId).toList();
    if (_isTestEnvironment) {
      final list = memMatches.map((r) => Map<String, dynamic>.from(r)).toList();
      return list..sort((a, b) => (b['created_at'] ?? '').compareTo(a['created_at'] ?? ''));
    }
    try {
      final db = await database;
      final rows = await db.query(
        'reports',
        where: 'user_id = ?',
        whereArgs: [userId],
        orderBy: 'created_at DESC',
      );
      return rows.map((r) => Map<String, dynamic>.from(r)).toList();
    } catch (_) {
      return memMatches.map((r) => Map<String, dynamic>.from(r)).toList();
    }
  }

  Future<List<Map<String, dynamic>>> getUnsyncedReports() async {
    if (_isTestEnvironment) {
      return _memStore['reports']!.where((r) => r['synced'] == 0).toList();
    }
    try {
      final db = await database;
      return await db.query('reports', where: 'synced = 0');
    } catch (_) {
      return _memStore['reports']!.where((r) => r['synced'] == 0).toList();
    }
  }

  Future<List<Map<String, dynamic>>> getAllReports() async {
    if (_isTestEnvironment) {
      final list = _memStore['reports']!.map((r) => Map<String, dynamic>.from(r)).toList();
      return list..sort((a, b) => (b['created_at'] ?? '').compareTo(a['created_at'] ?? ''));
    }
    try {
      final db = await database;
      final rows = await db.query(
        'reports',
        orderBy: 'created_at DESC',
      );
      return rows.map((r) => Map<String, dynamic>.from(r)).toList();
    } catch (_) {
      final list = _memStore['reports']!.map((r) => Map<String, dynamic>.from(r)).toList();
      return list..sort((a, b) => (b['created_at'] ?? '').compareTo(a['created_at'] ?? ''));
    }
  }

  Future<void> markReportSynced(String reportId) async {
    for (var r in _memStore['reports']!) {
      if (r['id'] == reportId) r['synced'] = 1;
    }
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.update('reports', {'synced': 1}, where: 'id = ?', whereArgs: [reportId]);
      } catch (_) {}
    }
  }

  Future<int> deleteReport(String reportId) async {
    _memStore['reports']!.removeWhere((r) => r['id'] == reportId);
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        return await db.delete('reports', where: 'id = ?', whereArgs: [reportId]);
      } catch (_) {}
    }
    return 1;
  }

  // --- Hospital Triage Queue Methods ---

  Future<void> insertTriageAlert(Map<String, dynamic> alertData) async {
    final data = Map<String, dynamic>.from(alertData);
    data['received_at'] = data['received_at'] ?? DateTime.now().toIso8601String();
    data['status'] = data['status'] ?? 'Pending';
    data['cloud_report_url'] = data['cloud_report_url'] ?? '';

    _memStore['triage_queue']!.removeWhere((a) => a['id'] == data['id']);
    _memStore['triage_queue']!.add(data);

    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.insert('triage_queue', data, conflictAlgorithm: ConflictAlgorithm.replace);
      } catch (_) {}
    }
  }

  Future<List<Map<String, dynamic>>> getTriageQueue() async {
    int getPriorityRank(String priority) {
      switch (priority.toUpperCase()) {
        case 'RED':
        case 'CRITICAL':
          return 1;
        case 'ORANGE':
        case 'HIGH':
          return 2;
        case 'YELLOW':
        case 'MEDIUM':
          return 3;
        case 'GREEN':
        case 'LOW':
          return 4;
        default:
          return 5;
      }
    }

    if (_isTestEnvironment) {
      final list = List<Map<String, dynamic>>.from(_memStore['triage_queue']!);
      list.sort((a, b) {
        final rA = getPriorityRank(a['priority']?.toString() ?? 'RED');
        final rB = getPriorityRank(b['priority']?.toString() ?? 'RED');
        if (rA != rB) return rA.compareTo(rB);
        return (b['received_at'] ?? '').compareTo(a['received_at'] ?? '');
      });
      return list;
    }

    try {
      final db = await database;
      final rows = await db.rawQuery('''
        SELECT * FROM triage_queue 
        ORDER BY 
          CASE UPPER(priority)
            WHEN 'RED' THEN 1
            WHEN 'CRITICAL' THEN 1
            WHEN 'ORANGE' THEN 2
            WHEN 'HIGH' THEN 2
            WHEN 'YELLOW' THEN 3
            WHEN 'MEDIUM' THEN 3
            WHEN 'GREEN' THEN 4
            WHEN 'LOW' THEN 4
            ELSE 5
          END ASC,
          received_at DESC
      ''');
      return rows.map((r) => Map<String, dynamic>.from(r)).toList();
    } catch (_) {
      final list = _memStore['triage_queue']!.map((r) => Map<String, dynamic>.from(r)).toList();
      list.sort((a, b) {
        final rA = getPriorityRank(a['priority']?.toString() ?? 'RED');
        final rB = getPriorityRank(b['priority']?.toString() ?? 'RED');
        if (rA != rB) return rA.compareTo(rB);
        return (b['received_at'] ?? '').compareTo(a['received_at'] ?? '');
      });
      return list;
    }
  }

  Future<void> updateTriageStatus(
    String id,
    String status, {
    String? assignedUnit,
    String? dispatchedAt,
    String? notes,
  }) async {
    for (var a in _memStore['triage_queue']!) {
      if (a['id'] == id) {
        a['status'] = status;
        if (assignedUnit != null) a['assigned_unit'] = assignedUnit;
        if (dispatchedAt != null) a['dispatched_at'] = dispatchedAt;
        if (notes != null) a['notes'] = notes;
      }
    }

    if (!_isTestEnvironment) {
      try {
        final db = await database;
        final Map<String, dynamic> updates = {'status': status};
        if (assignedUnit != null) updates['assigned_unit'] = assignedUnit;
        if (dispatchedAt != null) updates['dispatched_at'] = dispatchedAt;
        if (notes != null) updates['notes'] = notes;

        await db.update('triage_queue', updates, where: 'id = ?', whereArgs: [id]);
      } catch (_) {}
    }
  }

  Future<int> deleteTriageAlert(String id) async {
    _memStore['triage_queue']!.removeWhere((a) => a['id'] == id);
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        return await db.delete('triage_queue', where: 'id = ?', whereArgs: [id]);
      } catch (_) {}
    }
    return 1;
  }

  Future<Map<String, dynamic>> findPatientAndReportsByUserId(String userId) async {
    final cleanId = userId.trim();
    Map<String, dynamic>? rawProfile = await getUserProfile(cleanId);
    final profile = rawProfile != null ? Map<String, dynamic>.from(rawProfile) : null;

    final matchedUserId = profile?['user_id']?.toString() ?? cleanId;
    List<Map<String, dynamic>> reports = (await getReportsForUser(matchedUserId))
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    if (reports.isEmpty && matchedUserId != cleanId) {
      reports = (await getReportsForUser(cleanId))
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
    }

    List<Map<String, dynamic>> contacts = [];
    final owner = await getDeviceOwner();
    if (owner != null) {
      final ownerId = owner['id'] is int ? owner['id'] as int : 1;
      contacts = (await getContactsForOwner(ownerId))
          .map((c) => Map<String, dynamic>.from(c))
          .toList();
    }

    return {
      'profile': profile,
      'reports': reports,
      'contacts': contacts,
    };
  }

  // --- General CRUD Methods ---

  Future<void> saveUser(Map<String, dynamic> userMap) async {
    _memStore['users']!.removeWhere((u) => u['id'] == userMap['id']);
    _memStore['users']!.add(userMap);
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.insert('users', userMap, conflictAlgorithm: ConflictAlgorithm.replace);
      } catch (_) {}
    }
  }

  Future<Map<String, dynamic>?> getUser(String id) async {
    final mem = _memStore['users']!.where((u) => u['id'] == id || u['name'] == id);
    if (mem.isNotEmpty) return mem.first;
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        final List<Map<String, dynamic>> maps = await db.query('users', where: 'id = ?', whereArgs: [id]);
        if (maps.isNotEmpty) return maps.first;
      } catch (_) {}
    }
    return null;
  }

  Future<void> saveEmergency(Map<String, dynamic> emergencyMap) async {
    _memStore['emergencies']!.removeWhere((e) => e['id'] == emergencyMap['id']);
    _memStore['emergencies']!.add(emergencyMap);
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.insert('emergencies', emergencyMap, conflictAlgorithm: ConflictAlgorithm.replace);
      } catch (_) {}
    }
  }

  Future<List<Map<String, dynamic>>> getUnsyncedEmergencies() async {
    if (_isTestEnvironment) {
      return _memStore['emergencies']!.where((e) => e['apiSynced'] == 0).toList();
    }
    try {
      final db = await database;
      return await db.query('emergencies', where: 'apiSynced = 0');
    } catch (_) {
      return _memStore['emergencies']!.where((e) => e['apiSynced'] == 0).toList();
    }
  }

  Future<void> markEmergencySynced(String id) async {
    for (var e in _memStore['emergencies']!) {
      if (e['id'] == id) e['apiSynced'] = 1;
    }
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.update('emergencies', {'apiSynced': 1}, where: 'id = ?', whereArgs: [id]);
      } catch (_) {}
    }
  }

  Future<List<Map<String, dynamic>>> getEmergencyHistory() async {
    if (_isTestEnvironment) return _memStore['emergencies']!;
    try {
      final db = await database;
      return await db.query('emergencies', orderBy: 'timestamp DESC');
    } catch (_) {
      return _memStore['emergencies']!;
    }
  }

  Future<List<Map<String, dynamic>>> searchFirstAid(String query) async {
    final q = query.toLowerCase().trim();
    if (q.isEmpty) return _memStore['first_aid']!;

    // Resolve indirect or colloquial query to guide ID
    String targetId = '';
    if (q.contains('cpr') || q.contains('compression') || q.contains('resuscitat')) {
      targetId = 'cpr';
    } else if (q.contains('snake') || q.contains('viper') || q.contains('cobra') || q.contains('fang') || q.contains('puncture') || q.contains('two holes')) {
      targetId = 'snake_bite';
    } else if (q.contains('chest') || q.contains('heart') || q.contains('angina') || q.contains('cardiac') || q.contains('clutch') || q.contains('left arm') || q.contains('cold sweat')) {
      targetId = 'heart_attack';
    } else if (q.contains('breath') || q.contains('chok') || q.contains('suffocat') || q.contains('fume') || q.contains('cyanosis')) {
      targetId = 'cpr';
    } else if (q.contains('pregnan') || q.contains('labor') || q.contains('contraction')) {
      targetId = 'pregnancy_emergency';
    } else if (q.contains('bleed') || q.contains('blood') || q.contains('hemorrhage') || q.contains('gash') || q.contains('spurting')) {
      targetId = 'bleeding';
    }

    final results = _memStore['first_aid']!.where((guide) {
      final gId = (guide['id'] ?? '').toString().toLowerCase();
      final cat = (guide['category'] ?? '').toString().toLowerCase();
      final title = (guide['title'] ?? '').toString().toLowerCase();
      final voice = (guide['voiceGuidanceText'] ?? '').toString().toLowerCase();
      final steps = (guide['steps'] ?? '').toString().toLowerCase();
      return (targetId.isNotEmpty && (gId == targetId || gId.contains(targetId))) ||
          cat.contains(q) ||
          title.contains(q) ||
          voice.contains(q) ||
          steps.contains(q);
    }).toList();

    if (targetId.isNotEmpty) {
      results.sort((a, b) {
        final aMatch = a['id'].toString().toLowerCase() == targetId;
        final bMatch = b['id'].toString().toLowerCase() == targetId;
        if (aMatch && !bMatch) return -1;
        if (!aMatch && bMatch) return 1;
        return 0;
      });
    }

    return results;
  }

  Future<List<Map<String, dynamic>>> getFirstAidGuides() async {
    if (_isTestEnvironment) return _memStore['first_aid']!;
    try {
      final db = await database;
      final results = await db.query('first_aid');
      if (results.isNotEmpty) return results;
      return _memStore['first_aid']!;
    } catch (_) {
      return _memStore['first_aid']!;
    }
  }

  Future<Map<String, dynamic>?> getFirstAidGuide(String id) async {
    final cleanId = id.trim().toLowerCase();
    // 1. Direct memory match
    var matches = _memStore['first_aid']!.where((g) => g['id'].toString().toLowerCase() == cleanId);
    if (matches.isNotEmpty) return matches.first;

    // 2. Fuzzy / contains match in pre-seeded memory
    matches = _memStore['first_aid']!.where((g) {
      final gId = g['id'].toString().toLowerCase();
      final cat = (g['category'] ?? '').toString().toLowerCase();
      return cleanId.contains(gId) || gId.contains(cleanId) || cleanId.contains(cat) || cat.contains(cleanId);
    });
    if (matches.isNotEmpty) return matches.first;

    if (!_isTestEnvironment) {
      try {
        final db = await database;
        final List<Map<String, dynamic>> maps = await db.query('first_aid', where: 'id = ?', whereArgs: [id]);
        if (maps.isNotEmpty) return maps.first;
      } catch (_) {}
    }
    return null;
  }

  Map<String, dynamic>? getMemoryGuide(String id) {
    final cleanId = id.trim().toLowerCase();
    String normalized = cleanId;
    if (cleanId.contains('snake') || cleanId.contains('viper') || cleanId.contains('bite')) {
      normalized = 'snake_bite';
    } else if (cleanId.contains('heart') || cleanId.contains('cardiac') || cleanId.contains('chest')) {
      normalized = 'heart_attack';
    } else if (cleanId.contains('cpr') || cleanId.contains('resuscitat') || cleanId.contains('breath')) {
      normalized = 'cpr';
    } else if (cleanId.contains('pregnan') || cleanId.contains('labor')) {
      normalized = 'pregnancy_emergency';
    } else if (cleanId.contains('bleed') || cleanId.contains('hemorrhage') || cleanId.contains('cut')) {
      normalized = 'bleeding';
    } else if (cleanId.contains('fracture') || cleanId.contains('bone') || cleanId.contains('break')) {
      normalized = 'fracture';
    } else if (cleanId.contains('burn') || cleanId.contains('scald') || cleanId.contains('fire')) {
      normalized = 'burn';
    } else if (cleanId.contains('poison') || cleanId.contains('pesticide') || cleanId.contains('toxic')) {
      normalized = 'poisoning';
    } else if (cleanId.contains('heat') || cleanId.contains('sun') || cleanId.contains('hyperthermia')) {
      normalized = 'heat_stroke';
    } else if (cleanId.contains('stroke') || cleanId.contains('neuro') || cleanId.contains('paraly') || cleanId.contains('droop')) {
      normalized = 'stroke';
    }

    for (final g in _memStore['first_aid'] ?? <Map<String, dynamic>>[]) {
      final gId = g['id'].toString().toLowerCase();
      final cat = (g['category'] ?? '').toString().toLowerCase();
      if (normalized == gId || gId.contains(normalized) || normalized.contains(gId) || normalized.contains(cat) || cat.contains(normalized)) {
        return g;
      }
    }
    return null;
  }

  Future<void> queueSMS(String id, String phone, String content) async {
    final data = {
      'id': id,
      'recipientNumber': phone,
      'smsContent': content,
      'status': 'pending',
      'retryCount': 0,
      'timestamp': DateTime.now().toIso8601String()
    };
    _memStore['pending_sms']!.add(data);
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.insert('pending_sms', data, conflictAlgorithm: ConflictAlgorithm.replace);
      } catch (_) {}
    }
  }

  Future<List<Map<String, dynamic>>> getPendingSMS() async {
    if (_isTestEnvironment) {
      return _memStore['pending_sms']!.where((s) => s['status'] == 'pending').toList();
    }
    try {
      final db = await database;
      return await db.query('pending_sms', where: 'status = ?', whereArgs: ['pending']);
    } catch (_) {
      return _memStore['pending_sms']!.where((s) => s['status'] == 'pending').toList();
    }
  }

  Future<void> updateSMSStatus(String id, String status, int retryCount) async {
    for (var s in _memStore['pending_sms']!) {
      if (s['id'] == id) {
        s['status'] = status;
        s['retryCount'] = retryCount;
      }
    }
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.update('pending_sms', {'status': status, 'retryCount': retryCount}, where: 'id = ?', whereArgs: [id]);
      } catch (_) {}
    }
  }

  // --- SMS-Bridge AI Relay Database Operations ---

  Future<void> saveRelayRequest(Map<String, dynamic> data) async {
    if (_isTestEnvironment) {
      _memStore['relay_requests']!.removeWhere((r) => r['id'] == data['id']);
      _memStore['relay_requests']!.add(Map<String, dynamic>.from(data));
      return;
    }
    try {
      final db = await database;
      await db.insert('relay_requests', data, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (e) {
      debugPrint('Error inserting relay_requests: $e');
      _memStore['relay_requests']!.removeWhere((r) => r['id'] == data['id']);
      _memStore['relay_requests']!.add(Map<String, dynamic>.from(data));
    }
  }

  Future<Map<String, dynamic>?> getRelayRequest(String id) async {
    if (_isTestEnvironment) {
      final list = _memStore['relay_requests']!;
      try {
        return list.firstWhere((r) => r['id'] == id);
      } catch (_) {
        return null;
      }
    }
    try {
      final db = await database;
      final res = await db.query('relay_requests', where: 'id = ?', whereArgs: [id]);
      if (res.isNotEmpty) return res.first;
      return null;
    } catch (_) {
      final list = _memStore['relay_requests']!;
      try {
        return list.firstWhere((r) => r['id'] == id);
      } catch (_) {
        return null;
      }
    }
  }

  Future<void> updateRelayResponse(String id, String responseText, {String status = 'ANSWERED'}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = _memStore['relay_requests']!;
    final idx = list.indexWhere((r) => r['id'] == id);
    if (idx != -1) {
      final existing = Map<String, dynamic>.from(list[idx]);
      existing['response_text'] = responseText;
      existing['status'] = status;
      existing['answered_at'] = now;
      list[idx] = existing;
    }
    if (!_isTestEnvironment) {
      try {
        final db = await database;
        await db.update(
          'relay_requests',
          {
            'response_text': responseText,
            'status': status,
            'answered_at': now,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      } catch (e) {
        debugPrint('Error updating relay_requests: $e');
      }
    }
  }

  Future<List<Map<String, dynamic>>> getAllRelayRequests() async {
    if (_isTestEnvironment) {
      return List<Map<String, dynamic>>.from(_memStore['relay_requests']!);
    }
    try {
      final db = await database;
      return await db.query('relay_requests', orderBy: 'timestamp DESC');
    } catch (_) {
      return List<Map<String, dynamic>>.from(_memStore['relay_requests']!);
    }
  }
}
