import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/providers/chat_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class ChatSessionsScreen extends ConsumerWidget {
  const ChatSessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = l10n?.localeName ?? 'bn';
    final sessionsAsync = ref.watch(chatSessionsProvider);
    final activeSessionId = ref.watch(
      chatProvider.select((s) => s.value?.activeSessionId),
    );

    return Scaffold(
      appBar: AppTopBar(
        title: l10n?.chatSessionsTitle ?? 'Chat History',
        showProfileButton: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: FilledButton.tonalIcon(
              key: const Key('new_chat_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              ),
              onPressed: () {
                ref.read(chatProvider.notifier).startNewChat();
                Navigator.of(context).pop();
              },
              icon: const Icon(Icons.add_comment_outlined, size: 20),
              label: Text(l10n?.chatNewChat ?? 'New chat'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: sessionsAsync.when(
          loading: () => LoadingView(
            key: const Key('chat_sessions_loading'),
            message: l10n?.chatSessionsLoading ?? 'Loading past chats...',
          ),
          error: (err, _) => ErrorStateView(
            key: const Key('chat_sessions_error'),
            message: l10n?.chatSessionsError ??
                'Could not load past chats. Please try again.',
            onRetry: () => ref.read(chatSessionsProvider.notifier).refresh(),
            retryLabel: l10n?.retry ?? 'Retry',
            retryButtonKey: const Key('chat_sessions_retry_button'),
          ),
          data: (state) {
            if (state.sessions.isEmpty) {
              return EmptyStateView(
                key: const Key('chat_sessions_empty'),
                icon: Icons.history_rounded,
                title: l10n?.chatSessionsEmptyTitle ?? 'No past chats yet',
                message: l10n?.chatSessionsEmptySubtitle ??
                    'Start a new chat to ask Sheba AI a health question.',
                actionLabel: l10n?.chatNewChat ?? 'New chat',
                actionIcon: Icons.add_comment_outlined,
                actionButtonKey:
                    const Key('chat_sessions_empty_new_chat_button'),
                onAction: () {
                  ref.read(chatProvider.notifier).startNewChat();
                  Navigator.of(context).pop();
                },
              );
            }

            return RefreshIndicator(
              onRefresh: () =>
                  ref.read(chatSessionsProvider.notifier).refresh(),
              child: ListView.separated(
                key: const Key('chat_sessions_list'),
                padding: const EdgeInsets.all(AppSpacing.lg),
                itemCount: state.sessions.length + (state.hasMore ? 1 : 0),
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, index) {
                  if (index >= state.sessions.length) {
                    return Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          key: const Key('chat_sessions_load_more_button'),
                          onPressed: state.isLoadingMore
                              ? null
                              : () => ref
                                  .read(chatSessionsProvider.notifier)
                                  .loadMore(),
                          icon: state.isLoadingMore
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.expand_more_rounded),
                          label: Text(
                            l10n?.loadMoreAlerts ?? 'Load more',
                          ),
                        ),
                      ),
                    );
                  }

                  final session = state.sessions[index];
                  final isSelected = session.id == activeSessionId;
                  return _SessionTile(
                    session: session,
                    isSelected: isSelected,
                    locale: locale,
                    l10n: l10n,
                    onTap: () {
                      ref.read(chatProvider.notifier).openSession(session.id);
                      Navigator.of(context).pop();
                    },
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

String _formatRelativeDate(
  String iso, {
  required String locale,
  AppLocalizations? l10n,
}) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) {
    return formatReadingDateTime(iso, locale: locale);
  }
  final dt = parsed.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final targetDay = DateTime(dt.year, dt.month, dt.day);
  final diffDays = today.difference(targetDay).inDays;

  if (diffDays == 0) {
    final todayLabel = l10n?.relativeDateToday ?? 'Today';
    return '$todayLabel, ${formatReadingTime(dt, locale: locale)}';
  }
  if (diffDays == 1) {
    final yesterdayLabel = l10n?.relativeDateYesterday ?? 'Yesterday';
    return '$yesterdayLabel, ${formatReadingTime(dt, locale: locale)}';
  }
  if (diffDays >= 2 && diffDays < 7) {
    final localizedDays = localizeDigits('$diffDays', locale);
    return l10n?.relativeDateDaysAgo(localizedDays) ?? '$diffDays days ago';
  }
  return formatReadingDateTime(iso, locale: locale);
}

class _SessionTile extends StatelessWidget {
  final ChatSessionItemModel session;
  final bool isSelected;
  final String locale;
  final AppLocalizations? l10n;
  final VoidCallback onTap;

  const _SessionTile({
    required this.session,
    required this.isSelected,
    required this.locale,
    required this.l10n,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final untitledLabel = l10n?.chatUntitledSession ?? 'Conversation';
    final title =
        session.title.trim().isNotEmpty ? session.title : untitledLabel;
    final dateStr = _formatRelativeDate(
      session.updatedAt,
      locale: locale,
      l10n: l10n,
    );
    final countLabel = session.messageCount > 0
        ? (l10n?.chatSessionMessageCount(
                localizeDigits('${session.messageCount}', locale),
              ) ??
            '${session.messageCount} messages')
        : '';
    final subtitleParts = [
      if (dateStr.isNotEmpty) dateStr,
      if (countLabel.isNotEmpty) countLabel,
    ];
    final subtitleText = subtitleParts.join(' • ');

    final normalizedSeverity = session.lastSeverity?.trim().toLowerCase();
    final Widget? severityChip;
    if (normalizedSeverity == 'red') {
      severityChip = StatusChip(
        label: l10n?.chatSessionSeverityUrgent ?? 'Urgent',
        variant: StatusChipVariant.danger,
        icon: Icons.emergency_rounded,
      );
    } else if (normalizedSeverity == 'yellow') {
      severityChip = StatusChip(
        label: l10n?.chatSessionSeverityCaution ?? 'Doctor advised',
        variant: StatusChipVariant.warning,
        icon: Icons.medical_information_outlined,
      );
    } else {
      severityChip = null;
    }

    return AppCard(
      key: Key('chat_session_tile_${session.id}'),
      onTap: onTap,
      backgroundColor: isSelected
          ? colorScheme.primaryContainer.withValues(alpha: 0.45)
          : null,
      borderColor: isSelected ? colorScheme.primary : null,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isSelected
                  ? colorScheme.primaryContainer
                  : colorScheme.surfaceContainerHighest,
              borderRadius: AppRadius.buttonBorder,
            ),
            child: Icon(
              isSelected
                  ? Icons.chat_bubble_rounded
                  : Icons.chat_bubble_outline_rounded,
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
              size: 22,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitleText.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    subtitleText,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (severityChip != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  severityChip,
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Icon(
            Icons.chevron_right_rounded,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
