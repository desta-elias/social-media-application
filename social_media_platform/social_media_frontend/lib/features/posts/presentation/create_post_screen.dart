import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../media/domain/media_model.dart';
import '../domain/post_model.dart';
import 'post_providers.dart';

class CreatePostScreen extends ConsumerStatefulWidget {
  const CreatePostScreen({super.key});

  @override
  ConsumerState<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends ConsumerState<CreatePostScreen> {
  final _captionController = TextEditingController();
  final _picker = ImagePicker();
  final List<PendingLocalMedia> _attachments = [];

  PostVisibility _visibility = PostVisibility.public;
  bool _commentsEnabled = true;

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_attachments.length >= 10) {
      _showSnack('Maximum 10 attachments per post.');
      return;
    }

    final files = await _picker.pickMultiImage(imageQuality: 85);
    if (files.isEmpty || !mounted) return;

    setState(() {
      for (final file in files) {
        if (_attachments.length >= 10) break;
        _attachments.add(
          PendingLocalMedia(
            localId: '${DateTime.now().microsecondsSinceEpoch}-${file.name}',
            filePath: file.path,
            fileName: file.name,
            mediaType: MediaType.image,
          ),
        );
      }
    });
  }

  Future<void> _pickVideo() async {
    if (_attachments.length >= 10) {
      _showSnack('Maximum 10 attachments per post.');
      return;
    }

    final file = await _picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(minutes: 2),
    );
    if (file == null || !mounted) return;

    setState(() {
      _attachments.add(
        PendingLocalMedia(
          localId: '${DateTime.now().microsecondsSinceEpoch}-${file.name}',
          filePath: file.path,
          fileName: file.name,
          mediaType: MediaType.video,
        ),
      );
    });
  }

  void _removeAttachment(String localId) {
    setState(() {
      _attachments.removeWhere((item) => item.localId == localId);
    });
  }

  Future<void> _publish() async {
    final created = await ref.read(createPostProvider.notifier).submitPost(
          caption: _captionController.text,
          mediaFiles: List.unmodifiable(_attachments),
          visibility: _visibility,
          commentsEnabled: _commentsEnabled,
        );

    if (created != null && mounted) {
      _captionController.clear();
      setState(() {
        _attachments.clear();
        _visibility = PostVisibility.public;
        _commentsEnabled = true;
      });
      _showSnack('Post published!');
      context.go(AppRoutes.home);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(createPostProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Post'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.08),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                      child: Text(
                        state.errorMessage!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  TextField(
                    key: const ValueKey('post-caption-input'),
                    controller: _captionController,
                    maxLines: 5,
                    maxLength: 2200,
                    enabled: !state.isSubmitting,
                    decoration: InputDecoration(
                      hintText: 'Share a thought, story, or moment...',
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.isSubmitting ? null : _pickImages,
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Add Photos'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.isSubmitting ? null : _pickVideo,
                          icon: const Icon(Icons.videocam_outlined),
                          label: const Text('Add Video'),
                        ),
                      ),
                    ],
                  ),
                  if (_attachments.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    SizedBox(
                      height: 112,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _attachments.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(width: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final item = _attachments[index];
                          return Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                                child: Container(
                                  width: 112,
                                  height: 112,
                                  color: theme.colorScheme.surfaceContainerHighest,
                                  child: item.mediaType == MediaType.video ||
                                          kIsWeb
                                      ? Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              item.mediaType == MediaType.video
                                                  ? Icons.videocam_rounded
                                                  : Icons.image_rounded,
                                              size: 30,
                                            ),
                                            const SizedBox(height: 4),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                              ),
                                              child: Text(
                                                item.fileName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    theme.textTheme.labelSmall,
                                              ),
                                            ),
                                          ],
                                        )
                                      : Image.file(
                                          File(item.filePath),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(Icons.image_outlined),
                                        ),
                                ),
                              ),
                              if (!state.isSubmitting)
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: GestureDetector(
                                    onTap: () =>
                                        _removeAttachment(item.localId),
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: Colors.black54,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Text('Visibility', style: theme.textTheme.labelLarge),
                  const SizedBox(height: AppSpacing.sm),
                  SegmentedButton<PostVisibility>(
                    segments: const [
                      ButtonSegment(
                        value: PostVisibility.public,
                        label: Text('Public'),
                        icon: Icon(Icons.public_rounded),
                      ),
                      ButtonSegment(
                        value: PostVisibility.followers,
                        label: Text('Followers'),
                        icon: Icon(Icons.group_outlined),
                      ),
                      ButtonSegment(
                        value: PostVisibility.private,
                        label: Text('Only Me'),
                        icon: Icon(Icons.lock_outline_rounded),
                      ),
                    ],
                    selected: {_visibility},
                    onSelectionChanged: state.isSubmitting
                        ? null
                        : (selected) {
                            setState(() => _visibility = selected.first);
                          },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow comments'),
                    value: _commentsEnabled,
                    onChanged: state.isSubmitting
                        ? null
                        : (value) => setState(() => _commentsEnabled = value),
                  ),
                  if (state.isSubmitting) ...[
                    const SizedBox(height: AppSpacing.md),
                    LinearProgressIndicator(
                      value: state.uploadProgress > 0
                          ? state.uploadProgress
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          state.uploadingLabel ?? 'Publishing...',
                          style: theme.textTheme.bodySmall,
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.read(createPostProvider.notifier).cancelUpload(),
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  AppButton(
                    key: const ValueKey('publish-post-btn'),
                    label: 'Publish Post',
                    icon: Icons.send_rounded,
                    isLoading: state.isSubmitting,
                    onPressed: _publish,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
