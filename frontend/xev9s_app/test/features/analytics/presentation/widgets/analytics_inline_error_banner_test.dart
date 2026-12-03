import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xev9s_app/features/analytics/presentation/widgets/analytics_inline_error_banner.dart';

void main() {
  testWidgets('renders message and hides Retry button when onRetry is null', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AnalyticsInlineErrorBanner(message: 'Failed to load summary'),
        ),
      ),
    );

    expect(find.text('Failed to load summary'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('renders Retry button and invokes callback when tapped', (tester) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnalyticsInlineErrorBanner(
            message: 'Network timeout',
            onRetry: () => retried = true,
          ),
        ),
      ),
    );

    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);
  });
}
