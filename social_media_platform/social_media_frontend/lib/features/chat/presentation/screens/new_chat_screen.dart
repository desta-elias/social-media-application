import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../users/data/users_repository.dart';
import '../../../users/domain/user_model.dart';
import '../providers/conversations_provider.dart';

class NewChatScreen extends ConsumerStatefulWidget {
  const NewChatScreen({super.key});

  @override
  ConsumerState<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends ConsumerState<NewChatScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  List<UserModel> _results = const [];
  bool _loading = false;
  bool _opening = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _results = const [];
        _error = null;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 300), () async {
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        final users =
            await ref.read(usersRepositoryProvider).searchUsers(trimmed);
        if (mounted) {
          setState(() {
            _results = users;
            _loading = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _error = e.toString();
            _loading = false;
          });
        }
      }
    });
  }

  Future<void> _startChatWith(UserModel user) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final conv = await ref
          .read(conversationsProvider.notifier)
          .startDirectConversation(user.id);
      if (mounted) {
        context.pushReplacement(AppRoutes.chatConversation(conv.id));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _opening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New Message')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: TextField(
              key: const ValueKey('new-chat-search-input'),
              controller: _searchController,
              autofocus: true,
              onChanged: _onQueryChanged,
              decoration: const InputDecoration(
                hintText: 'Search user by name or @username...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          if (_loading || _opening) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(_error!),
            ),
          Expanded(
            child: _results.isEmpty
                ? const Center(
                    child: Text('Search for someone to start messaging.'),
                  )
                : ListView.separated(
                    itemCount: _results.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final user = _results[index];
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
                        onTap: () => _startChatWith(user),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
