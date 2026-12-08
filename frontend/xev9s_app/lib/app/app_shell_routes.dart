import 'package:go_router/go_router.dart';

import '../features/analytics/presentation/analytics_page.dart';
import '../features/charging/presentation/charging_page.dart';
import '../features/charging/presentation/charging_session_detail_page.dart';
import '../features/charging/presentation/charging_sessions_page.dart';
import '../features/controls/presentation/controls_history_page.dart';
import '../features/controls/presentation/controls_page.dart';
import '../features/dashboard/presentation/battery_info_page.dart';
import '../features/dashboard/presentation/dashboard_page.dart';
import '../features/dashboard/presentation/range_info_page.dart';
import '../features/location/presentation/location_page.dart';
import '../features/notifications/presentation/notification_detail_page.dart';
import '../features/notifications/presentation/notifications_page.dart';
import '../features/profile/presentation/edit_profile_page.dart';
import '../features/profile/presentation/preferences_page.dart';
import '../features/profile/presentation/profile_page.dart';
import '../features/reports/presentation/reports_page.dart';
import '../features/trips/presentation/trip_detail_page.dart';
import '../features/trips/presentation/trips_page.dart';

/// Builds the 8 persistent navigation shell branches and their nested routes.
List<StatefulShellBranch> buildAppShellBranchRoutes() {
  return [
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const DashboardPage(),
          routes: [
            GoRoute(
              path: 'battery',
              builder: (_, _) => const BatteryInfoPage(),
            ),
            GoRoute(
              path: 'range',
              builder: (_, _) => const RangeInfoPage(),
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(path: '/location', builder: (_, _) => const LocationPage()),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/charging',
          builder: (_, _) => const ChargingPage(),
          routes: [
            GoRoute(
              path: 'sessions',
              builder: (_, _) => const ChargingSessionsPage(),
              routes: [
                GoRoute(
                  path: ':sessionId',
                  builder: (_, state) => ChargingSessionDetailPage(
                    sessionId: state.pathParameters['sessionId'] ?? '',
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/controls',
          builder: (_, _) => const ControlsPage(),
          routes: [
            GoRoute(
              path: 'history',
              builder: (_, _) => const ControlsHistoryPage(),
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/trips',
          builder: (_, _) => const TripsPage(),
          routes: [
            GoRoute(
              path: ':tripId',
              builder: (_, state) =>
                  TripDetailPage(tripId: state.pathParameters['tripId'] ?? ''),
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/analytics',
          builder: (_, _) => const AnalyticsPage(),
          routes: [
            GoRoute(path: 'reports', builder: (_, _) => const ReportsPage()),
          ],
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/notifications',
          builder: (_, _) => const NotificationsPage(),
          routes: [
            GoRoute(
              path: ':notificationId',
              builder: (_, state) => NotificationDetailPage(
                notificationId: state.pathParameters['notificationId'] ?? '',
              ),
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, _) => const ProfilePage(),
          routes: [
            GoRoute(path: 'edit', builder: (_, _) => const EditProfilePage()),
            GoRoute(
              path: 'preferences',
              builder: (_, _) => const PreferencesPage(),
            ),
          ],
        ),
      ],
    ),
  ];
}
