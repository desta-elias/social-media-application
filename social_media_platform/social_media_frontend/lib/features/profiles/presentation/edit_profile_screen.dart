import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../domain/profile_model.dart';
import 'profile_provider.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _bioController = TextEditingController();
  final _locationController = TextEditingController();
  final _websiteController = TextEditingController();
  final _avatarUrlController = TextEditingController();
  final _coverUrlController = TextEditingController();

  bool _isPrivate = false;
  bool _initialized = false;

  @override
  void dispose() {
    _fullNameController.dispose();
    _bioController.dispose();
    _locationController.dispose();
    _websiteController.dispose();
    _avatarUrlController.dispose();
    _coverUrlController.dispose();
    super.dispose();
  }

  void _populateInitialFields() {
    if (_initialized) return;
    final profile = ref.read(authStateProvider).user?.profile;
    if (profile != null) {
      _fullNameController.text = profile.fullName;
      _bioController.text = profile.bio ?? '';
      _locationController.text = profile.location ?? '';
      _websiteController.text = profile.website ?? '';
      _avatarUrlController.text = profile.avatarUrl ?? '';
      _coverUrlController.text = profile.coverImageUrl ?? '';
      _isPrivate = profile.isPrivate;
    }
    _initialized = true;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final success =
        await ref.read(editProfileControllerProvider.notifier).updateProfile(
              UpdateProfileRequest(
                fullName: _fullNameController.text.trim(),
                bio: _bioController.text.trim(),
                location: _locationController.text.trim(),
                website: _websiteController.text.trim(),
                avatarUrl: _avatarUrlController.text.trim(),
                coverImageUrl: _coverUrlController.text.trim(),
                isPrivate: _isPrivate,
              ),
            );

    if (success && mounted && context.canPop()) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    _populateInitialFields();
    final editState = ref.watch(editProfileControllerProvider);
    final isLoading = editState.isLoading;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Profile'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: AppAvatar(
                        name: _fullNameController.text.isEmpty
                            ? 'User'
                            : _fullNameController.text,
                        imageUrl: _avatarUrlController.text.trim(),
                        radius: 42,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (editState.hasError) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.08),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                        ),
                        child: Text(
                          editState.error.toString(),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    AppTextField(
                      controller: _fullNameController,
                      label: 'Full Name',
                      prefixIcon: Icons.person_outline_rounded,
                      enabled: !isLoading,
                      validator: (v) {
                        if (v == null || v.trim().length < 2) {
                          return 'Full name must be at least 2 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _bioController,
                      label: 'Biography',
                      prefixIcon: Icons.notes_rounded,
                      maxLines: 3,
                      maxLength: 300,
                      enabled: !isLoading,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _locationController,
                      label: 'Location',
                      hint: 'Lisbon, Portugal',
                      prefixIcon: Icons.location_on_outlined,
                      maxLength: 120,
                      enabled: !isLoading,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _websiteController,
                      label: 'Website',
                      hint: 'https://example.com',
                      prefixIcon: Icons.link_rounded,
                      keyboardType: TextInputType.url,
                      enabled: !isLoading,
                      validator: _validateOptionalHttpUrl,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _avatarUrlController,
                      label: 'Avatar Image URL',
                      hint: 'https://cdn.example.com/avatar.jpg',
                      prefixIcon: Icons.account_circle_outlined,
                      keyboardType: TextInputType.url,
                      enabled: !isLoading,
                      validator: _validateOptionalHttpUrl,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _coverUrlController,
                      label: 'Cover Image URL',
                      hint: 'https://cdn.example.com/cover.jpg',
                      prefixIcon: Icons.image_outlined,
                      keyboardType: TextInputType.url,
                      enabled: !isLoading,
                      validator: _validateOptionalHttpUrl,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Private Account'),
                      subtitle: const Text(
                        'Only approved followers can view your posts and follow lists.',
                      ),
                      value: _isPrivate,
                      onChanged: isLoading
                          ? null
                          : (value) => setState(() => _isPrivate = value),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppButton(
                      label: 'Save Changes',
                      isLoading: isLoading,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _validateOptionalHttpUrl(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return 'Enter a valid http:// or https:// URL';
    }
    return null;
  }
}
