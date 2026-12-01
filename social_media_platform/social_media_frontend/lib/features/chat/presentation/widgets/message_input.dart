import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/chat_models.dart';

class MessageInput extends StatefulWidget {
  const MessageInput({
    super.key,
    required this.onSendText,
    required this.onUploadAndSendFile,
    required this.onTypingChanged,
    this.replyingTo,
    this.editingMessage,
    this.onCancelReplyOrEdit,
    this.uploadProgress,
  });

  final Future<void> Function(String text) onSendText;
  final Future<void> Function({
    required String filePath,
    required String fileName,
    required ChatMessageType type,
  }) onUploadAndSendFile;
  final VoidCallback onTypingChanged;
  final ChatMessageModel? replyingTo;
  final ChatMessageModel? editingMessage;
  final VoidCallback? onCancelReplyOrEdit;
  final double? uploadProgress;

  @override
  State<MessageInput> createState() => _MessageInputState();
}

class _MessageInputState extends State<MessageInput> {
  final _controller = TextEditingController();
  final _imagePicker = ImagePicker();

  @override
  void didUpdateWidget(covariant MessageInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editingMessage != null &&
        widget.editingMessage?.id != oldWidget.editingMessage?.id) {
      _controller.text = widget.editingMessage!.content ?? '';
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    } else if (widget.editingMessage == null &&
        oldWidget.editingMessage != null) {
      _controller.clear();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submitText() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    await widget.onSendText(text);
  }

  Future<void> _openAttachmentSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Photo from Gallery'),
              onTap: () async {
                Navigator.of(ctx).pop();
                final picked = await _imagePicker.pickImage(
                  source: ImageSource.gallery,
                  imageQuality: 85,
                );
                if (picked != null) {
                  await widget.onUploadAndSendFile(
                    filePath: picked.path,
                    fileName: picked.name,
                    type: ChatMessageType.image,
                  );
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const Text('Video from Gallery'),
              onTap: () async {
                Navigator.of(ctx).pop();
                final picked = await _imagePicker.pickVideo(
                  source: ImageSource.gallery,
                );
                if (picked != null) {
                  await widget.onUploadAndSendFile(
                    filePath: picked.path,
                    fileName: picked.name,
                    type: ChatMessageType.video,
                  );
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Document / File (PDF, ZIP, TXT)'),
              onTap: () async {
                Navigator.of(ctx).pop();
                final picked = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['pdf', 'txt', 'csv', 'json', 'zip', 'docx'],
                );
                final file = picked?.files.firstOrNull;
                if (file?.path != null) {
                  await widget.onUploadAndSendFile(
                    filePath: file!.path!,
                    fileName: file.name,
                    type: ChatMessageType.file,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEditing = widget.editingMessage != null;
    final isReplying = widget.replyingTo != null;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.uploadProgress != null)
            LinearProgressIndicator(value: widget.uploadProgress),
          if (isEditing || isReplying)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              color: theme.colorScheme.surfaceContainerHighest,
              child: Row(
                children: [
                  Icon(
                    isEditing ? Icons.edit_outlined : Icons.reply_rounded,
                    size: 18,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isEditing
                              ? 'Editing message'
                              : 'Replying to @${widget.replyingTo!.sender.username}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          isEditing
                              ? (widget.editingMessage!.content ?? '')
                              : (widget.replyingTo!.content ??
                                  widget.replyingTo!.type.apiValue),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: widget.onCancelReplyOrEdit,
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sm,
              AppSpacing.xs,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                IconButton(
                  key: const ValueKey('chat-attach-btn'),
                  tooltip: 'Attach media or file',
                  onPressed: _openAttachmentSheet,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
                Expanded(
                  child: TextField(
                    key: const ValueKey('chat-message-input'),
                    controller: _controller,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.send,
                    onChanged: (_) => widget.onTypingChanged(),
                    onSubmitted: (_) => _submitText(),
                    decoration: InputDecoration(
                      hintText: isEditing
                          ? 'Update message...'
                          : 'Message...',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                IconButton.filled(
                  key: const ValueKey('chat-send-btn'),
                  onPressed: _submitText,
                  icon: Icon(
                    isEditing ? Icons.check_rounded : Icons.send_rounded,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
