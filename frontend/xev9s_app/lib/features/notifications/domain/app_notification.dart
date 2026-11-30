import 'package:equatable/equatable.dart';
import 'notification_enums.dart';
import 'notification_helpers.dart';

/// Deep-link metadata attached to a notification (UC-08).
class NotificationLink extends Equatable {
  const NotificationLink({
    required this.screen,
    this.referenceId,
  });

  final AppScreen screen;
  final String? referenceId;

  factory NotificationLink.fromJson(Map<String, dynamic> json) {
    final rawScreen = json['screen'] as String?;
    final rawRef = (json['referenceId'] ?? json['reference_id']) as String?;
    final trimmedRef = rawRef?.trim();
    return NotificationLink(
      screen: AppScreen.fromApi(rawScreen),
      referenceId:
          (trimmedRef == null || trimmedRef.isEmpty) ? null : trimmedRef,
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
    final notificationId =
        (json['notificationId'] ?? json['notification_id']) as String?;
    if (notificationId == null || notificationId.trim().isEmpty) {
      throw const FormatException('Missing required field: notificationId');
    }

    final vehicleId = (json['vehicleId'] ?? json['vehicle_id']) as String?;
    if (vehicleId == null || vehicleId.trim().isEmpty) {
      throw const FormatException('Missing required field: vehicleId');
    }

    final rawType =
        (json['type'] ?? json['event_type'] ?? json['eventType']) as String?;
    if (rawType == null || rawType.trim().isEmpty) {
      throw const FormatException('Missing required field: type');
    }
    final parsedType = NotificationType.fromApi(rawType);

    final rawTitle = json['title'] as String?;
    final title = (rawTitle != null && rawTitle.trim().isNotEmpty)
        ? rawTitle
        : notificationTypeLabel(parsedType);

    final message = json['message'] as String?;
    if (message == null || message.trim().isEmpty) {
      throw const FormatException('Missing required field: message');
    }

    final rawOccurredAt = (json['occurredAt'] ??
            json['occurred_at'] ??
            json['created_at'] ??
            json['createdAt'])
        as String?;
    if (rawOccurredAt == null || rawOccurredAt.trim().isEmpty) {
      throw const FormatException('Missing required field: occurredAt');
    }
    final occurredAt = DateTime.tryParse(rawOccurredAt);
    if (occurredAt == null) {
      throw FormatException('Invalid occurredAt timestamp: $rawOccurredAt');
    }

    final read = json['read'] ?? json['is_read'] ?? json['isRead'];
    if (read is! bool) {
      throw const FormatException('Missing or invalid required field: read');
    }

    final rawCategory = json['category'] as String?;
    final parsedCategory = rawCategory != null && rawCategory.trim().isNotEmpty
        ? NotificationCategory.fromApi(rawCategory)
        : categoryOf(parsedType);

    final rawLink = json['link'];
    final rawMetadata = json['metadata'];
    NotificationLink? link;
    if (rawLink is Map<String, dynamic>) {
      link = NotificationLink.fromJson(rawLink);
    } else if (!json.containsKey('link')) {
      link = deriveLinkFromMetadata(
        parsedType,
        rawMetadata is Map<String, dynamic> ? rawMetadata : null,
      );
    }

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
        'notificationId': notificationId,
        'vehicleId': vehicleId,
        'type': type.toApi(),
        'category': category.toApi(),
        'title': title,
        'message': message,
        'occurredAt': occurredAt.toUtc().toIso8601String(),
        'read': read,
        if (link != null) 'link': link!.toJson(),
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
