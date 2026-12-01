import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/config/app_config.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/data/auth_repository.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const double _maxContentWidth = 480;

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isSignUp = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  AppLocalizations _l10n(BuildContext context) {
    return AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('bn'));
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    final appColors = AppColors.of(context);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: appColors.onDanger,
              ),
        ),
        backgroundColor: appColors.danger,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showInfoSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _submitEmailPassword() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final authRepo = ref.read(authRepositoryProvider);
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      if (_isSignUp) {
        final credential = await authRepo.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        final user = credential.user ?? authRepo.currentUser;
        if (user != null) {
          try {
            await user.sendEmailVerification();
            if (mounted) {
              final l10n = _l10n(context);
              final displayEmail = user.email ?? email;
              _showInfoSnackBar(l10n.verificationEmailSent(displayEmail));
            }
          } catch (verifyError) {
            debugPrint('Failed to send verification email: $verifyError');
            if (mounted) {
              final l10n = _l10n(context);
              _showErrorSnackBar(l10n.verificationEmailFailed);
            }
          }
        }
      } else {
        await authRepo.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      }
    } on FirebaseAuthException catch (e, st) {
      debugPrint('FirebaseAuthException [${e.code}]: ${e.message}\n$st');
      if (mounted) {
        final message = _getFirebaseErrorMessage(e);
        setState(() {
          _errorMessage = message;
        });
        _showErrorSnackBar(message);
      }
    } catch (e, st) {
      debugPrint('Auth unexpected exception: $e\n$st');
      if (mounted) {
        final message = e.toString();
        setState(() {
          _errorMessage = message;
        });
        _showErrorSnackBar(message);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final authRepo = ref.read(authRepositoryProvider);

    try {
      final credential = await authRepo.signInWithGoogle();
      if (credential == null) {
        debugPrint('Google sign-in was cancelled or aborted');
      }
    } on FirebaseAuthException catch (e, st) {
      debugPrint(
          'Google sign-in FirebaseAuthException [${e.code}]: ${e.message}\n$st');
      if (mounted) {
        final message = _getFirebaseErrorMessage(e);
        setState(() {
          _errorMessage = message;
        });
        _showErrorSnackBar(message);
      }
    } catch (e, st) {
      debugPrint('Google sign-in unexpected exception: $e\n$st');
      if (mounted) {
        final l10n = _l10n(context);
        final message = l10n.googleSignInFailed;
        setState(() {
          _errorMessage = '$message ($e)';
        });
        _showErrorSnackBar(message);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _getFirebaseErrorMessage(FirebaseAuthException e) {
    final l10n = _l10n(context);
    switch (e.code) {
      case 'user-not-found':
        return l10n.userNotFound;
      case 'wrong-password':
        return l10n.wrongPassword;
      case 'invalid-credential':
        return l10n.invalidCredential;
      case 'email-already-in-use':
        return l10n.emailAlreadyInUse;
      case 'weak-password':
        return l10n.weakPassword;
      case 'network-request-failed':
        return l10n.networkRequestFailed;
      default:
        return e.message ?? l10n.authFailed;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = _l10n(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final session = ref.watch(sessionProvider);

    // Listen to session state errors to trigger SnackBar
    ref.listen<SessionState>(sessionProvider, (prev, next) {
      if (next.status == SessionStatus.serverError &&
          prev?.status != SessionStatus.serverError) {
        _showErrorSnackBar(l10n.cannotReachServer);
      }
    });

    // Full-screen loading while resolving session after sign-in
    if (session.status == SessionStatus.loading &&
        session.firebaseUser != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.appName),
        ),
        body: SafeArea(
          child: LoadingView(message: l10n.loading),
        ),
      );
    }

    // Full-screen error state with retry if server cannot be reached
    if (session.status == SessionStatus.serverError &&
        session.firebaseUser != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.appName),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout_rounded),
              tooltip: l10n.signOut,
              onPressed: () => ref.read(sessionProvider.notifier).signOut(),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                child: AppCard(
                  key: const Key('login_server_error_container'),
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  borderColor: appColors.danger.withValues(alpha: 0.35),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ErrorStateView(
                        padding: EdgeInsets.zero,
                        icon: Icons.cloud_off_rounded,
                        title: l10n.cannotReachServer,
                        message: session.errorMessage?.isNotEmpty == true
                            ? session.errorMessage!
                            : l10n.serverErrorDetails,
                        retryLabel: l10n.retry,
                        retryButtonKey: const Key('login_retry_button'),
                        onRetry: () =>
                            ref.read(sessionProvider.notifier).retry(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      OutlinedButton.icon(
                        key: const Key('login_error_signout_button'),
                        onPressed: () =>
                            ref.read(sessionProvider.notifier).signOut(),
                        icon: const Icon(Icons.logout_rounded),
                        label: Text(l10n.signOut),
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

    final title = _isSignUp ? l10n.signUpButton : l10n.loginTitle;
    final submitButtonText =
        _isSignUp ? l10n.signUpButton : l10n.signInButton;
    final toggleButtonText =
        _isSignUp ? l10n.alreadyHaveAccount : l10n.dontHaveAccount;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxContentWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Brand Logo & App Name + Tagline
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: AppRadius.buttonBorder,
                        ),
                        child: Icon(
                          Icons.health_and_safety_rounded,
                          size: 32,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Flexible(
                        child: Text(
                          l10n.appName,
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    l10n.loginSubtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Friendly Inline Error Banner
                  if (_errorMessage != null) ...[
                    Container(
                      key: const Key('login_error_banner'),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: appColors.dangerContainer,
                        borderRadius: AppRadius.buttonBorder,
                        border: Border.all(
                          color: appColors.danger.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: appColors.danger,
                            size: 20,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: appColors.onDangerContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],

                  // Email & Password Form Card
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          // Email Field
                          TextFormField(
                            key: const Key('login_email_field'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: l10n.emailLabel,
                              hintText: l10n.emailHint,
                              prefixIcon: const Icon(Icons.email_outlined),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return l10n.emailRequired;
                              }
                              final emailRegex =
                                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                              if (!emailRegex.hasMatch(value.trim())) {
                                return l10n.emailInvalid;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // Password Field
                          TextFormField(
                            key: const Key('login_password_field'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            textInputAction: _isSignUp
                                ? TextInputAction.next
                                : TextInputAction.done,
                            decoration: InputDecoration(
                              labelText: l10n.passwordLabel,
                              hintText: l10n.passwordHint,
                              prefixIcon:
                                  const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? l10n.showPassword
                                    : l10n.hidePassword,
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return l10n.passwordRequired;
                              }
                              if (value.length < 6) {
                                return l10n.passwordMinLength;
                              }
                              return null;
                            },
                          ),
                          if (_isSignUp) ...[
                            const SizedBox(height: AppSpacing.md),
                            // Confirm Password Field
                            TextFormField(
                              key: const Key('login_confirm_password_field'),
                              controller: _confirmPasswordController,
                              obscureText: _obscureConfirmPassword,
                              textInputAction: TextInputAction.done,
                              decoration: InputDecoration(
                                labelText: l10n.confirmPasswordLabel,
                                hintText: l10n.confirmPasswordHint,
                                prefixIcon: const Icon(Icons.lock_reset_rounded),
                                suffixIcon: IconButton(
                                  tooltip: _obscureConfirmPassword
                                      ? l10n.showPassword
                                      : l10n.hidePassword,
                                  icon: Icon(
                                    _obscureConfirmPassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _obscureConfirmPassword =
                                          !_obscureConfirmPassword;
                                    });
                                  },
                                ),
                              ),
                              validator: (value) {
                                if (!_isSignUp) return null;
                                if (value == null || value.isEmpty) {
                                  return l10n.confirmPasswordRequired;
                                }
                                if (value != _passwordController.text) {
                                  return l10n.passwordsDoNotMatch;
                                }
                                return null;
                              },
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),

                          // Primary Submit Button
                          PrimaryButton(
                            buttonKey: const Key('login_submit_button'),
                            label: submitButtonText,
                            isLoading: _isLoading,
                            onPressed: _submitEmailPassword,
                          ),
                          const SizedBox(height: AppSpacing.xs),

                          // Toggle Mode Button
                          TextButton(
                            key: const Key('login_toggle_mode_button'),
                            onPressed: _isLoading
                                ? null
                                : () {
                                    setState(() {
                                      _isSignUp = !_isSignUp;
                                      _errorMessage = null;
                                      _confirmPasswordController.clear();
                                    });
                                  },
                            child: Text(toggleButtonText),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // OR Divider
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        child: Text(
                          l10n.orDivider,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Google Sign In Button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('login_google_button'),
                      onPressed: _isLoading ? null : _signInWithGoogle,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                        backgroundColor: colorScheme.surfaceContainerLowest,
                      ),
                      icon: Icon(
                        Icons.g_mobiledata_rounded,
                        size: 28,
                        color: colorScheme.primary,
                      ),
                      label: Text(l10n.continueWithGoogle),
                    ),
                  ),

                  // Debug Mode API URL
                  if (kDebugMode) ...[
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      l10n.debugApiUrl(AppConfig.apiBaseUrl),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.outline,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
