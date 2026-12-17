import 'package:cloud_firestore/cloud_firestore.dart';

class FirebaseService {
  static final FirebaseService instance = FirebaseService._internal();
  FirebaseService._internal();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Retrieve user profile from Cloud Firestore
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    try {
      final doc = await _db.collection('users').doc(uid).get();
      if (doc.exists) {
        return doc.data();
      }
    } catch (e) {
      print('Error fetching user profile from Firestore: $e');
    }
    return null;
  }

  // Save or update user profile in Cloud Firestore
  Future<bool> saveUserProfile(String uid, Map<String, dynamic> data) async {
    try {
      await _db.collection('users').doc(uid).set(data, SetOptions(merge: true));
      return true;
    } catch (e) {
      print('Error saving user profile to Firestore: $e');
      return false;
    }
  }

  // Save emergency case directly to Firestore
  Future<bool> saveEmergencyCase(Map<String, dynamic> data) async {
    try {
      final id = data['id'] ?? DateTime.now().millisecondsSinceEpoch.toString();
      await _db.collection('emergencies').doc(id).set(data);
      return true;
    } catch (e) {
      print('Error saving emergency case to Firestore: $e');
      return false;
    }
  }
}
