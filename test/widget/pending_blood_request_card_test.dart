// test/widget/pending_blood_request_card_test.dart
// Widget tests for PendingBloodRequestCard

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:givelocally_app/widgets/ListView/pending_blood_request_card.dart';
import '../mocks/firebase_mocks.dart';

void main() {
  group('PendingBloodRequestCard Widget Tests', () {
    testWidgets('should display blood type and urgency correctly', (
      tester,
    ) async {
      // Arrange
      final testData = TestDataBuilders.createBloodRequest(
        bloodType: 'A+',
        urgency: 'critical',
        trustScore: 45,
      );

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingBloodRequestCard(
              donationId: 'test-donation-123',
              data: testData,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.text('A+'), findsOneWidget);
      expect(find.text('CRITICAL'), findsOneWidget);
    });

    testWidgets('should show auto-approval eligible for trust score >= 60', (
      tester,
    ) async {
      // Arrange
      final testData = TestDataBuilders.createBloodRequest(trustScore: 75);

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingBloodRequestCard(
              donationId: 'test-donation-123',
              data: testData,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('Auto-approval eligible'), findsOneWidget);
      expect(find.textContaining('Trust: 75'), findsOneWidget);
    });

    testWidgets('should show manual review required for trust score < 60', (
      tester,
    ) async {
      // Arrange
      final testData = TestDataBuilders.createBloodRequest(trustScore: 45);

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingBloodRequestCard(
              donationId: 'test-donation-123',
              data: testData,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('Manual review required'), findsOneWidget);
      expect(find.textContaining('Trust: 45'), findsOneWidget);
    });

    testWidgets('should display hospital information correctly', (
      tester,
    ) async {
      // Arrange
      final testData = TestDataBuilders.createBloodRequest(
        hospitalName: 'Apollo Hospital',
        hospitalContact: '+919876543210',
        hospitalAddress: 'Jubilee Hills, Hyderabad',
      );

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingBloodRequestCard(
              donationId: 'test-donation-123',
              data: testData,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.text('Apollo Hospital'), findsOneWidget);
      expect(find.text('+919876543210'), findsOneWidget);
      expect(find.textContaining('Jubilee Hills'), findsOneWidget);
    });

    testWidgets('should show approve and reject buttons', (tester) async {
      // Arrange
      final testData = TestDataBuilders.createBloodRequest();

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingBloodRequestCard(
              donationId: 'test-donation-123',
              data: testData,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.text('APPROVE'), findsOneWidget);
      expect(find.text('REJECT'), findsOneWidget);
    });

    testWidgets('should display units and metadata correctly', (tester) async {
      // Arrange
      final testData = TestDataBuilders.createBloodRequest(unitsNeeded: 3);

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingBloodRequestCard(
              donationId: 'test-donation-123',
              data: testData,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('3 units'), findsOneWidget);
    });

    testWidgets('should handle missing proof document gracefully', (
      tester,
    ) async {
      // Arrange
      final testData = TestDataBuilders.createBloodRequest(proofUrl: '');

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingBloodRequestCard(
              donationId: 'test-donation-123',
              data: testData,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('No proof document uploaded'), findsOneWidget);
    });

    testWidgets('should show view proof document button when proof exists', (
      tester,
    ) async {
      // Arrange
      final testData = TestDataBuilders.createBloodRequest(
        proofUrl: 'https://example.com/proof.jpg',
      );

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingBloodRequestCard(
              donationId: 'test-donation-123',
              data: testData,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Assert
      expect(find.text('View Proof Document'), findsOneWidget);
    });
  });
}
