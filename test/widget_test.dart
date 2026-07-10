import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:composedeck/main.dart';

void main() {
  testWidgets('ComposeDeck smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ComposeDeckApp());

    // Verify that the title ComposeDeck is shown in the AppBar
    expect(find.text('ComposeDeck'), findsOneWidget);
    expect(find.byIcon(Icons.add_circle_outline), findsOneWidget);
  });
}
