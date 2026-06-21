// test/mocks/firebase_mocks.dart
// Mock classes for Firebase testing

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mocktail/mocktail.dart';

// Mock Firebase Auth
class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockUser extends Mock implements User {
  @override
  String get uid => 'test-user-123';

  @override
  String? get phoneNumber => '+919876543210';

  @override
  String? get email => 'test@example.com';

  @override
  String? get displayName => 'Test User';
}

class MockUserCredential extends Mock implements UserCredential {
  @override
  User? get user => MockUser();
}

// Mock Firestore
class MockFirebaseFirestore extends Mock implements FirebaseFirestore {}

class MockCollectionReference extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class MockDocumentReference extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

class MockQuery extends Mock implements Query<Map<String, dynamic>> {}

class MockQuerySnapshot extends Mock
    implements QuerySnapshot<Map<String, dynamic>> {
  final List<MockQueryDocumentSnapshot> _docs;

  MockQueryDocumentSnapshot? _docToReturn;

  MockQuerySnapshot(this._docs);

  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => _docs;

  @override
  int get size => _docs.length;

  @override
  bool get isEmpty => _docs.isEmpty;

  void setDocument(MockQueryDocumentSnapshot doc) {
    _docToReturn = doc;
  }
}

class MockQueryDocumentSnapshot extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  final String _id;
  final Map<String, dynamic> _data;

  MockQueryDocumentSnapshot(this._id, this._data);

  @override
  String get id => _id;

  @override
  Map<String, dynamic> data() => _data;

  @override
  bool get exists => true;
}

class MockDocumentSnapshot extends Mock
    implements DocumentSnapshot<Map<String, dynamic>> {
  final String _id;
  final Map<String, dynamic>? _data;
  final bool _exists;

  MockDocumentSnapshot(this._id, this._data, {bool exists = true})
    : _exists = exists;

  @override
  String get id => _id;

  @override
  Map<String, dynamic>? data() => _data;

  @override
  bool get exists => _exists;

  @override
  dynamic operator [](Object field) => _data?[field];
}

// Test data builders
class TestDataBuilders {
  static Map<String, dynamic> createBloodRequest({
    String id = 'test-donation-123',
    String verificationStatus = 'pending',
    int trustScore = 50,
    String bloodType = 'O+',
    String urgency = 'critical',
    String hospitalName = 'Test Hospital',
    int unitsNeeded = 2,
    String userId = 'test-user-123',
    DateTime? createdAt,
    String? hospitalContact,
    String? hospitalAddress,
    String? proofUrl,
  }) {
    return {
      'id': id,
      'donationId': id,
      'category': 'blood',
      'verification_status': verificationStatus,
      'trust_score': trustScore,
      'blood_type': bloodType,
      'urgency': urgency,
      'hospital_name': hospitalName,
      'units_needed': unitsNeeded,
      'donorId': userId,
      'userId': userId,
      'created_at': createdAt ?? DateTime.now(),
      'status': 'active',
      'hospital_contact': hospitalContact ?? '+919876543210',
      'hospital_address': hospitalAddress ?? 'Test Address',
      'proof_document': proofUrl ?? 'https://example.com/proof.jpg',
      'title': 'Urgent: $bloodType Blood Needed',
      'description': 'Test blood request description',
      'location': {'_latitude': 17.385044, '_longitude': 78.486671},
      'address': 'Test Location',
    };
  }

  static Map<String, dynamic> createUser({
    String uid = 'test-user-123',
    String phone = '+919876543210',
    int trustScore = 50,
    String bloodGroup = 'O+',
    String name = 'Test User',
  }) {
    return {
      'uid': uid,
      'phone': phone,
      'trust_score': trustScore,
      'bloodGroup': bloodGroup,
      'name': name,
      'karma_points': 0,
      'total_donations': 0,
      'total_received': 0,
      'created_at': Timestamp.now(),
    };
  }

  static Map<String, dynamic> createAdmin({
    String uid = 'admin-user-123',
    String email = 'admin@givelocally.test',
    String role = 'super_admin',
  }) {
    return {
      'uid': uid,
      'email': email,
      'role': role,
      'permissions': ['approve_blood', 'resolve_disputes', 'ban_users'],
      'created_at': Timestamp.now(),
    };
  }
}
