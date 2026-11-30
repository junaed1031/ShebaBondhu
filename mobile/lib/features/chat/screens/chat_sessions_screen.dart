import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/providers/chat_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

class ChatSessionsScreen extends ConsumerWidget {
  const ChatSessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = l10n?.localeName ?? 'bn';
    final sessionsAsync = ref.watch(chatSessionsProvider);
    final activeSessionId = ref.watch(
      chatProvider.select((s) => s.value?.activeSessionId),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n?.chatSessionsTitle ?? 'Chat History',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
              key: const Key('new_chat_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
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
          loading: () => Center(
            key: const Key('chat_sessions_loading'),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(strokeWidth: 3),
                  const SizedBox(height: 16),
                  Text(
                    l10n?.chatSessionsLoading ?? 'Loading past chats...',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 17,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          error: (err, _) => Center(
            key: const Key('chat_sessions_error'),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 48,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n?.chatSessionsError ??
                        'Could not load past chats. Please try again.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    key: const Key('chat_sessions_retry_button'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(140, 48),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () =>
                        ref.read(chatSessionsProvider.notifier).refresh(),
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(l10n?.retry ?? 'Retry'),
                  ),
                ],
              ),
            ),
          ),
          data: (state) {
            if (state.sessions.isEmpty) {
              return Center(
                key: const Key('chat_sessions_empty'),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.history_rounded,
                        size: 56,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n?.chatSessionsEmptyTitle ?? 'No past chats yet',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n?.chatSessionsEmptySubtitle ??
                            'Start a new chat to ask Sheba AI a health question.',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontSize: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: () =>
                  ref.read(chatSessionsProvider.notifier).refresh(),
              child: ListView.separated(
                key: const Key('chat_sessions_list'),
                padding: const EdgeInsets.all(16),
                itemCount: state.sessions.length + (state.hasMore ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  if (index >= state.sessions.length) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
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
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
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
                    untitledLabel:
                        l10n?.chatUntitledSession ?? 'Conversation',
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

class _SessionTile extends StatelessWidget {
  final ChatSessionItemModel session;
  final bool isSelected;
  final String locale;
  final String untitledLabel;
  final VoidCallback onTap;

  const _SessionTile({
    required this.session,
    required this.isSelected,
    required this.locale,
    required this.untitledLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title =
        session.title.trim().isNotEmpty ? session.title : untitledLabel;
    final dateStr = formatReadingDateTime(session.updatedAt, locale: locale);

    return Material(
      color: isSelected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.55)
          : theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('chat_session_tile_${session.id}'),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSelected
                    ? Icons.chat_bubble_rounded
                    : Icons.chat_bubble_outline_rounded,
                color: isSelected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
                size: 24,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (dateStr.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        dateStr,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
