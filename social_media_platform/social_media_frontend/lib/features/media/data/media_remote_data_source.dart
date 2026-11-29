import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/media_model.dart';

final mediaRemoteDataSourceProvider = Provider<MediaRemoteDataSource>((ref) {
  return MediaRemoteDataSource(ref.watch(dioProvider));
});

class MediaRemoteDataSource {
  MediaRemoteDataSource(this._dio);

  final Dio _dio;

  Future<MediaAttachmentModel> uploadFile({
    required String filePath,
    String? fileName,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    try {
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          filePath,
          filename: fileName ?? filePath.split('/').last,
        ),
      });

      final response = await _dio.post<Map<String, dynamic>>(
        '/media/upload',
        data: formData,
        cancelToken: cancelToken,
        options: Options(
          contentType: 'multipart/form-data',
        ),
        onSendProgress: (sent, total) {
          if (onProgress != null && total > 0) {
            onProgress(sent / total);
          }
        },
      );

      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid media upload response');
      }
      return MediaAttachmentModel.fromJson(data);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        throw const ApiException(message: 'Upload cancelled');
      }
      throw ApiException.fromDioException(e, fallback: 'Media upload failed');
    }
  }

  Future<void> deleteMedia(String mediaId) async {
    try {
      await _dio.delete<Map<String, dynamic>>('/media/$mediaId');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to delete media');
    }
  }
}
