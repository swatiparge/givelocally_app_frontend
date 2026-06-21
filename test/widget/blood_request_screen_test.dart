// test/widget/blood_request_screen_test.dart
// Widget tests for BloodRequestScreen - Trust Score display

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:givelocally_app/screens/donation/blood_request_screen.dart';
import 'package:givelocally_app/providers/auth_provider.dart';
import 'package:givelocally_app/models/user_model.dart';

void main() {
  group('BloodRequestScreen Trust Score Tests', () {
    testWidgets('should show auto-approval banner for high trust score', (
      tester,
    ) async {
      // Arrange - Create user with high trust score
      final testUser = UserModel(
        uid: 'test-user-123',
        phone: '+919876543210',
        trustScore: 75,
        name: 'Test User',
        createdAt: DateTime.now(),
        lastActive: DateTime.now(),
      );

      // Act
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userModelProvider.overrideWith((ref) => AsyncValue.data(testUser)),
          ],
          child: const MaterialApp(home: BloodRequestScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('AUTO-APPROVAL ENABLED'), findsOneWidget);
      expect(find.textContaining('≥60 = auto-approval'), findsOneWidget);
    });

    testWidgets('should show manual review banner for low trust score', (
      tester,
    ) async {
      // Arrange - Create user with low trust score
      final testUser = UserModel(
        uid: 'test-user-123',
        phone: '+919876543210',
        trustScore: 45,
        name: 'Test User',
        createdAt: DateTime.now(),
        lastActive: DateTime.now(),
      );

      // Act
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userModelProvider.overrideWith((ref) => AsyncValue.data(testUser)),
          ],
          child: const MaterialApp(home: BloodRequestScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('ADMIN REVIEW REQUIRED'), findsOneWidget);
      expect(find.textContaining('<60 = manual review'), findsOneWidget);
    });

    testWidgets('should display trust score value', (tester) async {
      // Arrange
      final testUser = UserModel(
        uid: 'test-user-123',
        phone: '+919876543210',
        trustScore: 85,
        name: 'Test User',
        createdAt: DateTime.now(),
        lastActive: DateTime.now(),
      );

      // Act
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userModelProvider.overrideWith((ref) => AsyncValue.data(testUser)),
          ],
          child: const MaterialApp(home: BloodRequestScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('Your trust score: 85'), findsOneWidget);
    });

    testWidgets('should show correct icon for auto-eligible', (tester) async {
      // Arrange
      final testUser = UserModel(
        uid: 'test-user-123',
        phone: '+919876543210',
        trustScore: 65,
        createdAt: DateTime.now(),
        lastActive: DateTime.now(),
      );

      // Act
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userModelProvider.overrideWith((ref) => AsyncValue.data(testUser)),
          ],
          child: const MaterialApp(home: BloodRequestScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Assert - Check for verified icon
      expect(find.byIcon(Icons.verified), findsOneWidget);
    });

    testWidgets('should show correct icon for manual review', (tester) async {
      // Arrange
      final testUser = UserModel(
        uid: 'test-user-123',
        phone: '+919876543210',
        trustScore: 55,
        createdAt: DateTime.now(),
        lastActive: DateTime.now(),
      );

      // Act
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userModelProvider.overrideWith((ref) => AsyncValue.data(testUser)),
          ],
          child: const MaterialApp(home: BloodRequestScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Assert - Check for pending icon
      expect(find.byIcon(Icons.pending_actions), findsOneWidget);
    });

    testWidgets('should use correct colors for high trust score', (
      tester,
    ) async {
      // Arrange
      final testUser = UserModel(
        uid: 'test-user-123',
        phone: '+919876543210',
        trustScore: 80,
        createdAt: DateTime.now(),
        lastActive: DateTime.now(),
      );

      // Act
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userModelProvider.overrideWith((ref) => AsyncValue.data(testUser)),
          ],
          child: const MaterialApp(home: BloodRequestScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Assert - Find Container with green background
      final containers = find.byType(Container);
      bool foundGreenContainer = false;

      for (int i = 0; i < tester.widgetList(containers).length; i++) {
        final container = tester.widget<Container>(containers.at(i));
        final decoration = container.decoration;
        if (decoration is BoxDecoration) {
          final color = decoration.color;
          if (color != null && color == Colors.green.shade50) {
            foundGreenContainer = true;
            break;
          }
        }
      }

      expect(foundGreenContainer, true);
    });

    testWidgets('should use correct colors for low trust score', (
      tester,
    ) async {
      // Arrange
      final testUser = UserModel(
        uid: 'test-user-123',
        phone: '+919876543210',
        trustScore: 40,
        createdAt: DateTime.now(),
        lastActive: DateTime.now(),
      );

      // Act
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userModelProvider.overrideWith((ref) => AsyncValue.data(testUser)),
          ],
          child: const MaterialApp(home: BloodRequestScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Assert - Find Container with orange background
      final containers = find.byType(Container);
      bool foundOrangeContainer = false;

      for (int i = 0; i < tester.widgetList(containers).length; i++) {
        final container = tester.widget<Container>(containers.at(i));
        final decoration = container.decoration;
        if (decoration is BoxDecoration) {
          final color = decoration.color;
          if (color != null && color == Colors.orange.shade50) {
            foundOrangeContainer = true;
            break;
          }
        }
      }

      expect(foundOrangeContainer, true);
    });
  });
}
