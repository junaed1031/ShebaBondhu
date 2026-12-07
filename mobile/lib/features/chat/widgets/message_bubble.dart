import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final String locale;
  final String copiedNotice;
  final String copyTooltip;
  final String? interactionInfoLabel;

  const MessageBubble({
    super.key,
    required this.message,
    required this.locale,
    required this.copiedNotice,
    required this.copyTooltip,
    this.interactionInfoLabel,
  });

  Future<void> _copyMessage(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: message.content));
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(copiedNotice),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.isUser;
    final isInteractionInfo = message.isInteractionAnswer;
    final appColors = context.appColors;
    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.82;
    final parsedDt = parseReadingMeasuredAtDhaka(message.createdAt);
    final timeLabel = parsedDt != null
        ? formatReadingTime(parsedDt, locale: locale)
        : '';

    final bubbleColor = isUser
        ? theme.colorScheme.primary
        : isInteractionInfo
            ? appColors.infoContainer
            : theme.colorScheme.surfaceContainerHigh;
    final textColor = isUser
        ? theme.colorScheme.onPrimary
        : isInteractionInfo
            ? appColors.onInfoContainer
            : theme.colorScheme.onSurface;
    final timeColor = isUser
        ? theme.colorScheme.onPrimary.withValues(alpha: 0.78)
        : isInteractionInfo
            ? appColors.onInfoContainer.withValues(alpha: 0.78)
            : theme.colorScheme.onSurfaceVariant;
    final borderColor = isInteractionInfo
        ? appColors.info.withValues(alpha: 0.45)
        : theme.colorScheme.outlineVariant.withValues(alpha: 0.6);

    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(AppRadius.card),
      topRight: const Radius.circular(AppRadius.card),
      bottomLeft: Radius.circular(isUser ? AppRadius.card : AppSpacing.xs),
      bottomRight: Radius.circular(isUser ? AppSpacing.xs : AppRadius.card),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Align(
        key: Key('message_bubble_align_${message.id}'),
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxBubbleWidth,
            minHeight: 48,
          ),
          child: Semantics(
            hint: copyTooltip,
            child: SelectionArea(
              child: Material(
                color: bubbleColor,
                shape: RoundedRectangleBorder(
                  borderRadius: borderRadius,
                  side: isUser
                      ? BorderSide.none
                      : BorderSide(color: borderColor),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('message_bubble_${message.id}'),
                  onLongPress: () => _copyMessage(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: isUser
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isInteractionInfo) ...[
                          SelectionContainer.disabled(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  key: Key('interaction_info_icon_${message.id}'),
                                  size: 18,
                                  color: appColors.info,
                                ),
                                if (interactionInfoLabel != null &&
                                    interactionInfoLabel!.isNotEmpty) ...[
                                  const SizedBox(width: AppSpacing.xs),
                                  Flexible(
                                    child: Text(
                                      interactionInfoLabel!,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                        color: appColors.onInfoContainer,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                        Text(
                          message.content,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            height: 1.55,
                            color: textColor,
                          ),
                        ),
                        if (timeLabel.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          SelectionContainer.disabled(
                            child: Text(
                              timeLabel,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: timeColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TypingIndicatorBubble extends StatefulWidget {
  final String label;

  const TypingIndicatorBubble({
    super.key,
    required this.label,
  });

  @override
  State<TypingIndicatorBubble> createState() => _TypingIndicatorBubbleState();
}

class _TypingIndicatorBubbleState extends State<TypingIndicatorBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _dotPhase(int index) {
    final shifted = (_controller.value - (index * 0.18)) % 1.0;
    return 0.5 - 0.5 * math.cos(shifted * 2 * math.pi);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const borderRadius = BorderRadius.only(
      topLeft: Radius.circular(AppRadius.card),
      topRight: Radius.circular(AppRadius.card),
      bottomLeft: Radius.circular(AppSpacing.xs),
      bottomRight: Radius.circular(AppRadius.card),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Align(
        key: const Key('chat_typing_indicator'),
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: borderRadius,
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (index) {
                      final t = _dotPhase(index);
                      final scale = 0.72 + (t * 0.28);
                      final alpha = 0.35 + (t * 0.65);
                      return Padding(
                        padding: EdgeInsets.only(
                          right: index < 2 ? AppSpacing.xs : 0,
                        ),
                        child: Transform.scale(
                          scale: scale,
                          child: Container(
                            width: AppSpacing.sm,
                            height: AppSpacing.sm,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: theme.colorScheme.primary
                                  .withValues(alpha: alpha),
                            ),
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),
              const SizedBox(width: AppSpacing.md),
              Flexible(
                child: Text(
                  widget.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
