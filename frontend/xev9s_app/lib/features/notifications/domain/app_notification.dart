import 'package:equatable/equatable.dart';

import 'notification_enums.dart';
import 'notification_helpers.dart';

/// Deep-link metadata attached to a notification (UC-08).
class NotificationLink extends Equatable {
  const NotificationLink({required this.screen, this.referenceId});

  final AppScreen screen;
  final String? referenceId;

  factory NotificationLink.fromJson(Map<String, dynamic> json) {
    final rawScreen = json['screen'] as String?;
    final rawRef = (json['referenceId'] ?? json['reference_id']) as String?;
    final trimmedRef = rawRef?.trim();
    return NotificationLink(
      screen: AppScreen.fromApi(rawScreen),
      referenceId: (trimmedRef == null || trimmedRef.isEmpty)
          ? null
          : trimmedRef,
    );
  }

  Map<String, dynamic> toJson() => {
    'screen': screen.toApi(),
    if (referenceId != null) 'referenceId': referenceId,
  };

  @override
  List<Object?> get props => [screen, referenceId];
}

/// Immutable notification domain model (named [AppNotification] to avoid
/// clashing with Flutter's [Notification] class).
class AppNotification extends Equatable {
  const AppNotification({
    required this.notificationId,
    required this.vehicleId,
    required this.type,
    required this.category,
    required this.title,
    required this.message,
    required this.occurredAt,
    required this.read,
    this.link,
  });

  final String notificationId;
  final String vehicleId;
  final NotificationType type;
  final NotificationCategory category;
  final String title;
  final String message;
  final DateTime occurredAt;
  final bool read;
  final NotificationLink? link;

  AppNotification copyWith({bool? read}) {
    return AppNotification(
      notificationId: notificationId,
      vehicleId: vehicleId,
      type: type,
      category: category,
      title: title,
      message: message,
      occurredAt: occurredAt,
      read: read ?? this.read,
      link: link,
    );
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final notificationId = json['notification_id'] as String?;
    if (notificationId == null || notificationId.trim().isEmpty) {
      throw const FormatException('Missing required field: notification_id');
    }

    final vehicleId = json['vehicle_id'] as String?;
    if (vehicleId == null || vehicleId.trim().isEmpty) {
      throw const FormatException('Missing required field: vehicle_id');
    }

    final rawType = json['event_type'] as String?;
    if (rawType == null || rawType.trim().isEmpty) {
      throw const FormatException('Missing required field: event_type');
    }
    final parsedType = NotificationType.fromApi(rawType);
    final title = notificationTypeLabel(parsedType);

    final message = json['message'] as String?;
    if (message == null || message.trim().isEmpty) {
      throw const FormatException('Missing required field: message');
    }

    final rawOccurredAt = json['created_at'] as String?;
    if (rawOccurredAt == null || rawOccurredAt.trim().isEmpty) {
      throw const FormatException('Missing required field: created_at');
    }
    final occurredAt = DateTime.tryParse(rawOccurredAt);
    if (occurredAt == null) {
      throw FormatException('Invalid created_at timestamp: $rawOccurredAt');
    }

    final read = json['is_read'];
    if (read is! bool) {
      throw const FormatException('Missing or invalid required field: is_read');
    }

    final parsedCategory = categoryOf(parsedType);

    final rawMetadata = json['metadata'];
    final link = deriveLinkFromMetadata(
      parsedType,
      rawMetadata is Map<String, dynamic> ? rawMetadata : null,
    );

    return AppNotification(
      notificationId: notificationId,
      vehicleId: vehicleId,
      type: parsedType,
      category: parsedCategory,
      title: title,
      message: message,
      occurredAt: occurredAt,
      read: read,
      link: link,
    );
  }

  Map<String, dynamic> toJson() => {
    'notification_id': notificationId,
    'vehicle_id': vehicleId,
    'event_type': type.toApi(),
    'message': message,
    'created_at': occurredAt.toUtc().toIso8601String(),
    'is_read': read,
  };

  @override
  List<Object?> get props => [
    notificationId,
    vehicleId,
    type,
    category,
    title,
    message,
    occurredAt,
    read,
    link,
  ];
}
