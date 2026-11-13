import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';

class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}

class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  bool _isLoading = false;
  String? _serverErrorMessage;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  String? _resolveErrorMessage(Object error, AppLocalizations? l10n) {
    if (error is ApiException) {
      final msg = error.message.toLowerCase();
      final code = error.code.toUpperCase();

      if (code == 'RATE_LIMITED' || error.statusCode == 429) {
        return l10n?.errorRateLimited ??
            'Too many failed attempts. Please try again in an hour.';
      }
      if (code == 'ALREADY_CONNECTED' || error.statusCode == 409) {
        return l10n?.errorAlreadyConnected ??
            'You are already connected or have a pending request with this patient.';
      }
      if (code == 'CANNOT_CONNECT_TO_SELF') {
        return l10n?.errorSelfConnect ??
            'You cannot connect to yourself.';
      }
      if (code == 'CODE_NOT_FOUND' || error.statusCode == 404) {
        if (msg.contains('expired')) {
          return l10n?.errorExpiredCode ??
              'This invite code has expired. Please ask the patient for a new code.';
        }
        if (msg.contains('already been used') || msg.contains('used')) {
          return l10n?.errorAlreadyUsedCode ??
              'This invite code has already been used.';
        }
        return l10n?.errorInvalidCode ??
            'Invalid invite code. Please check and try again.';
      }

      return error.message;
    }
    return error.toString();
  }

  Future<void> _submit() async {
    setState(() {
      _serverErrorMessage = null;
    });

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final l10n = AppLocalizations.of(context);
    final rawCode = _codeController.text.trim().toUpperCase();

    try {
      await ref.read(connectProvider.notifier).connect(rawCode);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n?.connectSuccess ??
                  'Connection request sent successfully',
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      if (mounted) {
        final errText = _resolveErrorMessage(e, l10n);
        setState(() {
          _serverErrorMessage = errText;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.connectScreenTitle ?? 'Connect with Patient'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.person_add_alt_1_rounded,
                      size: 56,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  l10n?.connectScreenTitle ?? 'Connect with Patient',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n?.connectScreenSubtitle ??
                      'Enter the 8-character invite code provided by the patient.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                TextFormField(
                  key: const Key('connect_invite_code_input'),
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    UpperCaseTextFormatter(),
                    LengthLimitingTextInputFormatter(8),
                    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                  ],
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    letterSpacing: 4.0,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    labelText: l10n?.inviteCodeLabel ?? 'Invite Code',
                    hintText: l10n?.inviteCodeHint ?? 'e.g. A7X9K2BM',
                    helperText: l10n?.inviteCodeLength ?? 'Invite code must be 8 characters',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    prefixIcon: const Icon(Icons.key_rounded),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 18,
                      horizontal: 16,
                    ),
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) {
                      return l10n?.inviteCodeRequired ?? 'Invite code is required';
                    }
                    if (text.length != 8) {
                      return l10n?.inviteCodeLength ?? 'Invite code must be 8 characters';
                    }
                    return null;
                  },
                  onFieldSubmitted: (_) => _submit(),
                ),
                if (_serverErrorMessage != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    key: const Key('connect_error_banner'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 22,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _serverErrorMessage!,
                            key: const Key('connect_error_text'),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onErrorContainer,
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 32),
                FilledButton.icon(
                  key: const Key('connect_submit_button'),
                  onPressed: _isLoading ? null : _submit,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.link_rounded),
                  label: Text(
                    _isLoading
                        ? (l10n?.connecting ?? 'Connecting...')
                        : (l10n?.connectButton ?? 'Connect'),
                    style: const TextStyle(fontSize: 17),
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

