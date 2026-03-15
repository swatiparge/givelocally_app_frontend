import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:givelocally_app/widgets/donation/donation_success_view.dart';

void main() {
  testWidgets('Donation success view renders actions and handles taps', (
    WidgetTester tester,
  ) async {
    var postAnotherTapped = false;
    var viewDonationTapped = false;

    await tester.binding.setSurfaceSize(const Size(430, 1200));

    await tester.pumpWidget(
      MaterialApp(
        home: DonationSuccessView(
          onPostAnother: () => postAnotherTapped = true,
          onViewDonation: () => viewDonationTapped = true,
        ),
      ),
    );

    expect(find.text('Donation Posted\nSuccessfully!'), findsOneWidget);
    expect(find.text('Post Another'), findsOneWidget);
    expect(find.text('View My Donation'), findsOneWidget);

    await tester.tap(find.text('Post Another'));
    await tester.pump();
    expect(postAnotherTapped, isTrue);

    await tester.tap(find.text('View My Donation'));
    await tester.pump();
    expect(viewDonationTapped, isTrue);

    await tester.binding.setSurfaceSize(null);
  });
}
