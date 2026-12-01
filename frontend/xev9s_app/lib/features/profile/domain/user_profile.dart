import 'package:equatable/equatable.dart';
import '../../vehicles/domain/vehicle_summary.dart';

/// Full user profile returned by `GET /users/me` and `PATCH /users/me`.
class UserProfile extends Equatable {
  const UserProfile({
    required this.userId,
    required this.name,
    required this.email,
    this.createdAt,
    this.vehicles = const [],
  });

  final String userId;
  final String name;
  final String email;
  final DateTime? createdAt;
  final List<VehicleSummary> vehicles;

  UserProfile copyWith({
    String? userId,
    String? name,
    String? email,
    DateTime? createdAt,
    List<VehicleSummary>? vehicles,
  }) {
    return UserProfile(
      userId: userId ?? this.userId,
      name: name ?? this.name,
      email: email ?? this.email,
      createdAt: createdAt ?? this.createdAt,
      vehicles: vehicles ?? this.vehicles,
    );
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final userId = (json['userId'] ?? json['id'] ?? json['user_id']) as String?;
    final name = (json['name'] ?? json['full_name']) as String?;
    final email = json['email'] as String?;

    if (userId == null || userId.trim().isEmpty) {
      throw const FormatException('Missing required field: userId');
    }
    if (name == null) {
      throw const FormatException('Missing required field: name');
    }
    if (email == null || email.trim().isEmpty) {
      throw const FormatException('Missing required field: email');
    }

    final rawCreatedAt = (json['createdAt'] ?? json['created_at']) as String?;
    final createdAt =
        rawCreatedAt != null ? DateTime.tryParse(rawCreatedAt) : null;

    final rawVehicles = json['vehicles'];
    final vehicles = <VehicleSummary>[];
    if (rawVehicles is List) {
      for (final item in rawVehicles) {
        if (item is Map<String, dynamic>) {
          try {
            vehicles.add(VehicleSummary.fromJson(item));
          } catch (_) {
            // Tolerate malformed vehicle summaries in /users/me; vehiclesController is the source.
          }
        }
      }
    }

    return UserProfile(
      userId: userId,
      name: name,
      email: email,
      createdAt: createdAt,
      vehicles: vehicles,
    );
  }

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'name': name,
        'email': email,
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
        'vehicles': vehicles.map((v) => v.toJson()).toList(),
      };

  @override
  List<Object?> get props => [userId, name, email, createdAt, vehicles];
}
