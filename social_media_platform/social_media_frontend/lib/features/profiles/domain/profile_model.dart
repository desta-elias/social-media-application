import '../../users/domain/user_model.dart';

enum ProfileFollowStatus {
  none,
  pending,
  accepted;

  static ProfileFollowStatus fromString(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'PENDING':
        return ProfileFollowStatus.pending;
      case 'ACCEPTED':
        return ProfileFollowStatus.accepted;
      default:
        return ProfileFollowStatus.none;
    }
  }
}

class ProfileStats {
  const ProfileStats({
    this.postsCount = 0,
    this.followersCount = 0,
    this.followingCount = 0,
  });

  final int postsCount;
  final int followersCount;
  final int followingCount;

  ProfileStats copyWith({
    int? postsCount,
    int? followersCount,
    int? followingCount,
  }) {
    return ProfileStats(
      postsCount: postsCount ?? this.postsCount,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
    );
  }

  factory ProfileStats.fromJson(Map<String, dynamic> json) {
    return ProfileStats(
      postsCount: (json['postsCount'] as num?)?.toInt() ?? 0,
      followersCount: (json['followersCount'] as num?)?.toInt() ?? 0,
      followingCount: (json['followingCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class ProfileRelationship {
  const ProfileRelationship({
    this.followStatus = ProfileFollowStatus.none,
    this.followsYou = false,
  });

  final ProfileFollowStatus followStatus;
  final bool followsYou;

  ProfileRelationship copyWith({
    ProfileFollowStatus? followStatus,
    bool? followsYou,
  }) {
    return ProfileRelationship(
      followStatus: followStatus ?? this.followStatus,
      followsYou: followsYou ?? this.followsYou,
    );
  }

  factory ProfileRelationship.fromJson(Map<String, dynamic> json) {
    return ProfileRelationship(
      followStatus:
          ProfileFollowStatus.fromString(json['followStatus']?.toString()),
      followsYou: json['followsYou'] as bool? ?? false,
    );
  }
}

class ProfileViewModel {
  const ProfileViewModel({
    required this.userId,
    required this.username,
    required this.profile,
    required this.stats,
    this.relationship = const ProfileRelationship(),
  });

  final String userId;
  final String username;
  final ProfileSummaryModel profile;
  final ProfileStats stats;
  final ProfileRelationship relationship;

  ProfileViewModel copyWith({
    ProfileSummaryModel? profile,
    ProfileStats? stats,
    ProfileRelationship? relationship,
  }) {
    return ProfileViewModel(
      userId: userId,
      username: username,
      profile: profile ?? this.profile,
      stats: stats ?? this.stats,
      relationship: relationship ?? this.relationship,
    );
  }

  factory ProfileViewModel.fromJson(Map<String, dynamic> json) {
    return ProfileViewModel(
      userId: (json['userId'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      profile: ProfileSummaryModel.fromJson(
        (json['profile'] as Map<String, dynamic>?) ?? const {},
      ),
      stats: ProfileStats.fromJson(
        (json['stats'] as Map<String, dynamic>?) ?? const {},
      ),
      relationship: ProfileRelationship.fromJson(
        (json['relationship'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

class UpdateProfileRequest {
  const UpdateProfileRequest({
    this.fullName,
    this.bio,
    this.avatarUrl,
    this.coverImageUrl,
    this.website,
    this.location,
    this.isPrivate,
  });

  final String? fullName;
  final String? bio;
  final String? avatarUrl;
  final String? coverImageUrl;
  final String? website;
  final String? location;
  final bool? isPrivate;

  Map<String, dynamic> toJson() {
    return {
      if (fullName != null) 'fullName': fullName,
      if (bio != null) 'bio': bio,
      if (avatarUrl != null) 'avatarUrl': avatarUrl,
      if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
      if (website != null) 'website': website,
      if (location != null) 'location': location,
      if (isPrivate != null) 'isPrivate': isPrivate,
    };
  }
}
