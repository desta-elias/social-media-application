import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../posts/domain/post_model.dart';
import '../../../users/data/users_repository.dart';
import '../../../users/domain/user_model.dart';
import '../../data/chat_repository.dart';
import '../../domain/chat_models.dart';
import '../providers/conversations_provider.dart';

class SharePostSheet extends ConsumerStatefulWidget {
  const SharePostSheet({
    super.key,
    required this.post,
  });

  final PostModel post;

  @override
  ConsumerState<SharePostSheet> createState() => _SharePostSheetState();
}

class _SharePostSheetState extends ConsumerState<SharePostSheet> {
  final _searchController = TextEditingController();
  final _noteController = TextEditingController();
  List<UserModel> _userResults = const [];
  bool _searching = false;
  bool _sending = false;

  @override
  void dispose() {
    _searchController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _searchUsers(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() => _userResults = const []);
      return;
    }
    setState(() => _searching = true);
    try {
      final found = await ref.read(usersRepositoryProvider).searchUsers(trimmed);
      if (mounted) {
        setState(() {
          _userResults = found;
          _searching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _sendToConversation(String conversationId, String label) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(chatRepositoryProvider).sendMessage(
            conversationId,
            type: ChatMessageType.postShare,
            sharedPostId: widget.post.id,
            content: _noteController.text.trim().isNotEmpty
                ? _noteController.text.trim()
                : null,
          );
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Shared post with $label')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> _sendToUser(UserModel user) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final conv = await ref
          .read(conversationsProvider.notifier)
          .startDirectConversation(user.id);
      if (mounted) {
        setState(() => _sending = false);
        await _sendToConversation(conv.id, user.displayName);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversations = ref.watch(conversationsProvider).items;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.md,
          right: AppSpacing.md,
          top: AppSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SizedBox(
          height: 430,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Share Post in Chat',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _noteController,
                decoration: const InputDecoration(
                  hintText: 'Add a message (optional)...',
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _searchController,
                onChanged: _searchUsers,
                decoration: const InputDecoration(
                  hintText: 'Search users to send to...',
                  prefixIcon: Icon(Icons.search_rounded),
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_searching)
                const LinearProgressIndicator(),
              Expanded(
                child: _searchController.text.trim().isNotEmpty
                    ? ListView.builder(
                        itemCount: _userResults.length,
                        itemBuilder: (context, index) {
                          final user = _userResults[index];
                          return ListTile(
                            leading: AppAvatar(
                              name: user.displayName,
                              imageUrl: user.profile?.avatarUrl != null
                                  ? AppConfig.resolveMediaUrl(
                                      user.profile!.avatarUrl!,
                                    )
                                  : null,
                            ),
                            title: Text(user.displayName),
                            subtitle: Text('@${user.username}'),
                            trailing: FilledButton(
                              onPressed:
                                  _sending ? null : () => _sendToUser(user),
                              child: const Text('Send'),
                            ),
                          );
                        },
                      )
                    : conversations.isEmpty
                        ? const Center(
                            child: Text('Search for a user to share this post.'),
                          )
                        : ListView.builder(
                            itemCount: conversations.length,
                            itemBuilder: (context, index) {
                              final conv = conversations[index];
                              return ListTile(
                                leading: AppAvatar(
                                  name: conv.displayTitle,
                                  imageUrl: conv.displayAvatarUrl != null
                                      ? AppConfig.resolveMediaUrl(
                                          conv.displayAvatarUrl!,
                                        )
                                      : null,
                                ),
                                title: Text(conv.displayTitle),
                                trailing: FilledButton(
                                  onPressed: _sending
                                      ? null
                                      : () => _sendToConversation(
                                            conv.id,
                                            conv.displayTitle,
                                          ),
                                  child: const Text('Send'),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
