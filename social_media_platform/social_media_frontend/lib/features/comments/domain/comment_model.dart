class CommentAuthorModel {
  const CommentAuthorModel({
    required this.id,
    required this.username,
    required this.fullName,
    this.avatarUrl,
  });

  final String id;
  final String username;
  final String fullName;
  final String? avatarUrl;

  factory CommentAuthorModel.fromJson(Map<String, dynamic> json) {
    return CommentAuthorModel(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['username'] ?? 'User').toString(),
      avatarUrl: json['avatarUrl'] as String?,
    );
  }
}

class CommentModel {
  const CommentModel({
    required this.id,
    required this.postId,
    required this.userId,
    this.parentCommentId,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    required this.author,
    this.repliesCount = 0,
    this.replies = const [],
  });

  final String id;
  final String postId;
  final String userId;
  final String? parentCommentId;
  final String content;
  final DateTime createdAt;
  final DateTime updatedAt;
  final CommentAuthorModel author;
  final int repliesCount;
  final List<CommentModel> replies;

  CommentModel copyWith({
    String? content,
    DateTime? updatedAt,
    int? repliesCount,
    List<CommentModel>? replies,
  }) {
    return CommentModel(
      id: id,
      postId: postId,
      userId: userId,
      parentCommentId: parentCommentId,
      content: content ?? this.content,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      author: author,
      repliesCount: repliesCount ?? this.repliesCount,
      replies: replies ?? this.replies,
    );
  }

  factory CommentModel.fromJson(Map<String, dynamic> json) {
    final rawReplies = json['replies'] as List<dynamic>? ?? const [];
    return CommentModel(
      id: (json['id'] ?? '').toString(),
      postId: (json['postId'] ?? '').toString(),
      userId: (json['userId'] ?? '').toString(),
      parentCommentId: json['parentCommentId'] as String?,
      content: (json['content'] ?? '').toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
      author: CommentAuthorModel.fromJson(
        (json['author'] as Map<String, dynamic>?) ?? const {},
      ),
      repliesCount: (json['repliesCount'] as num?)?.toInt() ?? 0,
      replies: rawReplies
          .whereType<Map<String, dynamic>>()
          .map(CommentModel.fromJson)
          .toList(),
    );
  }
}

class PaginatedCommentsResult {
  const PaginatedCommentsResult({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.total,
  });

  final List<CommentModel> items;
  final int page;
  final int totalPages;
  final int total;

  bool get hasMore => page < totalPages;
}
