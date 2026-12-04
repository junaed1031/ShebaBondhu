import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';

/// Reusable top AppBar for tab root screens with optional subtitle, actions,
/// and a profile avatar button that opens `/profile`.
class AppTopBar extends ConsumerWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final Widget? leading;
  final bool centerTitle;
  final bool showProfileButton;
  final VoidCallback? onProfileTap;
  final Key? profileButtonKey;

  const AppTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
    this.leading,
    this.centerTitle = false,
    this.showProfileButton = true,
    this.onProfileTap,
    this.profileButtonKey,
  });

  bool get _hasSubtitle => subtitle != null && subtitle!.trim().isNotEmpty;

  @override
  Size get preferredSize => Size.fromHeight(_hasSubtitle ? 64.0 : kToolbarHeight);

  static String? _extractInitials(String? rawName) {
    final trimmed = rawName?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }

    final words = trimmed
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) {
      return null;
    }

    final asciiLead = RegExp(r'^[A-Za-z]');
    if (asciiLead.hasMatch(words.first)) {
      if (words.length >= 2 && asciiLead.hasMatch(words[1])) {
        return '${words[0].characters.first}${words[1].characters.first}'
            .toUpperCase();
      }
      return words.first.characters.first.toUpperCase();
    }

    return words.first.characters.first;
  }

  void _navigateToProfile(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/profile');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));

    final session = ref.watch(sessionProvider);
    final profileName = session.userProfile?.name;
    String? rawName = (profileName != null && profileName.trim().isNotEmpty)
        ? profileName
        : null;
    if (rawName == null && session.firebaseUser != null) {
      try {
        final displayName = session.firebaseUser!.displayName;
        if (displayName != null && displayName.trim().isNotEmpty) {
          rawName = displayName;
        }
      } catch (_) {}
    }
    final initials = _extractInitials(rawName);

    final Widget titleWidget = _hasSubtitle
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: centerTitle
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge,
              ),
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          )
        : Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge,
          );

    return AppBar(
      leading: leading,
      centerTitle: centerTitle,
      toolbarHeight: preferredSize.height,
      titleSpacing: AppSpacing.lg,
      shape: Border(
        bottom: BorderSide(
          color: colorScheme.outlineVariant.withValues(
            alpha: isDark ? 0.45 : 0.85,
          ),
        ),
      ),
      title: titleWidget,
      actions: [
        ...?actions,
        if (showProfileButton)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: IconButton(
              key: profileButtonKey ?? const Key('app_top_bar_profile_button'),
              tooltip: l10n.profileTitle,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.all(AppSpacing.xs),
              onPressed: onProfileTap ?? () => _navigateToProfile(context),
              icon: _ProfileAvatarBadge(initials: initials),
            ),
          ),
      ],
    );
  }
}

class _ProfileAvatarBadge extends StatelessWidget {
  final String? initials;

  const _ProfileAvatarBadge({required this.initials});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      width: AppSpacing.xxl + AppSpacing.xs,
      height: AppSpacing.xxl + AppSpacing.xs,
      padding: const EdgeInsets.all(AppSpacing.xs),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        shape: BoxShape.circle,
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.4),
        ),
      ),
      child: initials != null
          ? FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                initials!,
                maxLines: 1,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
            )
          : Icon(
              Icons.person_outline_rounded,
              size: 20,
              color: colorScheme.onPrimaryContainer,
            ),
    );
  }
}
