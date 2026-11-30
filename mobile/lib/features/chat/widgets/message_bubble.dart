import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final String locale;
  final String copiedNotice;
  final String copyTooltip;

  const MessageBubble({
    super.key,
    required this.message,
    required this.locale,
    required this.copiedNotice,
    required this.copyTooltip,
  });

  Future<void> _copyMessage(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: message.content));
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          copiedNotice,
          style: const TextStyle(fontSize: 15),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.isUser;
    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.82;
    final parsedDt = parseReadingMeasuredAtDhaka(message.createdAt);
    final timeLabel = parsedDt != null
        ? formatReadingTime(parsedDt, locale: locale)
        : '';

    final bubbleColor = isUser
        ? theme.colorScheme.primary
        : theme.colorScheme.surfaceContainerHigh;
    final textColor =
        isUser ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface;
    final timeColor = isUser
        ? theme.colorScheme.onPrimary.withValues(alpha: 0.82)
        : theme.colorScheme.onSurfaceVariant;

    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(isUser ? 18 : 4),
      bottomRight: Radius.circular(isUser ? 4 : 18),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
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
            child: Material(
              color: bubbleColor,
              shape: RoundedRectangleBorder(
                borderRadius: borderRadius,
                side: isUser
                    ? BorderSide.none
                    : BorderSide(
                        color: theme.colorScheme.outlineVariant
                            .withValues(alpha: 0.6),
                      ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key('message_bubble_${message.id}'),
                onLongPress: () => _copyMessage(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: isUser
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        message.content,
                        style: TextStyle(
                          fontSize: 17,
                          height: 1.45,
                          color: textColor,
                        ),
                      ),
                      if (timeLabel.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          timeLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: timeColor,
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
    );
  }
}

class TypingIndicatorBubble extends StatelessWidget {
  final String label;

  const TypingIndicatorBubble({
    super.key,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Align(
        key: const Key('chat_typing_indicator'),
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(4),
              bottomRight: Radius.circular(18),
            ),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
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
