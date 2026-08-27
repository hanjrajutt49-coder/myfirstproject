// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:myfirstproject/main.dart';

void main() {
  testWidgets('App loads and shows initial score', (WidgetTester tester) async {
    // Build the game app and trigger a frame.
    await tester.pumpWidget(const DodgeBlocksGame());

    // Verify that the HUD score is visible and starts at 0.
    expect(find.text('Score: 0'), findsOneWidget);
  });
}
