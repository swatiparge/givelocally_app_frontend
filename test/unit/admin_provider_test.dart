// test/unit/admin_provider_test.dart
// Unit tests for admin_provider.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mocktail/mocktail.dart';

import 'package:givelocally_app/providers/admin_provider.dart';
import '../mocks/firebase_mocks.dart';

void main() {
  late MockFirebaseAuth mockAuth;
  late MockFirebaseFirestore mockFirestore;
  late MockUser mockUser;

  setUp(() {
    mockAuth = MockFirebaseAuth();
    mockFirestore = MockFirebaseFirestore();
    mockUser = MockUser();

    // Register fallback values
    registerFallbackValue(MockCollectionReference());
    registerFallbackValue(MockDocumentReference());
    registerFallbackValue(MockQuerySnapshot([]));
  });

  group('AdminNotifier', () {
    test('should initialize with loading state', () {
      // Arrange
      final container = ProviderContainer();

      // Act
      final adminState = container.read(adminProvider);

      // Assert
      expect(adminState.isLoading, true);
      expect(adminState.isAdmin, false);
    });

    test('should detect admin when user exists in admins collection', () async {
      // Arrange
      final mockDocRef = MockDocumentReference();
      final mockDocSnapshot = MockDocumentSnapshot('test-user-123', {
        'email': 'admin@givelocally.test',
        'role': 'super_admin',
      }, exists: true);

      when(() => mockAuth.currentUser).thenReturn(mockUser);
      when(
        () => mockFirestore.collection('admins'),
      ).thenReturn(MockCollectionReference());
      when(
        () => mockFirestore.collection('admins').doc('test-user-123'),
      ).thenReturn(mockDocRef);
      when(() => mockDocRef.get()).thenAnswer((_) async => mockDocSnapshot);

      final container = ProviderContainer(
        overrides: [
          // Override providers if needed
        ],
      );

      // Act
      final adminNotifier = container.read(adminProvider.notifier);
      await Future.delayed(const Duration(milliseconds: 100));
      final adminState = container.read(adminProvider);

      // Assert
      expect(adminState.isAdmin, true);
      expect(adminState.isLoading, false);
    });

    test(
      'should not detect admin when user not in admins collection',
      () async {
        // Arrange
        final mockDocRef = MockDocumentReference();
        final mockDocSnapshot = MockDocumentSnapshot(
          'test-user-123',
          null,
          exists: false,
        );

        when(() => mockAuth.currentUser).thenReturn(mockUser);
        when(
          () => mockFirestore.collection('admins'),
        ).thenReturn(MockCollectionReference());
        when(
          () => mockFirestore.collection('admins').doc('test-user-123'),
        ).thenReturn(mockDocRef);
        when(() => mockDocRef.get()).thenAnswer((_) async => mockDocSnapshot);

        final container = ProviderContainer();

        // Act
        await Future.delayed(const Duration(milliseconds: 100));
        final adminState = container.read(adminProvider);

        // Assert
        expect(adminState.isAdmin, false);
        expect(adminState.isLoading, false);
      },
    );

    test('should handle null user', () async {
      // Arrange
      when(() => mockAuth.currentUser).thenReturn(null);

      final container = ProviderContainer();

      // Act
      await Future.delayed(const Duration(milliseconds: 100));
      final adminState = container.read(adminProvider);

      // Assert
      expect(adminState.isAdmin, false);
      expect(adminState.isLoading, false);
    });
  });

  group('isAdminProvider', () {
    test('should return true for admin user', () async {
      // Arrange
      final mockDocRef = MockDocumentReference();
      final mockDocSnapshot = MockDocumentSnapshot('test-user-123', {
        'email': 'admin@givelocally.test',
        'role': 'super_admin',
      }, exists: true);

      when(() => mockAuth.currentUser).thenReturn(mockUser);
      when(
        () => mockFirestore.collection('admins'),
      ).thenReturn(MockCollectionReference());
      when(
        () => mockFirestore.collection('admins').doc(any()),
      ).thenReturn(mockDocRef);
      when(() => mockDocRef.get()).thenAnswer((_) async => mockDocSnapshot);

      final container = ProviderContainer();

      // Act
      final isAdmin = await container.read(isAdminProvider.future);

      // Assert
      expect(isAdmin, true);
    });

    test('should return false for non-admin user', () async {
      // Arrange
      final mockDocRef = MockDocumentReference();
      final mockDocSnapshot = MockDocumentSnapshot(
        'test-user-123',
        null,
        exists: false,
      );

      when(() => mockAuth.currentUser).thenReturn(mockUser);
      when(
        () => mockFirestore.collection('admins'),
      ).thenReturn(MockCollectionReference());
      when(
        () => mockFirestore.collection('admins').doc(any()),
      ).thenReturn(mockDocRef);
      when(() => mockDocRef.get()).thenAnswer((_) async => mockDocSnapshot);

      final container = ProviderContainer();

      // Act
      final isAdmin = await container.read(isAdminProvider.future);

      // Assert
      expect(isAdmin, false);
    });

    test('should return false when user is null', () async {
      // Arrange
      when(() => mockAuth.currentUser).thenReturn(null);

      final container = ProviderContainer();

      // Act
      final isAdmin = await container.read(isAdminProvider.future);

      // Assert
      expect(isAdmin, false);
    });
  });

  group('pendingBloodRequestsCountProvider', () {
    test('should return correct count of pending requests', () async {
      // Arrange
      final mockQuerySnapshot = MockQuerySnapshot([
        MockQueryDocumentSnapshot(
          'donation-1',
          TestDataBuilders.createBloodRequest(),
        ),
        MockQueryDocumentSnapshot(
          'donation-2',
          TestDataBuilders.createBloodRequest(id: 'donation-2'),
        ),
        MockQueryDocumentSnapshot(
          'donation-3',
          TestDataBuilders.createBloodRequest(id: 'donation-3'),
        ),
      ]);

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
        () => mockCollection.snapshots(),
      ).thenAnswer((_) => Stream.value(mockQuerySnapshot));

      final container = ProviderContainer();

      // Act
      final count = await container.read(
        pendingBloodRequestsCountProvider.future,
      );

      // Assert
      expect(count, 3);
    });

    test('should return 0 when no pending requests', () async {
      // Arrange
      final mockQuerySnapshot = MockQuerySnapshot([]);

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
        () => mockCollection.snapshots(),
      ).thenAnswer((_) => Stream.value(mockQuerySnapshot));

      final container = ProviderContainer();

      // Act
      final count = await container.read(
        pendingBloodRequestsCountProvider.future,
      );

      // Assert
      expect(count, 0);
    });
  });

  group('AdminState', () {
    test('should create default state', () {
      // Arrange & Act
      final state = AdminState();

      // Assert
      expect(state.isAdmin, false);
      expect(state.isLoading, true);
      expect(state.pendingCount, 0);
      expect(state.approvedToday, 0);
      expect(state.rejectedToday, 0);
      expect(state.error, isNull);
    });

    test('should copy with new values', () {
      // Arrange
      final state = AdminState();

      // Act
      final newState = state.copyWith(isAdmin: true, pendingCount: 5);

      // Assert
      expect(newState.isAdmin, true);
      expect(newState.pendingCount, 5);
      expect(newState.isLoading, true); // Unchanged
      expect(newState.approvedToday, 0); // Unchanged
    });

    test('should create state with custom values', () {
      // Arrange & Act
      final state = AdminState(
        isAdmin: true,
        isLoading: false,
        pendingCount: 10,
        approvedToday: 5,
        rejectedToday: 2,
        error: null,
      );

      // Assert
      expect(state.isAdmin, true);
      expect(state.isLoading, false);
      expect(state.pendingCount, 10);
      expect(state.approvedToday, 5);
      expect(state.rejectedToday, 2);
    });
  });
}
