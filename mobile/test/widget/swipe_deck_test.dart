import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundermatch/features/discovery/presentation/widgets/swipe_deck.dart';

/// Exercises the custom swipe engine: thresholds, fling velocity, spring-back,
/// upward "details" gesture and button-triggered swipes.
void main() {
  late List<String> items;
  late List<(String, SwipeAction)> events;
  late SwipeDeckController controller;

  Widget harness() => MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 400,
          height: 600,
          child: StatefulBuilder(
            builder: (context, setState) => SwipeDeck<String>(
              controller: controller,
              items: items,
              keyOf: (s) => s,
              onSwipe: (item, action) {
                events.add((item, action));
                if (action != SwipeAction.details) {
                  setState(
                    () => items = items.where((i) => i != item).toList(),
                  );
                }
              },
              itemBuilder: (_, item, _) => Container(
                key: ValueKey('card-$item'),
                color: Colors.white,
                child: Center(child: Text(item)),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  setUp(() {
    items = ['A', 'B', 'C'];
    events = [];
    controller = SwipeDeckController();
  });

  testWidgets(
    'dragging right past the threshold records INTERESTED and advances the stack',
    (tester) async {
      await tester.pumpWidget(harness());
      await tester.drag(
        find.byKey(const ValueKey('card-A')),
        const Offset(260, 0),
      );
      await tester.pumpAndSettle();
      expect(events, [('A', SwipeAction.interested)]);
      expect(find.byKey(const ValueKey('card-A')), findsNothing);
      expect(find.text('B'), findsOneWidget);
    },
  );

  testWidgets('dragging left past the threshold records PASS', (tester) async {
    await tester.pumpWidget(harness());
    await tester.drag(
      find.byKey(const ValueKey('card-A')),
      const Offset(-260, 0),
    );
    await tester.pumpAndSettle();
    expect(events.single, ('A', SwipeAction.pass));
  });

  testWidgets('a short drag springs back to centre without a swipe', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await tester.drag(
      find.byKey(const ValueKey('card-A')),
      const Offset(40, 0),
    );
    await tester.pumpAndSettle();
    expect(events, isEmpty);
    expect(find.byKey(const ValueKey('card-A')), findsOneWidget);
  });

  testWidgets('a fast fling completes the swipe below the distance threshold', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await tester.fling(
      find.byKey(const ValueKey('card-A')),
      const Offset(80, 0),
      2000,
    );
    await tester.pumpAndSettle();
    expect(events.single, ('A', SwipeAction.interested));
  });

  testWidgets('dragging up opens details and keeps the card', (tester) async {
    await tester.pumpWidget(harness());
    await tester.drag(
      find.byKey(const ValueKey('card-A')),
      const Offset(0, -260),
    );
    await tester.pumpAndSettle();
    expect(events.single, ('A', SwipeAction.details));
    expect(find.byKey(const ValueKey('card-A')), findsOneWidget);
  });

  testWidgets('controller (action buttons) triggers the same animated swipe', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    controller.swipe(SwipeAction.pass);
    await tester.pumpAndSettle();
    controller.swipe(SwipeAction.interested);
    await tester.pumpAndSettle();
    expect(events, [('A', SwipeAction.pass), ('B', SwipeAction.interested)]);
  });

  testWidgets('shows the INTERESTED overlay while dragging right', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('card-A'))),
    );
    await g.moveBy(const Offset(150, 0));
    await tester.pump();
    expect(find.text('INTERESTED'), findsOneWidget);
    expect(find.text('PASS'), findsNothing);
    await g.up();
    await tester.pumpAndSettle();
  });
}
