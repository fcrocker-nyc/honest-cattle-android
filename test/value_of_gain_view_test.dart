import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honest_cattle/views/tools/value_of_gain_view.dart';

// A smoke test for the screen itself. The engine is covered in
// value_of_gain_test.dart; what this guards is that the widget tree builds,
// seeds its boxes, recomputes on typing, and shows the refusal instead of a
// wrong answer.
//
// No network: the live-defaults fetch fails in the test binding and is
// swallowed by the service, so the screen stays on its built-in figures —
// which is the same path a rancher gets in a dead spot.

void main() {
  Future<void> pumpView(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: ValueOfGainView()));
    await tester.pump();
  }

  testWidgets('opens on the built-in Montana figures and answers them',
      (tester) async {
    await pumpView(tester);

    expect(find.text('575'), findsWidgets); // weight now, lb
    expect(find.text('415.95'), findsOneWidget); // price now, $/cwt
    expect(find.text('394.46'), findsOneWidget); // expected sale price

    // $1.47 a pound, +$23.66 a head, +$2,366 on 100 head.
    expect(find.text('\$1.47'), findsOneWidget);
    expect(find.text('+\$23.66'), findsOneWidget);
    expect(find.text('+\$2,366'), findsOneWidget);

    // And it says the price per cwt fell while the gain still paid.
    expect(find.textContaining('falls \$21.49', findRichText: true),
        findsOneWidget);
  });

  testWidgets('a cost of gain above break-even flips the answer negative',
      (tester) async {
    await pumpView(tester);

    await tester.enterText(find.byType(TextField).at(4), '2.00');
    await tester.pump();

    expect(find.text('-\$26.34'), findsOneWidget);
    expect(
      find.textContaining('cost of gain under \$1.47 a pound',
          findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('refuses a sale weight that is not heavier', (tester) async {
    await pumpView(tester);

    await tester.enterText(find.byType(TextField).at(2), '500');
    await tester.pump();

    expect(
      find.textContaining('Enter a sale weight heavier than the weight now'),
      findsOneWidget,
    );
    expect(find.text('\$1.47'), findsNothing);
  });

  testWidgets('the break-even button lands the cost of gain on a wash',
      (tester) async {
    await pumpView(tester);

    await tester.tap(find.text('Set my cost to break-even'));
    await tester.pump();

    // The button writes a rounded $1.47, which leaves 16 cents a head rather
    // than a dead wash — the exact-zero case is pinned in the engine suite.
    expect(find.text('1.47'), findsOneWidget); // cost of gain box
    expect(find.text('+\$0.16'), findsOneWidget); // net per head
  });

  testWidgets('says the figures are not this week when the feed is dead',
      (tester) async {
    await pumpView(tester);

    expect(
      find.textContaining("this week's statewide report didn't load"),
      findsOneWidget,
    );
  });
}
