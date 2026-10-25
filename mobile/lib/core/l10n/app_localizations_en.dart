// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'ShebaBondhu';

  @override
  String get welcome => 'Welcome to ShebaBondhu';

  @override
  String get checkBackend => 'Check backend';

  @override
  String get digitalHealthAssistant => 'Digital Health Assistant';

  @override
  String get signOut => 'Sign out';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get continueButton => 'Continue';

  @override
  String get loading => 'Please wait...';

  @override
  String get errorOccurred => 'An error occurred';

  @override
  String get retry => 'Retry';

  @override
  String get loginTitle => 'Sign in to ShebaBondhu';

  @override
  String get loginSubtitle => 'Care and medicine tracking for your family';

  @override
  String get emailLabel => 'Email';

  @override
  String get emailHint => 'Enter your email address';

  @override
  String get emailRequired => 'Email is required';

  @override
  String get emailInvalid => 'Please enter a valid email address';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordHint => 'Enter your password';

  @override
  String get passwordRequired => 'Password is required';

  @override
  String get passwordMinLength => 'Password must be at least 6 characters';

  @override
  String get confirmPasswordLabel => 'Confirm password';

  @override
  String get confirmPasswordHint => 'Re-enter your password';

  @override
  String get confirmPasswordRequired => 'Please confirm your password';

  @override
  String get passwordsDoNotMatch => 'Passwords do not match';

  @override
  String get signInButton => 'Sign in';

  @override
  String get signUpButton => 'Create account';

  @override
  String get dontHaveAccount => 'Don\'t have an account? Sign up';

  @override
  String get alreadyHaveAccount => 'Already have an account? Sign in';

  @override
  String get orDivider => 'OR';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get authFailed =>
      'Authentication failed. Please check your credentials.';

  @override
  String get emailAlreadyInUse =>
      'This email address is already in use. Please sign in instead.';

  @override
  String get invalidCredential =>
      'Invalid email or password. Please verify and try again.';

  @override
  String get wrongPassword => 'Wrong password. Please try again.';

  @override
  String get userNotFound =>
      'No user found with this email. Please create an account.';

  @override
  String get weakPassword =>
      'Password is too weak. Please use at least 6 characters.';

  @override
  String get networkRequestFailed =>
      'Network connection error. Please check your internet connection.';

  @override
  String get googleSignInFailed => 'Google sign-in failed. Please try again.';

  @override
  String get googleSignInCancelled => 'Google sign-in was cancelled.';

  @override
  String get cannotReachServer => 'Cannot reach the server';

  @override
  String get serverErrorDetails =>
      'Unable to connect to the backend server. Please verify the server is running and retry.';

  @override
  String get registerTitle => 'Create your account';

  @override
  String get registerSubtitle => 'Step 1 of 2: Basic Information';

  @override
  String get fullNameLabel => 'Full Name';

  @override
  String get fullNameHint => 'Enter your full name';

  @override
  String get nameRequired => 'Name is required';

  @override
  String get dobLabel => 'Date of Birth';

  @override
  String get dobHint => 'YYYY-MM-DD';

  @override
  String get dobRequired => 'Date of birth is required';

  @override
  String get dobMustBeInPast => 'Date of birth must be in the past';

  @override
  String get genderLabel => 'Gender';

  @override
  String get genderMale => 'Male';

  @override
  String get genderFemale => 'Female';

  @override
  String get genderOther => 'Other';

  @override
  String get genderRequired => 'Please select a gender';

  @override
  String get roleLabel => 'Select your role';

  @override
  String get rolePatient => 'Patient';

  @override
  String get rolePatientDesc => 'I need care and medicine tracking';

  @override
  String get roleGuardian => 'Guardian';

  @override
  String get roleGuardianDesc => 'I care for an elderly family member';

  @override
  String get roleDoctor => 'Doctor';

  @override
  String get roleDoctorDesc => 'I am a registered medical practitioner';

  @override
  String get roleRequired => 'Please select your role';

  @override
  String get languageLabel => 'Preferred Language';

  @override
  String get languageBn => 'বাংলা (Bangla)';

  @override
  String get languageEn => 'English';

  @override
  String get phoneLabel => 'Phone Number (Optional)';

  @override
  String get phoneHint => '+88017XXXXXXXX';

  @override
  String get consentTitle => 'Data Use & Privacy Consent';

  @override
  String get consentSubtitle =>
      'Please review how ShebaBondhu handles and protects your health data before proceeding.';

  @override
  String get consentPoint1Title => 'Data Use & Storage';

  @override
  String get consentPoint1Desc =>
      'We only collect necessary health information (medicines, readings) to provide personalized dose reminders and care assistance.';

  @override
  String get consentPoint2Title => 'AI is Guidance, Not Diagnosis';

  @override
  String get consentPoint2Desc =>
      'Sheba AI provides helpful triage guidance and reminders. It is NOT a substitute for professional medical advice or emergency services.';

  @override
  String get consentPoint3Title => 'Family Sharing with Permission Only';

  @override
  String get consentPoint3Desc =>
      'Your health information and alerts are only shared with family members or guardians whom you explicitly invite or approve.';

  @override
  String get consentCheckboxLabel =>
      'I have read, understood, and agree to the data use terms and guidelines above.';

  @override
  String get consentAgreeButton => 'I Agree & Continue';

  @override
  String get consentRequiredNotice =>
      'You must agree to the terms to continue using the application.';

  @override
  String homeGreeting(String name) {
    return 'Hello, $name!';
  }

  @override
  String homeRole(String role) {
    return 'Role: $role';
  }

  @override
  String get homeLoggedInNotice =>
      'You are successfully signed in to ShebaBondhu.';

  @override
  String verificationEmailSent(String email) {
    return 'Verification email sent to $email. Check your spam folder too.';
  }

  @override
  String get verificationEmailFailed =>
      'Failed to send verification email. Please try again.';

  @override
  String get pleaseVerifyEmail => 'Please verify your email';

  @override
  String get resendEmail => 'Resend';

  @override
  String resendEmailCountdown(String seconds) {
    return 'Resend (${seconds}s)';
  }

  @override
  String get iVerified => 'I verified';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get verifyEmailTitle => 'Verify Your Email';

  @override
  String verifyEmailDescription(String email) {
    return 'A verification link has been sent to $email. Please verify your email before accessing the home page.';
  }

  @override
  String get emailNotVerifiedYet =>
      'Email is not verified yet. Please click the link sent to your email, or tap Resend.';
}
