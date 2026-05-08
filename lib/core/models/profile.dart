// lib/core/models/profile.dart
import 'business.dart';

// ── UserRole enum ─────────────────────────────────────────────────────────────

enum UserRole {
  owner('owner'),
  manager('manager'),
  cashier('cashier'),
  kitchen('kitchen');

  final String value;
  const UserRole(this.value);

  factory UserRole.fromString(String value) => UserRole.values.firstWhere(
        (e) => e.value == value,
        orElse: () => UserRole.cashier,
      );

  String get displayName => switch (this) {
        UserRole.owner   => 'Owner',
        UserRole.manager => 'Manager',
        UserRole.cashier => 'Cashier',
        UserRole.kitchen => 'Kitchen',
      };
}

// ── UserBusiness ──────────────────────────────────────────────────────────────
// Represents one row from user_businesses — a user's membership in a business.

class UserBusiness {
  final String id;
  final String userId;
  final String businessId;
  final UserRole role;
  final bool isActive;
  final DateTime createdAt;

  // Joined (populated when fetched with select('*, businesses(*)'))
  final Business? business;

  const UserBusiness({
    required this.id,
    required this.userId,
    required this.businessId,
    required this.role,
    this.isActive = true,
    required this.createdAt,
    this.business,
  });

  factory UserBusiness.fromMap(Map<String, dynamic> map) {
    final businessMap = map['businesses'] as Map<String, dynamic>?;
    return UserBusiness(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      businessId: map['business_id'] as String,
      role: UserRole.fromString(map['role'] as String? ?? 'owner'),
      isActive: map['is_active'] as bool? ?? true,
      createdAt: DateTime.parse(map['created_at'] as String),
      business: businessMap != null ? Business.fromMap(businessMap) : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'user_id': userId,
        'business_id': businessId,
        'role': role.value,
        'is_active': isActive,
      };
}

// ── Profile ───────────────────────────────────────────────────────────────────

class Profile {
  final String id; // matches auth.users id
  final String fullName;
  final UserRole role;
  final String? avatarUrl;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Populated from user_businesses join
  // One user can belong to many businesses
  final List<UserBusiness> userBusinesses;

  const Profile({
    required this.id,
    required this.fullName,
    required this.role,
    this.avatarUrl,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
    this.userBusinesses = const [],
  });

  factory Profile.fromMap(Map<String, dynamic> map) {
    // Populated when fetched with select('*, user_businesses(*, businesses(*))')
    final ubList = map['user_businesses'] as List<dynamic>?;

    return Profile(
      id: map['id'] as String,
      fullName: map['full_name'] as String,
      role: UserRole.fromString(map['role'] as String? ?? 'owner'),
      avatarUrl: map['avatar_url'] as String?,
      isActive: map['is_active'] as bool? ?? true,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      userBusinesses: ubList
              ?.map((e) => UserBusiness.fromMap(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'full_name': fullName,
        'role': role.value,
        'avatar_url': avatarUrl,
        'is_active': isActive,
      };

  Profile copyWith({
    String? fullName,
    UserRole? role,
    String? avatarUrl,
    bool? isActive,
    DateTime? updatedAt,
    List<UserBusiness>? userBusinesses,
  }) =>
      Profile(
        id: id,
        fullName: fullName ?? this.fullName,
        role: role ?? this.role,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        userBusinesses: userBusinesses ?? this.userBusinesses,
      );

  // ── Convenience getters ────────────────────────────────────────────────────

  /// All active businesses this user belongs to
  List<Business> get businesses => userBusinesses
      .where((ub) => ub.isActive && ub.business != null)
      .map((ub) => ub.business!)
      .toList();

  /// True if the user owns more than one business
  bool get isMultiBusinessOwner =>
      userBusinesses.where((ub) => ub.role == UserRole.owner).length > 1;

  bool get isOwner   => role == UserRole.owner;
  bool get isManager => role == UserRole.manager;
  bool get canManageInventory =>
      role == UserRole.owner || role == UserRole.manager;

  @override
  String toString() =>
      'Profile(id: $id, name: $fullName, role: ${role.value}, '
      'businesses: ${businesses.length})';
}