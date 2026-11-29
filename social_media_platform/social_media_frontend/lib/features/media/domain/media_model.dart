enum MediaType {
  image,
  video;

  static MediaType fromString(String? raw) {
    if (raw?.toUpperCase() == 'VIDEO') {
      return MediaType.video;
    }
    return MediaType.image;
  }

  String toApiValue() => this == MediaType.video ? 'VIDEO' : 'IMAGE';
}

class MediaAttachmentModel {
  const MediaAttachmentModel({
    required this.id,
    required this.mediaType,
    required this.mediaUrl,
    this.thumbnailUrl,
    this.mimeType,
    this.displayOrder = 0,
    this.width,
    this.height,
    this.fileSize,
    this.createdAt,
  });

  final String id;
  final MediaType mediaType;
  final String mediaUrl;
  final String? thumbnailUrl;
  final String? mimeType;
  final int displayOrder;
  final int? width;
  final int? height;
  final int? fileSize;
  final DateTime? createdAt;

  bool get isVideo => mediaType == MediaType.video;

  factory MediaAttachmentModel.fromJson(Map<String, dynamic> json) {
    return MediaAttachmentModel(
      id: (json['id'] ?? '').toString(),
      mediaType: MediaType.fromString(json['mediaType']?.toString()),
      mediaUrl: (json['mediaUrl'] ?? '').toString(),
      thumbnailUrl: json['thumbnailUrl'] as String?,
      mimeType: json['mimeType'] as String?,
      displayOrder: (json['displayOrder'] as num?)?.toInt() ?? 0,
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
      fileSize: (json['fileSize'] as num?)?.toInt(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}

class PendingLocalMedia {
  const PendingLocalMedia({
    required this.localId,
    required this.filePath,
    required this.fileName,
    required this.mediaType,
  });

  final String localId;
  final String filePath;
  final String fileName;
  final MediaType mediaType;
}
