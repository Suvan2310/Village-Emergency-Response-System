import 'package:sqflite/sqflite.dart';
import 'db_helper.dart';

export 'db_helper.dart';

/// SQLite Database Helper for Emergency Network Contact Persistence.
/// Manages the local `emergency_contacts` table, providing direct SQL insert,
/// retrieval, deletion, and primary responder resolution.
class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  DatabaseHelper._internal();

  /// Exposes the underlying SQLite database instance
  Future<Database> get database => DBHelper.instance.database;

  /// Binds the user's selection from the real-time Places list
  /// to perform a genuine SQL INSERT statement into the local `emergency_contacts` database table.
  Future<int> insertEmergencyContact(Map<String, dynamic> contact) async {
    return await DBHelper.instance.insertEmergencyContact(contact);
  }

  /// Queries all saved emergency contacts from the local `emergency_contacts` table
  Future<List<Map<String, dynamic>>> getEmergencyContacts({int? ownerId}) async {
    return await DBHelper.instance.getEmergencyContacts(ownerId: ownerId);
  }

  /// Removes an emergency contact by ID from the local database
  Future<int> deleteEmergencyContact(int id) async {
    return await DBHelper.instance.deleteEmergencyContact(id);
  }

  /// Retrieves the selected primary hospital phone number for SOS cellular dispatch
  Future<Map<String, dynamic>?> getPrimaryEmergencyHospital() async {
    return await DBHelper.instance.getPrimaryEmergencyHospital();
  }

  /// Resolves the destination phone number for an emergency dispatch
  Future<String> resolveDispatchPhoneNumber({String? fallbackPhone}) async {
    final hospital = await getPrimaryEmergencyHospital();
    if (hospital != null) {
      final phone = hospital['phone']?.toString() ?? hospital['contact_phone']?.toString();
      if (phone != null && phone.trim().isNotEmpty) {
        return phone.trim();
      }
    }
    return fallbackPhone ?? '+919842012345';
  }

  /// Clears in-memory store and SQLite owner records (primarily for testing and reset)
  Future<void> clearDeviceOwner() async {
    await DBHelper.instance.clearDeviceOwner();
  }
}
