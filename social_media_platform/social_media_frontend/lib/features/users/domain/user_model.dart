class ProfileSummaryModel {
  const ProfileSummaryModel({
    required this.id,
    required this.userId,
    required this.fullName,
    this.bio,
    this.avatarUrl,
    this.coverImageUrl,
    this.website,
    this.location,
    this.isPrivate = false,
    this.updatedAt,
  });

  final String id;
  final String userId;
  final String fullName;
  final String? bio;
  final String? avatarUrl;
  final String? coverImageUrl;
  final String? website;
  final String? location;
  final bool isPrivate;
  final DateTime? updatedAt;

  factory ProfileSummaryModel.fromJson(Map<String, dynamic> json) {
    return ProfileSummaryModel(
      id: (json['id'] ?? '').toString(),
      userId: (json['userId'] ?? '').toString(),
      fullName: (json['fullName'] ?? '').toString(),
      bio: json['bio'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      coverImageUrl: json['coverImageUrl'] as String?,
      website: json['website'] as String?,
      location: json['location'] as String?,
      isPrivate: json['isPrivate'] as bool? ?? false,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }
}

class UserModel {
  const UserModel({
    required this.id,
    required this.username,
    this.email,
    this.isActive = true,
    this.emailVerified = false,
    this.createdAt,
    this.updatedAt,
    this.profile,
  });

  final String id;
  final String username;
  final String? email;
  final bool isActive;
  final bool emailVerified;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final ProfileSummaryModel? profile;

  String get displayName =>
      (profile?.fullName.isNotEmpty ?? false) ? profile!.fullName : username;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      email: json['email'] as String?,
      isActive: json['isActive'] as bool? ?? true,
      emailVerified: json['emailVerified'] as bool? ?? false,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
      profile: json['profile'] is Map<String, dynamic>
          ? ProfileSummaryModel.fromJson(json['profile'] as Map<String, dynamic>)
          : null,
    );
  }
}
