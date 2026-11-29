import '../../media/domain/media_model.dart';

enum PostVisibility {
  public,
  followers,
  private;

  static PostVisibility fromString(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'FOLLOWERS':
        return PostVisibility.followers;
      case 'PRIVATE':
        return PostVisibility.private;
      default:
        return PostVisibility.public;
    }
  }

  String toApiValue() {
    switch (this) {
      case PostVisibility.followers:
        return 'FOLLOWERS';
      case PostVisibility.private:
        return 'PRIVATE';
      case PostVisibility.public:
        return 'PUBLIC';
    }
  }

  String get displayLabel {
    switch (this) {
      case PostVisibility.followers:
        return 'Followers';
      case PostVisibility.private:
        return 'Only me';
      case PostVisibility.public:
        return 'Public';
    }
  }
}

class PostAuthorModel {
  const PostAuthorModel({
    required this.id,
    required this.username,
    required this.fullName,
    this.avatarUrl,
    this.isPrivate = false,
  });

  final String id;
  final String username;
  final String fullName;
  final String? avatarUrl;
  final bool isPrivate;

  factory PostAuthorModel.fromJson(Map<String, dynamic> json) {
    return PostAuthorModel(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['username'] ?? 'User').toString(),
      avatarUrl: json['avatarUrl'] as String?,
      isPrivate: json['isPrivate'] as bool? ?? false,
    );
  }
}

class PostModel {
  const PostModel({
    required this.id,
    required this.userId,
    this.caption,
    required this.visibility,
    this.commentsEnabled = true,
    required this.createdAt,
    required this.updatedAt,
    required this.author,
    this.media = const [],
    this.likesCount = 0,
    this.commentsCount = 0,
    this.isLikedByMe = false,
    this.isBookmarkedByMe = false,
  });

  final String id;
  final String userId;
  final String? caption;
  final PostVisibility visibility;
  final bool commentsEnabled;
  final DateTime createdAt;
  final DateTime updatedAt;
  final PostAuthorModel author;
  final List<MediaAttachmentModel> media;
  final int likesCount;
  final int commentsCount;
  final bool isLikedByMe;
  final bool isBookmarkedByMe;

  PostModel copyWith({
    String? caption,
    PostVisibility? visibility,
    bool? commentsEnabled,
    DateTime? updatedAt,
    List<MediaAttachmentModel>? media,
    int? likesCount,
    int? commentsCount,
    bool? isLikedByMe,
    bool? isBookmarkedByMe,
  }) {
    return PostModel(
      id: id,
      userId: userId,
      caption: caption ?? this.caption,
      visibility: visibility ?? this.visibility,
      commentsEnabled: commentsEnabled ?? this.commentsEnabled,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      author: author,
      media: media ?? this.media,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      isLikedByMe: isLikedByMe ?? this.isLikedByMe,
      isBookmarkedByMe: isBookmarkedByMe ?? this.isBookmarkedByMe,
    );
  }

  factory PostModel.fromJson(Map<String, dynamic> json) {
    final rawMedia = json['media'] as List<dynamic>? ?? const [];
    return PostModel(
      id: (json['id'] ?? '').toString(),
      userId: (json['userId'] ?? '').toString(),
      caption: json['caption'] as String?,
      visibility: PostVisibility.fromString(json['visibility']?.toString()),
      commentsEnabled: json['commentsEnabled'] as bool? ?? true,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
      author: PostAuthorModel.fromJson(
        (json['author'] as Map<String, dynamic>?) ?? const {},
      ),
      media: rawMedia
          .whereType<Map<String, dynamic>>()
          .map(MediaAttachmentModel.fromJson)
          .toList(),
      likesCount: (json['likesCount'] as num?)?.toInt() ?? 0,
      commentsCount: (json['commentsCount'] as num?)?.toInt() ?? 0,
      isLikedByMe: json['isLikedByMe'] as bool? ?? false,
      isBookmarkedByMe: json['isBookmarkedByMe'] as bool? ?? false,
    );
  }
}

class PaginatedPostsResult {
  const PaginatedPostsResult({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.total,
  });

  final List<PostModel> items;
  final int page;
  final int totalPages;
  final int total;

  bool get hasMore => page < totalPages;
}

class CreatePostRequest {
  const CreatePostRequest({
    this.caption,
    this.visibility = PostVisibility.public,
    this.commentsEnabled = true,
    this.mediaIds = const [],
  });

  final String? caption;
  final PostVisibility visibility;
  final bool commentsEnabled;
  final List<String> mediaIds;

  Map<String, dynamic> toJson() {
    return {
      if (caption != null && caption!.trim().isNotEmpty)
        'caption': caption!.trim(),
      'visibility': visibility.toApiValue(),
      'commentsEnabled': commentsEnabled,
      if (mediaIds.isNotEmpty) 'mediaIds': mediaIds,
    };
  }
}

class UpdatePostRequest {
  const UpdatePostRequest({
    this.caption,
    this.visibility,
    this.commentsEnabled,
  });

  final String? caption;
  final PostVisibility? visibility;
  final bool? commentsEnabled;

  Map<String, dynamic> toJson() {
    return {
      if (caption != null) 'caption': caption!.trim(),
      if (visibility != null) 'visibility': visibility!.toApiValue(),
      if (commentsEnabled != null) 'commentsEnabled': commentsEnabled,
    };
  }
}

class LikeToggleResult {
  const LikeToggleResult({
    required this.postId,
    required this.likesCount,
    required this.isLikedByMe,
  });

  final String postId;
  final int likesCount;
  final bool isLikedByMe;

  factory LikeToggleResult.fromJson(Map<String, dynamic> json) {
    return LikeToggleResult(
      postId: (json['postId'] ?? '').toString(),
      likesCount: (json['likesCount'] as num?)?.toInt() ?? 0,
      isLikedByMe: json['isLikedByMe'] as bool? ?? false,
    );
  }
}

class PostLikeUserModel {
  const PostLikeUserModel({
    required this.userId,
    required this.username,
    required this.fullName,
    this.avatarUrl,
    this.likedAt,
  });

  final String userId;
  final String username;
  final String fullName;
  final String? avatarUrl;
  final DateTime? likedAt;

  factory PostLikeUserModel.fromJson(Map<String, dynamic> json) {
    return PostLikeUserModel(
      userId: (json['userId'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['username'] ?? 'User').toString(),
      avatarUrl: json['avatarUrl'] as String?,
      likedAt: json['likedAt'] != null
          ? DateTime.tryParse(json['likedAt'].toString())
          : null,
    );
  }
}
