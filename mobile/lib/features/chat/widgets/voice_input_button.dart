import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';

class VoiceInputButton extends StatefulWidget {
  final bool isListening;
  final bool isInitializing;
  final bool enabled;
  final String startTooltip;
  final String stopTooltip;
  final VoidCallback onPressed;

  const VoiceInputButton({
    super.key,
    required this.isListening,
    required this.isInitializing,
    required this.enabled,
    required this.startTooltip,
    required this.stopTooltip,
    required this.onPressed,
  });

  @override
  State<VoiceInputButton> createState() => _VoiceInputButtonState();
}

class _VoiceInputButtonState extends State<VoiceInputButton>
    with SingleTickerProviderStateMixin {
  static const double _buttonSize = 48;

  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant VoiceInputButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isListening != widget.isListening) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.isListening) {
      _pulseController.repeat(reverse: true);
    } else {
      _pulseController.stop();
      _pulseController.reset();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (widget.isInitializing) {
      return SizedBox(
        width: _buttonSize,
        height: _buttonSize,
        child: IconButton.filledTonal(
          key: const Key('chat_voice_button'),
          onPressed: null,
          tooltip: widget.startTooltip,
          icon: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
        ),
      );
    }

    if (widget.isListening) {
      return Semantics(
        liveRegion: true,
        label: widget.stopTooltip,
        child: SizedBox(
          width: _buttonSize,
          height: _buttonSize,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, _) {
                  final scale = 1.0 + (_pulseController.value * 0.24);
                  final alpha = 0.34 - (_pulseController.value * 0.2);
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      key: const Key('voice_pulse_ring'),
                      width: _buttonSize,
                      height: _buttonSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: theme.colorScheme.error.withValues(alpha: alpha),
                      ),
                    ),
                  );
                },
              ),
              SizedBox(
                width: _buttonSize,
                height: _buttonSize,
                child: IconButton.filled(
                  key: const Key('chat_voice_button'),
                  style: IconButton.styleFrom(
                    backgroundColor: theme.colorScheme.error,
                    foregroundColor: theme.colorScheme.onError,
                  ),
                  onPressed: widget.enabled ? widget.onPressed : null,
                  tooltip: widget.stopTooltip,
                  iconSize: 24,
                  icon: const Icon(Icons.stop_rounded),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      width: _buttonSize,
      height: _buttonSize,
      child: IconButton.filledTonal(
        key: const Key('chat_voice_button'),
        onPressed: widget.enabled ? widget.onPressed : null,
        tooltip: widget.startTooltip,
        iconSize: 24,
        icon: const Icon(Icons.mic_rounded),
      ),
    );
  }
}

class VoiceListeningBanner extends StatefulWidget {
  final String label;

  const VoiceListeningBanner({
    super.key,
    required this.label,
  });

  @override
  State<VoiceListeningBanner> createState() => _VoiceListeningBannerState();
}

class _VoiceListeningBannerState extends State<VoiceListeningBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dotController;

  @override
  void initState() {
    super.initState();
    _dotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _dotController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('voice_listening_indicator'),
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer,
          borderRadius: AppRadius.buttonBorder,
          border: Border.all(
            color: theme.colorScheme.error.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            AnimatedBuilder(
              animation: _dotController,
              builder: (context, _) {
                final opacity = 0.45 + (_dotController.value * 0.55);
                return Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.colorScheme.error.withValues(alpha: opacity),
                  ),
                );
              },
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(
              Icons.graphic_eq_rounded,
              size: 18,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                widget.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
