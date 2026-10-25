import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/config/app_config.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/auth/data/auth_repository.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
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

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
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
              final l10n = AppLocalizations.of(context);
              final displayEmail = user.email ?? email;
              final msg = l10n?.verificationEmailSent(displayEmail) ??
                  'Verification email sent to $displayEmail. Check your spam folder too.';
              _showInfoSnackBar(msg);
            }
          } catch (verifyError) {
            debugPrint('Failed to send verification email: $verifyError');
            if (mounted) {
              final l10n = AppLocalizations.of(context);
              final msg = l10n?.verificationEmailFailed ??
                  'Failed to send verification email. Please try again.';
              _showErrorSnackBar(msg);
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
      debugPrint('Google sign-in FirebaseAuthException [${e.code}]: ${e.message}\n$st');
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
        final l10n = AppLocalizations.of(context);
        final message = l10n?.googleSignInFailed ?? 'Google sign-in failed. Please try again.';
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
    final l10n = AppLocalizations.of(context);
    switch (e.code) {
      case 'user-not-found':
        return l10n?.userNotFound ?? 'No user found with this email.';
      case 'wrong-password':
        return l10n?.wrongPassword ?? 'Wrong password. Please try again.';
      case 'invalid-credential':
        return l10n?.invalidCredential ?? 'Invalid email or password.';
      case 'email-already-in-use':
        return l10n?.emailAlreadyInUse ?? 'This email address is already in use.';
      case 'weak-password':
        return l10n?.weakPassword ?? 'Password is too weak. Please use at least 6 characters.';
      case 'network-request-failed':
        return l10n?.networkRequestFailed ?? 'Network connection error. Please check your connection.';
      default:
        return e.message ?? (l10n?.authFailed ?? 'Authentication failed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);

    // Listen to session state errors to trigger SnackBar
    ref.listen<SessionState>(sessionProvider, (prev, next) {
      if (next.status == SessionStatus.serverError &&
          prev?.status != SessionStatus.serverError) {
        final message = l10n?.cannotReachServer ?? 'Cannot reach the server';
        _showErrorSnackBar(message);
      }
    });

    // Full-screen loading while resolving session after sign-in
    if (session.status == SessionStatus.loading && session.firebaseUser != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n?.appName ?? 'ShebaBondhu'),
        ),
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 24),
                Text(
                  l10n?.loading ?? 'Please wait...',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Full-screen error state with retry if server cannot be reached
    if (session.status == SessionStatus.serverError && session.firebaseUser != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n?.appName ?? 'ShebaBondhu'),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout_rounded),
              tooltip: l10n?.signOut ?? 'Sign out',
              onPressed: () => ref.read(sessionProvider.notifier).signOut(),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  key: const Key('login_server_error_container'),
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: theme.colorScheme.error.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.cloud_off_rounded,
                        color: theme.colorScheme.error,
                        size: 48,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n?.cannotReachServer ?? 'Cannot reach the server',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        session.errorMessage?.isNotEmpty == true
                            ? session.errorMessage!
                            : (l10n?.serverErrorDetails ??
                                'Unable to connect to the backend server. Please verify the server is running and retry.'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        key: const Key('login_retry_button'),
                        onPressed: () =>
                            ref.read(sessionProvider.notifier).retry(),
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(l10n?.retry ?? 'Retry'),
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.error,
                          foregroundColor: theme.colorScheme.onError,
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('login_error_signout_button'),
                        onPressed: () =>
                            ref.read(sessionProvider.notifier).signOut(),
                        icon: const Icon(Icons.logout_rounded),
                        label: Text(l10n?.signOut ?? 'Sign out'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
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

    final title = _isSignUp
        ? (l10n?.signUpButton ?? 'Create account')
        : (l10n?.loginTitle ?? 'Sign in to ShebaBondhu');
    final submitButtonText = _isSignUp
        ? (l10n?.signUpButton ?? 'Create account')
        : (l10n?.signInButton ?? 'Sign in');
    final toggleButtonText = _isSignUp
        ? (l10n?.alreadyHaveAccount ?? 'Already have an account? Sign in')
        : (l10n?.dontHaveAccount ?? "Don't have an account? Sign up");

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.appName ?? 'ShebaBondhu'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.health_and_safety_rounded,
                    size: 64,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n?.loginSubtitle ??
                        'Care and medicine tracking for your family',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Server Error Box with Retry


                  // General Inline Error Banner
                  if (_errorMessage != null) ...[
                    Container(
                      key: const Key('login_error_banner'),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: theme.colorScheme.error,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onErrorContainer,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Email & Password Form
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Email Field
                        TextFormField(
                          key: const Key('login_email_field'),
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: l10n?.emailLabel ?? 'Email',
                            hintText: l10n?.emailHint ?? 'Enter your email',
                            prefixIcon: const Icon(Icons.email_outlined),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return l10n?.emailRequired ?? 'Email is required';
                            }
                            final emailRegex =
                                RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                            if (!emailRegex.hasMatch(value.trim())) {
                              return l10n?.emailInvalid ??
                                  'Please enter a valid email address';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        // Password Field
                        TextFormField(
                          key: const Key('login_password_field'),
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          decoration: InputDecoration(
                            labelText: l10n?.passwordLabel ?? 'Password',
                            hintText:
                                l10n?.passwordHint ?? 'Enter your password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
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
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return l10n?.passwordRequired ??
                                  'Password is required';
                            }
                            if (value.length < 6) {
                              return l10n?.passwordMinLength ??
                                  'Password must be at least 6 characters';
                            }
                            return null;
                          },
                        ),
                        if (_isSignUp) ...[
                          const SizedBox(height: 16),
                          // Confirm Password Field
                          TextFormField(
                            key: const Key('login_confirm_password_field'),
                            controller: _confirmPasswordController,
                            obscureText: _obscureConfirmPassword,
                            decoration: InputDecoration(
                              labelText: l10n?.confirmPasswordLabel ??
                                  'Confirm password',
                              hintText: l10n?.confirmPasswordHint ??
                                  'Re-enter your password',
                              prefixIcon:
                                  const Icon(Icons.lock_reset_rounded),
                              suffixIcon: IconButton(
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
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: (value) {
                              if (!_isSignUp) return null;
                              if (value == null || value.isEmpty) {
                                return l10n?.confirmPasswordRequired ??
                                    'Please confirm your password';
                              }
                              if (value != _passwordController.text) {
                                return l10n?.passwordsDoNotMatch ??
                                    'Passwords do not match';
                              }
                              return null;
                            },
                          ),
                        ],
                        const SizedBox(height: 24),

                        // Submit Button
                        FilledButton(
                          key: const Key('login_submit_button'),
                          onPressed: _isLoading
                              ? null
                              : _submitEmailPassword,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  submitButtonText,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 12),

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
                  const SizedBox(height: 16),

                  // OR Divider
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Text(
                          l10n?.orDivider ?? 'OR',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Google Sign In Button
                  OutlinedButton.icon(
                    key: const Key('login_google_button'),
                    onPressed: _isLoading
                        ? null
                        : _signInWithGoogle,
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 28),
                    label: Text(
                      l10n?.continueWithGoogle ?? 'Continue with Google',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),

                  // Debug Mode API URL
                  if (kDebugMode) ...[
                    const SizedBox(height: 28),
                    Text(
                      'API: ${AppConfig.apiBaseUrl}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                        fontSize: 11,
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
