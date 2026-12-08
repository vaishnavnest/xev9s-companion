import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xev9s_app/app/widgets/app_notification_banner.dart';

void main() {
  Widget buildTestApp({
    required void Function(ScaffoldMessengerState messenger) onTrigger,
    bool accessibleNavigation = false,
  }) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(accessibleNavigation: accessibleNavigation),
        child: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => onTrigger(ScaffoldMessenger.of(context)),
                child: const Text('Trigger'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('showAppNotificationBanner', () {
    testWidgets('renders title, message, View action, and close button',
        (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          onTrigger: (messenger) {
            showAppNotificationBanner(
              messenger: messenger,
              title: 'Vehicle unlocked',
              message: 'Vehicle XEV9S000007 was unlocked.',
              icon: Icons.lock_open_rounded,
              onAction: () {},
            );
          },
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byType(AppNotificationBanner), findsOneWidget);
      expect(find.text('Vehicle unlocked'), findsOneWidget);
      expect(
        find.text('Vehicle XEV9S000007 was unlocked.'),
        findsOneWidget,
      );
      expect(find.text('View'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
    });

    testWidgets('closes manually when cross button is tapped', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          onTrigger: (messenger) {
            showAppNotificationBanner(
              messenger: messenger,
              title: 'Vehicle unlocked',
              message: 'Vehicle XEV9S000007 was unlocked.',
              onAction: () {},
            );
          },
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();
      expect(find.byType(AppNotificationBanner), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(AppNotificationBanner), findsNothing);
    });

    testWidgets('invokes onAction and closes when View is tapped',
        (tester) async {
      var actionCalled = false;
      await tester.pumpWidget(
        buildTestApp(
          onTrigger: (messenger) {
            showAppNotificationBanner(
              messenger: messenger,
              title: 'Vehicle unlocked',
              message: 'Vehicle XEV9S000007 was unlocked.',
              onAction: () => actionCalled = true,
            );
          },
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();

      expect(actionCalled, isTrue);
      expect(find.byType(AppNotificationBanner), findsNothing);
    });

    testWidgets(
        'auto-dismisses after duration even when accessibleNavigation is true',
        (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          accessibleNavigation: true,
          onTrigger: (messenger) {
            showAppNotificationBanner(
              messenger: messenger,
              title: 'Vehicle unlocked',
              message: 'Vehicle XEV9S000007 was unlocked.',
              onAction: () {},
              duration: const Duration(seconds: 4),
            );
          },
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();
      expect(find.byType(AppNotificationBanner), findsOneWidget);

      // Still visible before 4 seconds elapse
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(AppNotificationBanner), findsOneWidget);

      // Dismisses once 4 seconds elapse
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(AppNotificationBanner), findsNothing);
    });
  });
}
