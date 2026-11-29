import '../../posts/domain/post_model.dart';

class FeedResponse {
  const FeedResponse({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
  });

  final List<PostModel> items;
  final String? nextCursor;
  final bool hasMore;

  factory FeedResponse.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return FeedResponse(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(PostModel.fromJson)
          .toList(),
      nextCursor: json['nextCursor'] as String?,
      hasMore: json['hasMore'] as bool? ?? false,
    );
  }
}
