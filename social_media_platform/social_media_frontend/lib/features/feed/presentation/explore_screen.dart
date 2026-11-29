import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../posts/domain/post_model.dart';
import '../../users/data/users_repository.dart';
import '../../users/domain/user_model.dart';
import 'feed_provider.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  List<UserModel> _searchResults = const [];
  bool _isSearching = false;
  String? _searchError;
  bool _hasActiveQuery = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    _debounce?.cancel();
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _hasActiveQuery = false;
        _searchResults = const [];
        _searchError = null;
        _isSearching = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 300), () {
      _executeSearch(trimmed);
    });
  }

  Future<void> _executeSearch(String query) async {
    setState(() {
      _hasActiveQuery = true;
      _isSearching = true;
      _searchError = null;
    });

    try {
      final results =
          await ref.read(usersRepositoryProvider).searchUsers(query);
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _searchError = e.toString();
          _isSearching = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final feedItems = ref.watch(feedProvider).items;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: TextField(
              key: const ValueKey('explore-search-input'),
              controller: _searchController,
              onChanged: _onQueryChanged,
              onSubmitted: (v) {
                if (v.trim().isNotEmpty) _executeSearch(v.trim());
              },
              decoration: InputDecoration(
                hintText: 'Search users by name or @username...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          _onQueryChanged('');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
              ),
            ),
          ),
          Expanded(
            child: _hasActiveQuery
                ? _buildSearchResults(theme)
                : _buildDiscoveryGrid(feedItems, theme),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults(ThemeData theme) {
    if (_isSearching) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_searchError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text(_searchError!, textAlign: TextAlign.center),
        ),
      );
    }
    if (_searchResults.isEmpty) {
      return const Center(
        child: Text('No matching users found.'),
      );
    }

    return ListView.separated(
      itemCount: _searchResults.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final user = _searchResults[index];
        return ListTile(
          leading: AppAvatar(
            name: user.displayName,
            imageUrl: user.profile?.avatarUrl != null
                ? AppConfig.resolveMediaUrl(user.profile!.avatarUrl!)
                : null,
          ),
          title: Text(user.displayName),
          subtitle: Text('@${user.username}'),
          trailing: (user.profile?.isPrivate ?? false)
              ? const Icon(Icons.lock_outline_rounded, size: 16)
              : null,
          onTap: () => context.push(
            AppRoutes.profileByUsername(user.username),
          ),
        );
      },
    );
  }

  Widget _buildDiscoveryGrid(List<PostModel> posts, ThemeData theme) {
    if (posts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_rounded, size: 48, color: AppColors.accent),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Search above to find friends and creators.',
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(AppSpacing.sm),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      itemCount: posts.length,
      itemBuilder: (context, index) {
        final post = posts[index];
        final hasMedia = post.media.isNotEmpty;
        final firstMedia = hasMedia ? post.media.first : null;

        return InkWell(
          onTap: () => context.push(AppRoutes.postDetail(post.id)),
          child: Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            clipBehavior: Clip.antiAlias,
            child: firstMedia != null && !firstMedia.isVideo
                ? CachedNetworkImage(
                    imageUrl: AppConfig.resolveMediaUrl(firstMedia.mediaUrl),
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) =>
                        const Center(child: Icon(Icons.broken_image_outlined)),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Center(
                          child: Text(
                            post.caption ?? '@${post.author.username}',
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ),
                      if (firstMedia != null && firstMedia.isVideo)
                        const Positioned(
                          top: 6,
                          right: 6,
                          child: Icon(Icons.videocam_rounded, size: 18),
                        ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
