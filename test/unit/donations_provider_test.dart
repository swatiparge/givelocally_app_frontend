// test/unit/donations_provider_test.dart
// Unit tests for donations_provider.dart verification status filtering

import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mocktail/mocktail.dart';

import 'package:givelocally_app/providers/donations_provider.dart';
import '../mocks/firebase_mocks.dart';

void main() {
  late MockFirebaseFirestore mockFirestore;

  setUp(() {
    mockFirestore = MockFirebaseFirestore();

    // Register fallback values
    registerFallbackValue(MockCollectionReference());
    registerFallbackValue(MockQuery());
    registerFallbackValue(MockQuerySnapshot([]));
  });

  group('bloodRequestsStreamProvider', () {
    test(
      'should filter blood requests by verification_status=approved',
      () async {
        // Arrange
        final approvedRequests = [
          MockQueryDocumentSnapshot(
            'donation-1',
            TestDataBuilders.createBloodRequest(verificationStatus: 'approved'),
          ),
          MockQueryDocumentSnapshot(
            'donation-2',
            TestDataBuilders.createBloodRequest(
              id: 'donation-2',
              verificationStatus: 'approved',
            ),
          ),
        ];

        final mockQuerySnapshot = MockQuerySnapshot(approvedRequests);

        final mockCollection = MockCollectionReference();
        when(
          () => mockFirestore.collection('donations'),
        ).thenReturn(mockCollection);
        when(
          () => mockCollection.where('category', isEqualTo: 'blood'),
        ).thenReturn(mockCollection);
        when(
          () => mockCollection.where('status', isEqualTo: 'active'),
        ).thenReturn(mockCollection);
        when(
          () => mockCollection.where(
            'verification_status',
            isEqualTo: 'approved',
          ),
        ).thenReturn(mockCollection);
        when(
          () => mockCollection.orderBy('created_at', descending: true),
        ).thenReturn(mockCollection);
        when(() => mockCollection.limit(10)).thenReturn(mockCollection);
        when(
          () => mockCollection.snapshots(),
        ).thenAnswer((_) => Stream.value(mockQuerySnapshot));

        final container = ProviderContainer(
          overrides: [firestoreProvider.overrideWith((ref) => mockFirestore)],
        );

        // Act - Listen to the stream
        final asyncValue = container.read(
          bloodRequestsStreamProvider((lat: 17.385, lng: 78.486)),
        );

        // Wait for the async value to complete
        final completer = Completer<QuerySnapshot>();
        asyncValue.whenData((snapshot) {
          if (!completer.isCompleted) {
            completer.complete(snapshot);
          }
        });

        final snapshot = await completer.future;

        // Assert
        expect(snapshot.docs.length, 2);
        final hasOnlyApproved = snapshot.docs.every(
          (doc) =>
              (doc.data() as Map<String, dynamic>)['verification_status'] ==
              'approved',
        );
        expect(hasOnlyApproved, true);
      },
    );

    test('should have correct query parameters', () {
      // Arrange
      final mockCollection = MockCollectionReference();
      when(
        () => mockFirestore.collection('donations'),
      ).thenReturn(mockCollection);
      when(
        () => mockCollection.where('category', isEqualTo: 'blood'),
      ).thenReturn(mockCollection);
      when(
        () => mockCollection.where('status', isEqualTo: 'active'),
      ).thenReturn(mockCollection);
      when(
        () =>
            mockCollection.where('verification_status', isEqualTo: 'approved'),
      ).thenReturn(mockCollection);
      when(
        () => mockCollection.orderBy('created_at', descending: true),
      ).thenReturn(mockCollection);
      when(() => mockCollection.limit(10)).thenReturn(mockCollection);
      when(() => mockCollection.snapshots()).thenAnswer((_) => Stream.empty());

      final container = ProviderContainer(
        overrides: [firestoreProvider.overrideWith((ref) => mockFirestore)],
      );

      // Act
      container.read(bloodRequestsStreamProvider((lat: 17.385, lng: 78.486)));

      // Assert - Verify query chain was called
      verify(() => mockFirestore.collection('donations')).called(1);
      verify(
        () => mockCollection.where('category', isEqualTo: 'blood'),
      ).called(1);
      verify(
        () => mockCollection.where('status', isEqualTo: 'active'),
      ).called(1);
      verify(
        () =>
            mockCollection.where('verification_status', isEqualTo: 'approved'),
      ).called(1);
      verify(() => mockCollection.limit(10)).called(1);
    });
  });

  group('adminPendingBloodRequestsProvider', () {
    test('should only return pending blood requests for admin', () async {
      // Arrange
      final pendingRequests = [
        MockQueryDocumentSnapshot(
          'donation-1',
          TestDataBuilders.createBloodRequest(
            verificationStatus: 'pending',
            trustScore: 40,
          ),
        ),
        MockQueryDocumentSnapshot(
          'donation-2',
          TestDataBuilders.createBloodRequest(
            id: 'donation-2',
            verificationStatus: 'pending',
            trustScore: 30,
          ),
        ),
      ];

      final mockQuerySnapshot = MockQuerySnapshot(pendingRequests);

      final mockCollection = MockCollectionReference();
      when(
        () => mockFirestore.collection('donations'),
      ).thenReturn(mockCollection);
      when(
        () => mockCollection.where('category', isEqualTo: 'blood'),
      ).thenReturn(mockCollection);
      when(
        () => mockCollection.where('verification_status', isEqualTo: 'pending'),
      ).thenReturn(mockCollection);
      when(
        () => mockCollection.orderBy('created_at', descending: true),
      ).thenReturn(mockCollection);
      when(() => mockCollection.limit(20)).thenReturn(mockCollection);
      when(
        () => mockCollection.snapshots(),
      ).thenAnswer((_) => Stream.value(mockQuerySnapshot));

      final container = ProviderContainer(
        overrides: [firestoreProvider.overrideWith((ref) => mockFirestore)],
      );

      // Act
      final asyncValue = container.read(adminPendingBloodRequestsProvider);

      final completer = Completer<QuerySnapshot>();
      asyncValue.whenData((snapshot) {
        if (!completer.isCompleted) {
          completer.complete(snapshot);
        }
      });

      final snapshot = await completer.future;

      // Assert
      expect(snapshot.docs.length, 2);
      final hasOnlyPending = snapshot.docs.every(
        (doc) =>
            (doc.data() as Map<String, dynamic>)['verification_status'] ==
            'pending',
      );
      expect(hasOnlyPending, true);
    });

    test('should have correct query parameters for admin', () {
      // Arrange
      final mockCollection = MockCollectionReference();
      when(
        () => mockFirestore.collection('donations'),
      ).thenReturn(mockCollection);
      when(
        () => mockCollection.where('category', isEqualTo: 'blood'),
      ).thenReturn(mockCollection);
      when(
        () => mockCollection.where('verification_status', isEqualTo: 'pending'),
      ).thenReturn(mockCollection);
      when(
        () => mockCollection.orderBy('created_at', descending: true),
      ).thenReturn(mockCollection);
      when(() => mockCollection.limit(20)).thenReturn(mockCollection);
      when(() => mockCollection.snapshots()).thenAnswer((_) => Stream.empty());

      final container = ProviderContainer(
        overrides: [firestoreProvider.overrideWith((ref) => mockFirestore)],
      );

      // Act
      container.read(adminPendingBloodRequestsProvider);

      // Assert
      verify(() => mockFirestore.collection('donations')).called(1);
      verify(
        () => mockCollection.where('category', isEqualTo: 'blood'),
      ).called(1);
      verify(
        () => mockCollection.where('verification_status', isEqualTo: 'pending'),
      ).called(1);
      verify(() => mockCollection.limit(20)).called(1);
    });
  });

  group('firestoreProvider', () {
    test('should provide FirebaseFirestore instance', () {
      // Arrange
      final container = ProviderContainer(
        overrides: [firestoreProvider.overrideWith((ref) => mockFirestore)],
      );

      // Act
      final result = container.read(firestoreProvider);

      // Assert
      expect(result, equals(mockFirestore));
    });
  });

  group('QuerySnapshotExtension', () {
    test('should convert QuerySnapshot to donation list', () {
      // Arrange
      final docs = [
        MockQueryDocumentSnapshot('donation-1', {
          'title': 'Test Donation 1',
          'category': 'food',
          'status': 'active',
        }),
        MockQueryDocumentSnapshot('donation-2', {
          'title': 'Test Donation 2',
          'category': 'blood',
          'status': 'active',
          'verification_status': 'approved',
        }),
      ];

      final mockSnapshot = MockQuerySnapshot(docs);

      // Act
      final list = mockSnapshot.toDonationList();

      // Assert
      expect(list.length, 2);
      expect(list[0]['id'], 'donation-1');
      expect(list[0]['title'], 'Test Donation 1');
      expect(list[1]['id'], 'donation-2');
      expect(list[1]['title'], 'Test Donation 2');
    });

    test('should add id field to each document', () {
      // Arrange
      final docs = [
        MockQueryDocumentSnapshot('test-id-123', {'title': 'Test'}),
      ];

      final mockSnapshot = MockQuerySnapshot(docs);

      // Act
      final list = mockSnapshot.toDonationList();

      // Assert
      expect(list[0]['id'], 'test-id-123');
      expect(list[0].containsKey('id'), true);
    });
  });
}
