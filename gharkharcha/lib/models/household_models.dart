class Household {
  final String guid;
  final String name;
  final String createdById;
  final DateTime createdAt;

  const Household({
    required this.guid,
    required this.name,
    required this.createdById,
    required this.createdAt,
  });

  factory Household.fromJson(Map<String, dynamic> json) => Household(
        guid: json['guid'] as String,
        name: json['name'] as String,
        createdById: json['created_by_id'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

class HouseholdMember {
  final String userId;
  final String memberRole;
  final DateTime joinedAt;
  final String name;
  final String email;

  const HouseholdMember({
    required this.userId,
    required this.memberRole,
    required this.joinedAt,
    required this.name,
    required this.email,
  });

  factory HouseholdMember.fromJson(Map<String, dynamic> json) => HouseholdMember(
        userId: json['user_id'] as String,
        memberRole: json['member_role'] as String,
        joinedAt: DateTime.parse(json['joined_at'] as String),
        name: json['name'] as String? ?? '',
        email: json['email'] as String? ?? '',
      );
}
