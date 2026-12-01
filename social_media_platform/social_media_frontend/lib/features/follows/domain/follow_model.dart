import '../../profiles/domain/profile_model.dart';

class FollowActionResult {
  const FollowActionResult({
    required this.followingUserId,
    required this.status,
    required this.followersCount,
    required this.followingCount,
  });

  final String followingUserId;
  final ProfileFollowStatus status;
  final int followersCount;
  final int followingCount;

  factory FollowActionResult.fromJson(Map<String, dynamic> json) {
    return FollowActionResult(
      followingUserId: (json['followingUserId'] ?? '').toString(),
      status: ProfileFollowStatus.fromString(json['status']?.toString()),
      followersCount: (json['followersCount'] as num?)?.toInt() ?? 0,
      followingCount: (json['followingCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class FollowRequestUser {
  const FollowRequestUser({
    required this.id,
    required this.username,
    required this.fullName,
    this.avatarUrl,
  });

  final String id;
  final String username;
  final String fullName;
  final String? avatarUrl;

  factory FollowRequestUser.fromJson(Map<String, dynamic> json) {
    return FollowRequestUser(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['username'] ?? 'User').toString(),
      avatarUrl: json['avatarUrl'] as String?,
    );
  }
}

class FollowRequestItem {
  const FollowRequestItem({
    required this.id,
    required this.followerId,
    required this.createdAt,
    required this.follower,
    this.followStatus = ProfileFollowStatus.none,
  });

  final String id;
  final String followerId;
  final DateTime createdAt;
  final FollowRequestUser follower;
  final ProfileFollowStatus followStatus;

  factory FollowRequestItem.fromJson(Map<String, dynamic> json) {
    return FollowRequestItem(
      id: (json['id'] ?? '').toString(),
      followerId: (json['followerId'] ?? '').toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      follower: FollowRequestUser.fromJson(
        (json['follower'] as Map<String, dynamic>?) ?? const {},
      ),
      followStatus: ProfileFollowStatus.fromString(
        json['followStatus']?.toString(),
      ),
    );
  }
}

class FollowUserListItem {
  const FollowUserListItem({
    required this.userId,
    required this.username,
    required this.fullName,
    this.avatarUrl,
    this.followedAt,
    this.followStatus = ProfileFollowStatus.none,
    this.followsYou = false,
  });

  final String userId;
  final String username;
  final String fullName;
  final String? avatarUrl;
  final DateTime? followedAt;
  final ProfileFollowStatus followStatus;
  final bool followsYou;

  FollowUserListItem copyWith({
    ProfileFollowStatus? followStatus,
    bool? followsYou,
  }) {
    return FollowUserListItem(
      userId: userId,
      username: username,
      fullName: fullName,
      avatarUrl: avatarUrl,
      followedAt: followedAt,
      followStatus: followStatus ?? this.followStatus,
      followsYou: followsYou ?? this.followsYou,
    );
  }

  factory FollowUserListItem.fromJson(Map<String, dynamic> json) {
    return FollowUserListItem(
      userId: (json['userId'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['username'] ?? 'User').toString(),
      avatarUrl: json['avatarUrl'] as String?,
      followedAt: json['followedAt'] != null
          ? DateTime.tryParse(json['followedAt'].toString())
          : null,
      followStatus: ProfileFollowStatus.fromString(
        json['followStatus']?.toString(),
      ),
      followsYou: json['followsYou'] == true,
    );
  }
}
