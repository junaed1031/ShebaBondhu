import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('bn'),
    Locale('en'),
  ];

  /// Application title
  ///
  /// In en, this message translates to:
  /// **'ShebaBondhu'**
  String get appName;

  /// Welcome message displayed on the home screen
  ///
  /// In en, this message translates to:
  /// **'Welcome to ShebaBondhu'**
  String get welcome;

  /// Button text to check backend health status
  ///
  /// In en, this message translates to:
  /// **'Check backend'**
  String get checkBackend;

  /// No description provided for @digitalHealthAssistant.
  ///
  /// In en, this message translates to:
  /// **'Digital Health Assistant'**
  String get digitalHealthAssistant;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @continueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Please wait...'**
  String get loading;

  /// No description provided for @errorOccurred.
  ///
  /// In en, this message translates to:
  /// **'An error occurred'**
  String get errorOccurred;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @seeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to ShebaBondhu'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Care and medicine tracking for your family'**
  String get loginSubtitle;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @emailHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your email address'**
  String get emailHint;

  /// No description provided for @emailRequired.
  ///
  /// In en, this message translates to:
  /// **'Email is required'**
  String get emailRequired;

  /// No description provided for @emailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email address'**
  String get emailInvalid;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @passwordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get passwordHint;

  /// No description provided for @passwordRequired.
  ///
  /// In en, this message translates to:
  /// **'Password is required'**
  String get passwordRequired;

  /// No description provided for @passwordMinLength.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get passwordMinLength;

  /// No description provided for @confirmPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPasswordLabel;

  /// No description provided for @confirmPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Re-enter your password'**
  String get confirmPasswordHint;

  /// No description provided for @confirmPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Please confirm your password'**
  String get confirmPasswordRequired;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsDoNotMatch;

  /// No description provided for @signInButton.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInButton;

  /// No description provided for @signUpButton.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get signUpButton;

  /// No description provided for @dontHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Sign up'**
  String get dontHaveAccount;

  /// No description provided for @alreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get alreadyHaveAccount;

  /// No description provided for @orDivider.
  ///
  /// In en, this message translates to:
  /// **'OR'**
  String get orDivider;

  /// No description provided for @continueWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// No description provided for @authFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed. Please check your credentials.'**
  String get authFailed;

  /// No description provided for @emailAlreadyInUse.
  ///
  /// In en, this message translates to:
  /// **'This email address is already in use. Please sign in instead.'**
  String get emailAlreadyInUse;

  /// No description provided for @invalidCredential.
  ///
  /// In en, this message translates to:
  /// **'Invalid email or password. Please verify and try again.'**
  String get invalidCredential;

  /// No description provided for @wrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password. Please try again.'**
  String get wrongPassword;

  /// No description provided for @userNotFound.
  ///
  /// In en, this message translates to:
  /// **'No user found with this email. Please create an account.'**
  String get userNotFound;

  /// No description provided for @weakPassword.
  ///
  /// In en, this message translates to:
  /// **'Password is too weak. Please use at least 6 characters.'**
  String get weakPassword;

  /// No description provided for @networkRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Network connection error. Please check your internet connection.'**
  String get networkRequestFailed;

  /// No description provided for @googleSignInFailed.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in failed. Please try again.'**
  String get googleSignInFailed;

  /// No description provided for @googleSignInCancelled.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in was cancelled.'**
  String get googleSignInCancelled;

  /// No description provided for @cannotReachServer.
  ///
  /// In en, this message translates to:
  /// **'Cannot reach the server'**
  String get cannotReachServer;

  /// No description provided for @serverErrorDetails.
  ///
  /// In en, this message translates to:
  /// **'Unable to connect to the backend server. Please verify the server is running and retry.'**
  String get serverErrorDetails;

  /// No description provided for @registerTitle.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get registerTitle;

  /// No description provided for @registerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Step 1 of 2: Basic Information'**
  String get registerSubtitle;

  /// No description provided for @fullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get fullNameLabel;

  /// No description provided for @fullNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your full name'**
  String get fullNameHint;

  /// No description provided for @nameRequired.
  ///
  /// In en, this message translates to:
  /// **'Name is required'**
  String get nameRequired;

  /// No description provided for @dobLabel.
  ///
  /// In en, this message translates to:
  /// **'Date of Birth'**
  String get dobLabel;

  /// No description provided for @dobHint.
  ///
  /// In en, this message translates to:
  /// **'YYYY-MM-DD'**
  String get dobHint;

  /// No description provided for @dobRequired.
  ///
  /// In en, this message translates to:
  /// **'Date of birth is required'**
  String get dobRequired;

  /// No description provided for @dobMustBeInPast.
  ///
  /// In en, this message translates to:
  /// **'Date of birth must be in the past'**
  String get dobMustBeInPast;

  /// No description provided for @genderLabel.
  ///
  /// In en, this message translates to:
  /// **'Gender'**
  String get genderLabel;

  /// No description provided for @genderMale.
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get genderMale;

  /// No description provided for @genderFemale.
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get genderFemale;

  /// No description provided for @genderOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get genderOther;

  /// No description provided for @genderRequired.
  ///
  /// In en, this message translates to:
  /// **'Please select a gender'**
  String get genderRequired;

  /// No description provided for @roleLabel.
  ///
  /// In en, this message translates to:
  /// **'Select your role'**
  String get roleLabel;

  /// No description provided for @rolePatient.
  ///
  /// In en, this message translates to:
  /// **'Patient'**
  String get rolePatient;

  /// No description provided for @rolePatientDesc.
  ///
  /// In en, this message translates to:
  /// **'I need care and medicine tracking'**
  String get rolePatientDesc;

  /// No description provided for @roleGuardian.
  ///
  /// In en, this message translates to:
  /// **'Guardian'**
  String get roleGuardian;

  /// No description provided for @roleGuardianDesc.
  ///
  /// In en, this message translates to:
  /// **'I care for an elderly family member'**
  String get roleGuardianDesc;

  /// No description provided for @roleDoctor.
  ///
  /// In en, this message translates to:
  /// **'Doctor'**
  String get roleDoctor;

  /// No description provided for @roleDoctorDesc.
  ///
  /// In en, this message translates to:
  /// **'I am a registered medical practitioner'**
  String get roleDoctorDesc;

  /// No description provided for @roleRequired.
  ///
  /// In en, this message translates to:
  /// **'Please select your role'**
  String get roleRequired;

  /// No description provided for @languageLabel.
  ///
  /// In en, this message translates to:
  /// **'Preferred Language'**
  String get languageLabel;

  /// No description provided for @languageBn.
  ///
  /// In en, this message translates to:
  /// **'বাংলা (Bangla)'**
  String get languageBn;

  /// No description provided for @languageEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @phoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone Number (Optional)'**
  String get phoneLabel;

  /// No description provided for @phoneHint.
  ///
  /// In en, this message translates to:
  /// **'+88017XXXXXXXX'**
  String get phoneHint;

  /// No description provided for @consentTitle.
  ///
  /// In en, this message translates to:
  /// **'Data Use & Privacy Consent'**
  String get consentTitle;

  /// No description provided for @consentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Please review how ShebaBondhu handles and protects your health data before proceeding.'**
  String get consentSubtitle;

  /// No description provided for @consentPoint1Title.
  ///
  /// In en, this message translates to:
  /// **'Data Use & Storage'**
  String get consentPoint1Title;

  /// No description provided for @consentPoint1Desc.
  ///
  /// In en, this message translates to:
  /// **'We only collect necessary health information (medicines, readings) to provide personalized dose reminders and care assistance.'**
  String get consentPoint1Desc;

  /// No description provided for @consentPoint2Title.
  ///
  /// In en, this message translates to:
  /// **'AI is Guidance, Not Diagnosis'**
  String get consentPoint2Title;

  /// No description provided for @consentPoint2Desc.
  ///
  /// In en, this message translates to:
  /// **'Sheba AI provides helpful triage guidance and reminders. It is NOT a substitute for professional medical advice or emergency services.'**
  String get consentPoint2Desc;

  /// No description provided for @consentPoint3Title.
  ///
  /// In en, this message translates to:
  /// **'Family Sharing with Permission Only'**
  String get consentPoint3Title;

  /// No description provided for @consentPoint3Desc.
  ///
  /// In en, this message translates to:
  /// **'Your health information and alerts are only shared with family members or guardians whom you explicitly invite or approve.'**
  String get consentPoint3Desc;

  /// No description provided for @consentCheckboxLabel.
  ///
  /// In en, this message translates to:
  /// **'I have read, understood, and agree to the data use terms and guidelines above.'**
  String get consentCheckboxLabel;

  /// No description provided for @consentAgreeButton.
  ///
  /// In en, this message translates to:
  /// **'I Agree & Continue'**
  String get consentAgreeButton;

  /// No description provided for @consentRequiredNotice.
  ///
  /// In en, this message translates to:
  /// **'You must agree to the terms to continue using the application.'**
  String get consentRequiredNotice;

  /// No description provided for @homeGreeting.
  ///
  /// In en, this message translates to:
  /// **'Hello, {name}!'**
  String homeGreeting(String name);

  /// No description provided for @homeRole.
  ///
  /// In en, this message translates to:
  /// **'Role: {role}'**
  String homeRole(String role);

  /// No description provided for @homeLoggedInNotice.
  ///
  /// In en, this message translates to:
  /// **'You are successfully signed in to ShebaBondhu.'**
  String get homeLoggedInNotice;

  /// Notice informing user that verification email was sent
  ///
  /// In en, this message translates to:
  /// **'Verification email sent to {email}. Check your spam folder too.'**
  String verificationEmailSent(String email);

  /// No description provided for @verificationEmailFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send verification email. Please try again.'**
  String get verificationEmailFailed;

  /// No description provided for @pleaseVerifyEmail.
  ///
  /// In en, this message translates to:
  /// **'Please verify your email'**
  String get pleaseVerifyEmail;

  /// No description provided for @resendEmail.
  ///
  /// In en, this message translates to:
  /// **'Resend'**
  String get resendEmail;

  /// Resend button label during cooldown countdown
  ///
  /// In en, this message translates to:
  /// **'Resend ({seconds}s)'**
  String resendEmailCountdown(String seconds);

  /// No description provided for @iVerified.
  ///
  /// In en, this message translates to:
  /// **'I verified'**
  String get iVerified;

  /// No description provided for @dismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// No description provided for @verifyEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify Your Email'**
  String get verifyEmailTitle;

  /// Explanation on verify email screen
  ///
  /// In en, this message translates to:
  /// **'A verification link has been sent to {email}. Please verify your email to continue.'**
  String verifyEmailDescription(String email);

  /// No description provided for @emailNotVerifiedYet.
  ///
  /// In en, this message translates to:
  /// **'Email is not verified yet. Please click the link sent to your email, or tap Resend.'**
  String get emailNotVerifiedYet;

  /// No description provided for @registerStep2Title.
  ///
  /// In en, this message translates to:
  /// **'Complete Your Profile'**
  String get registerStep2Title;

  /// No description provided for @registerStep2SubtitlePatient.
  ///
  /// In en, this message translates to:
  /// **'Step 2 of 2: Health Profile (Optional)'**
  String get registerStep2SubtitlePatient;

  /// No description provided for @registerStep2SubtitleGuardian.
  ///
  /// In en, this message translates to:
  /// **'Step 2 of 2: Guardian Details'**
  String get registerStep2SubtitleGuardian;

  /// No description provided for @registerStep2SubtitleDoctor.
  ///
  /// In en, this message translates to:
  /// **'Step 2 of 2: Doctor Information'**
  String get registerStep2SubtitleDoctor;

  /// No description provided for @skipForNow.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get skipForNow;

  /// No description provided for @saveAndContinue.
  ///
  /// In en, this message translates to:
  /// **'Save & Continue'**
  String get saveAndContinue;

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get saveChanges;

  /// No description provided for @profileSaved.
  ///
  /// In en, this message translates to:
  /// **'Profile updated successfully'**
  String get profileSaved;

  /// No description provided for @completeProfilePromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Complete your profile'**
  String get completeProfilePromptTitle;

  /// No description provided for @completeProfilePromptSubtitlePatient.
  ///
  /// In en, this message translates to:
  /// **'Add your health info, blood group and emergency contact for better care.'**
  String get completeProfilePromptSubtitlePatient;

  /// No description provided for @completeProfilePromptSubtitleGuardian.
  ///
  /// In en, this message translates to:
  /// **'Add your WhatsApp number to receive emergency health alerts.'**
  String get completeProfilePromptSubtitleGuardian;

  /// No description provided for @completeProfilePromptSubtitleDoctor.
  ///
  /// In en, this message translates to:
  /// **'Add your BMDC registration number and specialty for verification.'**
  String get completeProfilePromptSubtitleDoctor;

  /// No description provided for @completeProfileButton.
  ///
  /// In en, this message translates to:
  /// **'Complete Profile'**
  String get completeProfileButton;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'My Profile'**
  String get profileTitle;

  /// No description provided for @editProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit Profile'**
  String get editProfile;

  /// No description provided for @viewProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile Details'**
  String get viewProfile;

  /// No description provided for @personalInfo.
  ///
  /// In en, this message translates to:
  /// **'Personal Information'**
  String get personalInfo;

  /// No description provided for @healthInfo.
  ///
  /// In en, this message translates to:
  /// **'Health Information'**
  String get healthInfo;

  /// No description provided for @contactInfo.
  ///
  /// In en, this message translates to:
  /// **'Contact Information'**
  String get contactInfo;

  /// No description provided for @professionalInfo.
  ///
  /// In en, this message translates to:
  /// **'Professional Information'**
  String get professionalInfo;

  /// No description provided for @conditionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Existing Health Conditions'**
  String get conditionsLabel;

  /// No description provided for @conditionsHint.
  ///
  /// In en, this message translates to:
  /// **'Select or enter health conditions'**
  String get conditionsHint;

  /// No description provided for @addCondition.
  ///
  /// In en, this message translates to:
  /// **'Add condition'**
  String get addCondition;

  /// No description provided for @conditionDiabetes.
  ///
  /// In en, this message translates to:
  /// **'Diabetes'**
  String get conditionDiabetes;

  /// No description provided for @conditionHypertension.
  ///
  /// In en, this message translates to:
  /// **'Hypertension (High BP)'**
  String get conditionHypertension;

  /// No description provided for @conditionHeartDisease.
  ///
  /// In en, this message translates to:
  /// **'Heart Disease'**
  String get conditionHeartDisease;

  /// No description provided for @conditionKidneyDisease.
  ///
  /// In en, this message translates to:
  /// **'Kidney Disease'**
  String get conditionKidneyDisease;

  /// No description provided for @conditionAsthma.
  ///
  /// In en, this message translates to:
  /// **'Asthma'**
  String get conditionAsthma;

  /// No description provided for @allergiesLabel.
  ///
  /// In en, this message translates to:
  /// **'Known Allergies'**
  String get allergiesLabel;

  /// No description provided for @allergiesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Penicillin, Dust, Peanuts'**
  String get allergiesHint;

  /// No description provided for @addAllergy.
  ///
  /// In en, this message translates to:
  /// **'Add allergy'**
  String get addAllergy;

  /// No description provided for @bloodGroupLabel.
  ///
  /// In en, this message translates to:
  /// **'Blood Group'**
  String get bloodGroupLabel;

  /// No description provided for @bloodGroupHint.
  ///
  /// In en, this message translates to:
  /// **'Select blood group'**
  String get bloodGroupHint;

  /// No description provided for @heightCmLabel.
  ///
  /// In en, this message translates to:
  /// **'Height (cm)'**
  String get heightCmLabel;

  /// No description provided for @heightCmHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 165'**
  String get heightCmHint;

  /// No description provided for @weightKgLabel.
  ///
  /// In en, this message translates to:
  /// **'Weight (kg)'**
  String get weightKgLabel;

  /// No description provided for @weightKgHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 68'**
  String get weightKgHint;

  /// No description provided for @emergencyContactLabel.
  ///
  /// In en, this message translates to:
  /// **'Emergency Contact Phone'**
  String get emergencyContactLabel;

  /// No description provided for @emergencyContactHint.
  ///
  /// In en, this message translates to:
  /// **'+8801XXXXXXXXX'**
  String get emergencyContactHint;

  /// No description provided for @whatsappNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp Number'**
  String get whatsappNumberLabel;

  /// No description provided for @whatsappNumberHint.
  ///
  /// In en, this message translates to:
  /// **'+8801XXXXXXXXX'**
  String get whatsappNumberHint;

  /// No description provided for @whatsappNumberDesc.
  ///
  /// In en, this message translates to:
  /// **'Emergency alerts and health updates will be shared via this number.'**
  String get whatsappNumberDesc;

  /// No description provided for @specialtyLabel.
  ///
  /// In en, this message translates to:
  /// **'Medical Specialty'**
  String get specialtyLabel;

  /// No description provided for @specialtyHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Internal Medicine, Cardiology'**
  String get specialtyHint;

  /// No description provided for @specialtyRequired.
  ///
  /// In en, this message translates to:
  /// **'Specialty is required'**
  String get specialtyRequired;

  /// No description provided for @bmdcNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'BMDC Registration Number'**
  String get bmdcNumberLabel;

  /// No description provided for @bmdcNumberHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. A-12345'**
  String get bmdcNumberHint;

  /// No description provided for @bmdcRequired.
  ///
  /// In en, this message translates to:
  /// **'BMDC number is required'**
  String get bmdcRequired;

  /// No description provided for @cityLabel.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get cityLabel;

  /// No description provided for @cityHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Dhaka'**
  String get cityHint;

  /// No description provided for @areaLabel.
  ///
  /// In en, this message translates to:
  /// **'Area / Locality'**
  String get areaLabel;

  /// No description provided for @areaHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Dhanmondi'**
  String get areaHint;

  /// No description provided for @chamberAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Chamber / Hospital Address'**
  String get chamberAddressLabel;

  /// No description provided for @chamberAddressHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Room 402, Lab Aid Hospital'**
  String get chamberAddressHint;

  /// No description provided for @consultationFeeLabel.
  ///
  /// In en, this message translates to:
  /// **'Consultation Fee'**
  String get consultationFeeLabel;

  /// No description provided for @consultationFeeHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 800 BDT'**
  String get consultationFeeHint;

  /// No description provided for @verificationStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Verification Status'**
  String get verificationStatusLabel;

  /// No description provided for @statusPending.
  ///
  /// In en, this message translates to:
  /// **'Verification Pending'**
  String get statusPending;

  /// No description provided for @statusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get statusApproved;

  /// No description provided for @statusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get statusRejected;

  /// No description provided for @doctorVerificationNote.
  ///
  /// In en, this message translates to:
  /// **'Your profile will be reviewed by administrators before appearing in doctor searches.'**
  String get doctorVerificationNote;

  /// No description provided for @noInfoProvided.
  ///
  /// In en, this message translates to:
  /// **'Not provided'**
  String get noInfoProvided;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navShebaAi.
  ///
  /// In en, this message translates to:
  /// **'Sheba AI'**
  String get navShebaAi;

  /// No description provided for @navMedicine.
  ///
  /// In en, this message translates to:
  /// **'Medicine'**
  String get navMedicine;

  /// No description provided for @navDoctor.
  ///
  /// In en, this message translates to:
  /// **'Doctor'**
  String get navDoctor;

  /// No description provided for @navFamily.
  ///
  /// In en, this message translates to:
  /// **'Family'**
  String get navFamily;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming Soon'**
  String get comingSoon;

  /// No description provided for @comingSoonDesc.
  ///
  /// In en, this message translates to:
  /// **'This feature will be available in an upcoming update.'**
  String get comingSoonDesc;

  /// No description provided for @medicinesTitle.
  ///
  /// In en, this message translates to:
  /// **'My Medicines'**
  String get medicinesTitle;

  /// No description provided for @addMedicine.
  ///
  /// In en, this message translates to:
  /// **'Add Medicine'**
  String get addMedicine;

  /// No description provided for @noMedicinesTitle.
  ///
  /// In en, this message translates to:
  /// **'No medicines added yet'**
  String get noMedicinesTitle;

  /// No description provided for @noMedicinesDesc.
  ///
  /// In en, this message translates to:
  /// **'Add your medicines to get timely reminders and track your doses.'**
  String get noMedicinesDesc;

  /// No description provided for @loadingMedicines.
  ///
  /// In en, this message translates to:
  /// **'Loading medicines...'**
  String get loadingMedicines;

  /// No description provided for @failedToLoadMedicines.
  ///
  /// In en, this message translates to:
  /// **'Failed to load medicines'**
  String get failedToLoadMedicines;

  /// No description provided for @editMedicine.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editMedicine;

  /// No description provided for @deactivateMedicine.
  ///
  /// In en, this message translates to:
  /// **'Deactivate'**
  String get deactivateMedicine;

  /// No description provided for @deactivateMedicineTitle.
  ///
  /// In en, this message translates to:
  /// **'Deactivate Medicine'**
  String get deactivateMedicineTitle;

  /// No description provided for @deactivateMedicineConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to deactivate {name}? Future doses will no longer be scheduled.'**
  String deactivateMedicineConfirm(String name);

  /// No description provided for @medicineDeactivated.
  ///
  /// In en, this message translates to:
  /// **'Medicine deactivated successfully'**
  String get medicineDeactivated;

  /// No description provided for @deactivateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to deactivate medicine'**
  String get deactivateFailed;

  /// No description provided for @addMedicineTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Medicine'**
  String get addMedicineTitle;

  /// No description provided for @editMedicineTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Medicine'**
  String get editMedicineTitle;

  /// No description provided for @medicineNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Medicine Name'**
  String get medicineNameLabel;

  /// No description provided for @medicineNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Metformin, Napa, Seclo'**
  String get medicineNameHint;

  /// No description provided for @medicineNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Medicine name is required'**
  String get medicineNameRequired;

  /// No description provided for @doseLabel.
  ///
  /// In en, this message translates to:
  /// **'Dose'**
  String get doseLabel;

  /// No description provided for @doseHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 500mg, 1 tablet, 10ml'**
  String get doseHint;

  /// No description provided for @doseRequired.
  ///
  /// In en, this message translates to:
  /// **'Dose is required'**
  String get doseRequired;

  /// No description provided for @frequencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Frequency'**
  String get frequencyLabel;

  /// No description provided for @frequencyRequired.
  ///
  /// In en, this message translates to:
  /// **'Please select frequency'**
  String get frequencyRequired;

  /// No description provided for @freqOnce.
  ///
  /// In en, this message translates to:
  /// **'Once daily'**
  String get freqOnce;

  /// No description provided for @freqTwice.
  ///
  /// In en, this message translates to:
  /// **'Twice daily'**
  String get freqTwice;

  /// No description provided for @freqThrice.
  ///
  /// In en, this message translates to:
  /// **'Three times daily'**
  String get freqThrice;

  /// No description provided for @freqCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get freqCustom;

  /// No description provided for @reminderTimesLabel.
  ///
  /// In en, this message translates to:
  /// **'Reminder Times'**
  String get reminderTimesLabel;

  /// No description provided for @addReminderTime.
  ///
  /// In en, this message translates to:
  /// **'Add Time'**
  String get addReminderTime;

  /// No description provided for @reminderTimesRequired.
  ///
  /// In en, this message translates to:
  /// **'At least one reminder time is required'**
  String get reminderTimesRequired;

  /// No description provided for @instructionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Instructions (Optional)'**
  String get instructionsLabel;

  /// No description provided for @instructionsHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. After meal, Before meal'**
  String get instructionsHint;

  /// No description provided for @instructionAfterMeal.
  ///
  /// In en, this message translates to:
  /// **'After meal'**
  String get instructionAfterMeal;

  /// No description provided for @instructionBeforeMeal.
  ///
  /// In en, this message translates to:
  /// **'Before meal'**
  String get instructionBeforeMeal;

  /// No description provided for @instructionWithFood.
  ///
  /// In en, this message translates to:
  /// **'With food'**
  String get instructionWithFood;

  /// No description provided for @instructionAtBedtime.
  ///
  /// In en, this message translates to:
  /// **'At bedtime'**
  String get instructionAtBedtime;

  /// No description provided for @startDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Start Date'**
  String get startDateLabel;

  /// No description provided for @endDateLabel.
  ///
  /// In en, this message translates to:
  /// **'End Date (Optional)'**
  String get endDateLabel;

  /// No description provided for @endDateBeforeStartDate.
  ///
  /// In en, this message translates to:
  /// **'End date must be after start date'**
  String get endDateBeforeStartDate;

  /// No description provided for @saveMedicine.
  ///
  /// In en, this message translates to:
  /// **'Save Medicine'**
  String get saveMedicine;

  /// No description provided for @medicineSaved.
  ///
  /// In en, this message translates to:
  /// **'Medicine saved successfully'**
  String get medicineSaved;

  /// No description provided for @medicineSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save medicine'**
  String get medicineSaveFailed;

  /// No description provided for @selectDate.
  ///
  /// In en, this message translates to:
  /// **'Select date'**
  String get selectDate;

  /// No description provided for @clearDate.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearDate;

  /// No description provided for @todaysMedicinesTitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s Medicines'**
  String get todaysMedicinesTitle;

  /// No description provided for @todaysMedicinesLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading today\'s medicines...'**
  String get todaysMedicinesLoading;

  /// No description provided for @todaysMedicinesError.
  ///
  /// In en, this message translates to:
  /// **'Could not load today\'s medicines'**
  String get todaysMedicinesError;

  /// No description provided for @noDosesToday.
  ///
  /// In en, this message translates to:
  /// **'No medicines scheduled for today'**
  String get noDosesToday;

  /// No description provided for @doseStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get doseStatusPending;

  /// No description provided for @doseStatusTaken.
  ///
  /// In en, this message translates to:
  /// **'Taken'**
  String get doseStatusTaken;

  /// No description provided for @doseStatusMissed.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get doseStatusMissed;

  /// No description provided for @doseStatusTakenLate.
  ///
  /// In en, this message translates to:
  /// **'Taken late'**
  String get doseStatusTakenLate;

  /// No description provided for @doseActionTaken.
  ///
  /// In en, this message translates to:
  /// **'Taken'**
  String get doseActionTaken;

  /// No description provided for @doseMarkedTaken.
  ///
  /// In en, this message translates to:
  /// **'Dose marked as taken'**
  String get doseMarkedTaken;

  /// No description provided for @doseMarkFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to mark dose as taken. Please try again.'**
  String get doseMarkFailed;

  /// No description provided for @timeGroupMorning.
  ///
  /// In en, this message translates to:
  /// **'Morning'**
  String get timeGroupMorning;

  /// No description provided for @timeGroupAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Afternoon'**
  String get timeGroupAfternoon;

  /// No description provided for @timeGroupEvening.
  ///
  /// In en, this message translates to:
  /// **'Evening'**
  String get timeGroupEvening;

  /// No description provided for @timeGroupNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get timeGroupNight;

  /// No description provided for @weeklyAdherenceTitle.
  ///
  /// In en, this message translates to:
  /// **'Weekly Adherence'**
  String get weeklyAdherenceTitle;

  /// No description provided for @weeklyAdherenceAverage.
  ///
  /// In en, this message translates to:
  /// **'Average: {pct}%'**
  String weeklyAdherenceAverage(String pct);

  /// No description provided for @weeklyAdherenceOverall.
  ///
  /// In en, this message translates to:
  /// **'Overall Adherence'**
  String get weeklyAdherenceOverall;

  /// No description provided for @noAdherenceData.
  ///
  /// In en, this message translates to:
  /// **'No adherence data available for the last 7 days'**
  String get noAdherenceData;

  /// No description provided for @loadingAdherence.
  ///
  /// In en, this message translates to:
  /// **'Loading weekly adherence...'**
  String get loadingAdherence;

  /// No description provided for @failedToLoadAdherence.
  ///
  /// In en, this message translates to:
  /// **'Failed to load adherence data'**
  String get failedToLoadAdherence;

  /// No description provided for @todayScheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s Schedule'**
  String get todayScheduleTitle;

  /// No description provided for @allMedicinesSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'My Medicine List'**
  String get allMedicinesSectionTitle;

  /// No description provided for @viewAllMedicines.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAllMedicines;

  /// No description provided for @dosesSummary.
  ///
  /// In en, this message translates to:
  /// **'{taken} of {total} doses taken'**
  String dosesSummary(int taken, int total);

  /// No description provided for @familyTitle.
  ///
  /// In en, this message translates to:
  /// **'Family & Guardians'**
  String get familyTitle;

  /// No description provided for @familyTitleGuardian.
  ///
  /// In en, this message translates to:
  /// **'My Patients'**
  String get familyTitleGuardian;

  /// No description provided for @inviteGuardian.
  ///
  /// In en, this message translates to:
  /// **'Invite a guardian'**
  String get inviteGuardian;

  /// No description provided for @inviteCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Guardian Invite Code'**
  String get inviteCardTitle;

  /// No description provided for @inviteCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Share this code with your family member or guardian to connect.'**
  String get inviteCardSubtitle;

  /// No description provided for @codeExpiresAt.
  ///
  /// In en, this message translates to:
  /// **'Expires: {time}'**
  String codeExpiresAt(String time);

  /// No description provided for @codeExpiresIn.
  ///
  /// In en, this message translates to:
  /// **'Valid for 48 hours'**
  String get codeExpiresIn;

  /// No description provided for @copyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy Code'**
  String get copyCode;

  /// No description provided for @codeCopied.
  ///
  /// In en, this message translates to:
  /// **'Invite code copied to clipboard'**
  String get codeCopied;

  /// No description provided for @shareCode.
  ///
  /// In en, this message translates to:
  /// **'Share Code'**
  String get shareCode;

  /// No description provided for @shareSubject.
  ///
  /// In en, this message translates to:
  /// **'ShebaBondhu Guardian Invite Code'**
  String get shareSubject;

  /// No description provided for @shareMessage.
  ///
  /// In en, this message translates to:
  /// **'Use this invite code to connect with me on ShebaBondhu: {code}. It expires in 48 hours.'**
  String shareMessage(String code);

  /// No description provided for @generatingCode.
  ///
  /// In en, this message translates to:
  /// **'Generating code...'**
  String get generatingCode;

  /// No description provided for @generateNewCode.
  ///
  /// In en, this message translates to:
  /// **'Generate new code'**
  String get generateNewCode;

  /// No description provided for @generateCodeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to generate invite code'**
  String get generateCodeFailed;

  /// No description provided for @guardiansListTitle.
  ///
  /// In en, this message translates to:
  /// **'Connected Guardians'**
  String get guardiansListTitle;

  /// No description provided for @pendingRequestsTitle.
  ///
  /// In en, this message translates to:
  /// **'Pending Requests'**
  String get pendingRequestsTitle;

  /// No description provided for @activeGuardiansTitle.
  ///
  /// In en, this message translates to:
  /// **'Active Guardians'**
  String get activeGuardiansTitle;

  /// No description provided for @noGuardiansTitle.
  ///
  /// In en, this message translates to:
  /// **'No guardians connected'**
  String get noGuardiansTitle;

  /// No description provided for @noGuardiansDesc.
  ///
  /// In en, this message translates to:
  /// **'Invite a family member or caregiver to monitor your health and receive alerts.'**
  String get noGuardiansDesc;

  /// No description provided for @familyStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get familyStatusPending;

  /// No description provided for @familyStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get familyStatusActive;

  /// No description provided for @accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get accept;

  /// No description provided for @decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get decline;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @removeGuardianTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove Guardian'**
  String get removeGuardianTitle;

  /// No description provided for @removeGuardianConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove {name}? They will no longer have access to your health updates.'**
  String removeGuardianConfirm(String name);

  /// No description provided for @removePatientTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove Patient'**
  String get removePatientTitle;

  /// No description provided for @removePatientConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to disconnect from {name}? You will no longer receive their health alerts.'**
  String removePatientConfirm(String name);

  /// No description provided for @guardianRemoved.
  ///
  /// In en, this message translates to:
  /// **'Guardian removed successfully'**
  String get guardianRemoved;

  /// No description provided for @patientRemoved.
  ///
  /// In en, this message translates to:
  /// **'Disconnected from patient'**
  String get patientRemoved;

  /// No description provided for @requestAccepted.
  ///
  /// In en, this message translates to:
  /// **'Guardian request accepted'**
  String get requestAccepted;

  /// No description provided for @requestDeclined.
  ///
  /// In en, this message translates to:
  /// **'Guardian request declined'**
  String get requestDeclined;

  /// No description provided for @connectWithPatient.
  ///
  /// In en, this message translates to:
  /// **'Connect with a patient'**
  String get connectWithPatient;

  /// No description provided for @connectScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect with Patient'**
  String get connectScreenTitle;

  /// No description provided for @connectScreenSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the 8-character invite code provided by the patient.'**
  String get connectScreenSubtitle;

  /// No description provided for @inviteCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Invite Code'**
  String get inviteCodeLabel;

  /// No description provided for @inviteCodeHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. A7X9K2BM'**
  String get inviteCodeHint;

  /// No description provided for @inviteCodeRequired.
  ///
  /// In en, this message translates to:
  /// **'Invite code is required'**
  String get inviteCodeRequired;

  /// No description provided for @inviteCodeLength.
  ///
  /// In en, this message translates to:
  /// **'Invite code must be 8 characters'**
  String get inviteCodeLength;

  /// No description provided for @connectButton.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connectButton;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get connecting;

  /// No description provided for @connectSuccess.
  ///
  /// In en, this message translates to:
  /// **'Connection request sent successfully'**
  String get connectSuccess;

  /// No description provided for @errorInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'Invalid invite code. Please check and try again.'**
  String get errorInvalidCode;

  /// No description provided for @errorExpiredCode.
  ///
  /// In en, this message translates to:
  /// **'This invite code has expired. Please ask the patient for a new code.'**
  String get errorExpiredCode;

  /// No description provided for @errorAlreadyUsedCode.
  ///
  /// In en, this message translates to:
  /// **'This invite code has already been used.'**
  String get errorAlreadyUsedCode;

  /// No description provided for @errorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many failed attempts. Please try again in an hour.'**
  String get errorRateLimited;

  /// No description provided for @errorAlreadyConnected.
  ///
  /// In en, this message translates to:
  /// **'You are already connected or have a pending request with this patient.'**
  String get errorAlreadyConnected;

  /// No description provided for @errorSelfConnect.
  ///
  /// In en, this message translates to:
  /// **'You cannot connect to yourself.'**
  String get errorSelfConnect;

  /// No description provided for @noPatientsTitle.
  ///
  /// In en, this message translates to:
  /// **'No patients connected'**
  String get noPatientsTitle;

  /// No description provided for @noPatientsDesc.
  ///
  /// In en, this message translates to:
  /// **'Connect with a patient using their invite code to monitor their health.'**
  String get noPatientsDesc;

  /// No description provided for @guardianDashboardComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Patient dashboard coming soon'**
  String get guardianDashboardComingSoon;

  /// No description provided for @guardianDashboardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Health trends, dose adherence, and alert history for {name} will be available in Slice 6.2.'**
  String guardianDashboardSubtitle(String name);

  /// No description provided for @connectedPatientsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connected Patients'**
  String get connectedPatientsTitle;

  /// No description provided for @dashboardComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Dashboard coming soon'**
  String get dashboardComingSoon;

  /// No description provided for @familyNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Family Update'**
  String get familyNotificationTitle;

  /// No description provided for @alertsChannelName.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get alertsChannelName;

  /// No description provided for @alertsChannelDescription.
  ///
  /// In en, this message translates to:
  /// **'High-importance alerts for missed doses and urgent updates'**
  String get alertsChannelDescription;

  /// No description provided for @healthSnapshotTitle.
  ///
  /// In en, this message translates to:
  /// **'Health Snapshot'**
  String get healthSnapshotTitle;

  /// No description provided for @readingsSectionLink.
  ///
  /// In en, this message translates to:
  /// **'Readings'**
  String get readingsSectionLink;

  /// No description provided for @noReadingsYet.
  ///
  /// In en, this message translates to:
  /// **'No readings yet'**
  String get noReadingsYet;

  /// No description provided for @addReading.
  ///
  /// In en, this message translates to:
  /// **'Add reading'**
  String get addReading;

  /// No description provided for @healthSnapshotLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading readings...'**
  String get healthSnapshotLoading;

  /// No description provided for @healthSnapshotError.
  ///
  /// In en, this message translates to:
  /// **'Could not load readings'**
  String get healthSnapshotError;

  /// No description provided for @latestSugarLabel.
  ///
  /// In en, this message translates to:
  /// **'Sugar'**
  String get latestSugarLabel;

  /// No description provided for @latestBpLabel.
  ///
  /// In en, this message translates to:
  /// **'Blood Pressure'**
  String get latestBpLabel;

  /// No description provided for @measuredAtLabel.
  ///
  /// In en, this message translates to:
  /// **'Measured {time}'**
  String measuredAtLabel(String time);

  /// No description provided for @trendUpTooltip.
  ///
  /// In en, this message translates to:
  /// **'Trend: up'**
  String get trendUpTooltip;

  /// No description provided for @trendDownTooltip.
  ///
  /// In en, this message translates to:
  /// **'Trend: down'**
  String get trendDownTooltip;

  /// No description provided for @trendStableTooltip.
  ///
  /// In en, this message translates to:
  /// **'Trend: stable'**
  String get trendStableTooltip;

  /// No description provided for @addReadingTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Reading'**
  String get addReadingTitle;

  /// No description provided for @readingTypeSugar.
  ///
  /// In en, this message translates to:
  /// **'Sugar'**
  String get readingTypeSugar;

  /// No description provided for @readingTypeBp.
  ///
  /// In en, this message translates to:
  /// **'Blood pressure'**
  String get readingTypeBp;

  /// No description provided for @sugarValueLabel.
  ///
  /// In en, this message translates to:
  /// **'Blood Sugar'**
  String get sugarValueLabel;

  /// No description provided for @sugarValueHintMgDl.
  ///
  /// In en, this message translates to:
  /// **'20 – 600'**
  String get sugarValueHintMgDl;

  /// No description provided for @sugarValueHintMmolL.
  ///
  /// In en, this message translates to:
  /// **'1.1 – 33.3'**
  String get sugarValueHintMmolL;

  /// No description provided for @sugarUnitLabel.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get sugarUnitLabel;

  /// No description provided for @unitMgDl.
  ///
  /// In en, this message translates to:
  /// **'mg/dL'**
  String get unitMgDl;

  /// No description provided for @unitMmolL.
  ///
  /// In en, this message translates to:
  /// **'mmol/L'**
  String get unitMmolL;

  /// No description provided for @unitMmHg.
  ///
  /// In en, this message translates to:
  /// **'mmHg'**
  String get unitMmHg;

  /// No description provided for @sugarContextLabel.
  ///
  /// In en, this message translates to:
  /// **'When measured (Optional)'**
  String get sugarContextLabel;

  /// No description provided for @contextFasting.
  ///
  /// In en, this message translates to:
  /// **'Fasting'**
  String get contextFasting;

  /// No description provided for @contextAfterMeal.
  ///
  /// In en, this message translates to:
  /// **'After meal'**
  String get contextAfterMeal;

  /// No description provided for @contextRandom.
  ///
  /// In en, this message translates to:
  /// **'Random'**
  String get contextRandom;

  /// No description provided for @bpSystolicLabel.
  ///
  /// In en, this message translates to:
  /// **'Systolic (Top)'**
  String get bpSystolicLabel;

  /// No description provided for @bpSystolicHint.
  ///
  /// In en, this message translates to:
  /// **'60 – 300'**
  String get bpSystolicHint;

  /// No description provided for @bpDiastolicLabel.
  ///
  /// In en, this message translates to:
  /// **'Diastolic (Bottom)'**
  String get bpDiastolicLabel;

  /// No description provided for @bpDiastolicHint.
  ///
  /// In en, this message translates to:
  /// **'30 – 200'**
  String get bpDiastolicHint;

  /// No description provided for @readingDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get readingDateLabel;

  /// No description provided for @readingTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get readingTimeLabel;

  /// No description provided for @readingNotesLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes (Optional)'**
  String get readingNotesLabel;

  /// No description provided for @readingNotesHint.
  ///
  /// In en, this message translates to:
  /// **'Optional note'**
  String get readingNotesHint;

  /// No description provided for @saveReading.
  ///
  /// In en, this message translates to:
  /// **'Save Reading'**
  String get saveReading;

  /// No description provided for @readingSaved.
  ///
  /// In en, this message translates to:
  /// **'Reading saved'**
  String get readingSaved;

  /// No description provided for @readingSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save reading'**
  String get readingSaveFailed;

  /// No description provided for @sugarRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a sugar value'**
  String get sugarRequired;

  /// No description provided for @sugarInvalidNumber.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid number'**
  String get sugarInvalidNumber;

  /// No description provided for @sugarRangeMgDl.
  ///
  /// In en, this message translates to:
  /// **'Enter a value between 20 and 600 mg/dL'**
  String get sugarRangeMgDl;

  /// No description provided for @sugarRangeMmolL.
  ///
  /// In en, this message translates to:
  /// **'Enter a value between 1.1 and 33.3 mmol/L'**
  String get sugarRangeMmolL;

  /// No description provided for @systolicRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter systolic pressure'**
  String get systolicRequired;

  /// No description provided for @diastolicRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter diastolic pressure'**
  String get diastolicRequired;

  /// No description provided for @bpWholeNumber.
  ///
  /// In en, this message translates to:
  /// **'Please enter a whole number'**
  String get bpWholeNumber;

  /// No description provided for @systolicRangeError.
  ///
  /// In en, this message translates to:
  /// **'Systolic must be between 60 and 300 mmHg'**
  String get systolicRangeError;

  /// No description provided for @diastolicRangeError.
  ///
  /// In en, this message translates to:
  /// **'Diastolic must be between 30 and 200 mmHg'**
  String get diastolicRangeError;

  /// No description provided for @systolicGreaterThanDiastolic.
  ///
  /// In en, this message translates to:
  /// **'Systolic must be greater than diastolic'**
  String get systolicGreaterThanDiastolic;

  /// No description provided for @measuredAtFutureError.
  ///
  /// In en, this message translates to:
  /// **'Measurement time cannot be in the future'**
  String get measuredAtFutureError;

  /// No description provided for @measuredAtTooOldError.
  ///
  /// In en, this message translates to:
  /// **'Measurement time cannot be older than 30 days'**
  String get measuredAtTooOldError;

  /// No description provided for @readingsHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Readings'**
  String get readingsHistoryTitle;

  /// No description provided for @days7Filter.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get days7Filter;

  /// No description provided for @days30Filter.
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get days30Filter;

  /// No description provided for @trendChartTitle.
  ///
  /// In en, this message translates to:
  /// **'Trend'**
  String get trendChartTitle;

  /// No description provided for @sugarAxisLabel.
  ///
  /// In en, this message translates to:
  /// **'Sugar ({unit})'**
  String sugarAxisLabel(String unit);

  /// No description provided for @bpAxisLabel.
  ///
  /// In en, this message translates to:
  /// **'BP (mmHg)'**
  String get bpAxisLabel;

  /// No description provided for @systolicLegend.
  ///
  /// In en, this message translates to:
  /// **'Systolic'**
  String get systolicLegend;

  /// No description provided for @diastolicLegend.
  ///
  /// In en, this message translates to:
  /// **'Diastolic'**
  String get diastolicLegend;

  /// No description provided for @noTrendData.
  ///
  /// In en, this message translates to:
  /// **'No readings in this period'**
  String get noTrendData;

  /// No description provided for @noHistoryReadings.
  ///
  /// In en, this message translates to:
  /// **'No readings recorded in this period'**
  String get noHistoryReadings;

  /// No description provided for @loadingReadingsHistory.
  ///
  /// In en, this message translates to:
  /// **'Loading reading history...'**
  String get loadingReadingsHistory;

  /// No description provided for @failedToLoadReadingsHistory.
  ///
  /// In en, this message translates to:
  /// **'Failed to load reading history'**
  String get failedToLoadReadingsHistory;

  /// No description provided for @readingAverageStat.
  ///
  /// In en, this message translates to:
  /// **'Avg: {value}'**
  String readingAverageStat(String value);

  /// No description provided for @guardianStatusGreen.
  ///
  /// In en, this message translates to:
  /// **'All taken / nothing due'**
  String get guardianStatusGreen;

  /// No description provided for @guardianStatusYellow.
  ///
  /// In en, this message translates to:
  /// **'A dose is late'**
  String get guardianStatusYellow;

  /// No description provided for @guardianStatusRed.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get guardianStatusRed;

  /// No description provided for @goToFamilyToConnect.
  ///
  /// In en, this message translates to:
  /// **'Go to Family tab to connect'**
  String get goToFamilyToConnect;

  /// No description provided for @loadingPatients.
  ///
  /// In en, this message translates to:
  /// **'Loading connected patients...'**
  String get loadingPatients;

  /// No description provided for @failedToLoadPatients.
  ///
  /// In en, this message translates to:
  /// **'Could not load connected patients'**
  String get failedToLoadPatients;

  /// No description provided for @patientDashboardTitle.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s Health'**
  String patientDashboardTitle(String name);

  /// No description provided for @patientDashboardDefaultTitle.
  ///
  /// In en, this message translates to:
  /// **'Patient Dashboard'**
  String get patientDashboardDefaultTitle;

  /// No description provided for @loadingPatientDashboard.
  ///
  /// In en, this message translates to:
  /// **'Loading patient dashboard...'**
  String get loadingPatientDashboard;

  /// No description provided for @failedToLoadPatientDashboard.
  ///
  /// In en, this message translates to:
  /// **'Could not load patient status'**
  String get failedToLoadPatientDashboard;

  /// No description provided for @todaysMedicineStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s Medicine Status'**
  String get todaysMedicineStatusTitle;

  /// No description provided for @adherencePctLabel.
  ///
  /// In en, this message translates to:
  /// **'{pct}% adherence'**
  String adherencePctLabel(String pct);

  /// No description provided for @countTakenLabel.
  ///
  /// In en, this message translates to:
  /// **'Taken'**
  String get countTakenLabel;

  /// No description provided for @countMissedLabel.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get countMissedLabel;

  /// No description provided for @countPendingLabel.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get countPendingLabel;

  /// No description provided for @callOnWhatsApp.
  ///
  /// In en, this message translates to:
  /// **'Call on WhatsApp'**
  String get callOnWhatsApp;

  /// No description provided for @whatsappUnavailableHint.
  ///
  /// In en, this message translates to:
  /// **'Patient has not added a phone number for WhatsApp.'**
  String get whatsappUnavailableHint;

  /// No description provided for @whatsappCannotOpen.
  ///
  /// In en, this message translates to:
  /// **'Could not open WhatsApp on this device.'**
  String get whatsappCannotOpen;

  /// No description provided for @doctorButtonLabel.
  ///
  /// In en, this message translates to:
  /// **'Doctor'**
  String get doctorButtonLabel;

  /// No description provided for @latestReadingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Latest Readings & Trends'**
  String get latestReadingsTitle;

  /// No description provided for @sugarTrendTitle.
  ///
  /// In en, this message translates to:
  /// **'Blood Sugar Trend'**
  String get sugarTrendTitle;

  /// No description provided for @bpTrendTitle.
  ///
  /// In en, this message translates to:
  /// **'Blood Pressure Trend'**
  String get bpTrendTitle;

  /// No description provided for @alertHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Alert History'**
  String get alertHistoryTitle;

  /// No description provided for @loadingAlerts.
  ///
  /// In en, this message translates to:
  /// **'Loading alerts...'**
  String get loadingAlerts;

  /// No description provided for @failedToLoadAlerts.
  ///
  /// In en, this message translates to:
  /// **'Could not load alert history'**
  String get failedToLoadAlerts;

  /// No description provided for @noAlertsYet.
  ///
  /// In en, this message translates to:
  /// **'No alerts recorded yet'**
  String get noAlertsYet;

  /// No description provided for @loadMoreAlerts.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get loadMoreAlerts;

  /// No description provided for @missedDoseDetailsLabel.
  ///
  /// In en, this message translates to:
  /// **'Missed doses:'**
  String get missedDoseDetailsLabel;

  /// No description provided for @accessRemovedByPatient.
  ///
  /// In en, this message translates to:
  /// **'Access removed by the patient'**
  String get accessRemovedByPatient;

  /// No description provided for @chatDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'This is guidance, not a diagnosis. In an emergency call 999.'**
  String get chatDisclaimer;

  /// No description provided for @chatInputHint.
  ///
  /// In en, this message translates to:
  /// **'Ask or try: \"My fasting sugar is 7.2 mmol/L\"'**
  String get chatInputHint;

  /// No description provided for @chatSendTooltip.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get chatSendTooltip;

  /// No description provided for @chatCharCounter.
  ///
  /// In en, this message translates to:
  /// **'{count}/{max}'**
  String chatCharCounter(String count, String max);

  /// No description provided for @chatTypingIndicator.
  ///
  /// In en, this message translates to:
  /// **'Sheba AI is typing...'**
  String get chatTypingIndicator;

  /// No description provided for @chatMessageCopied.
  ///
  /// In en, this message translates to:
  /// **'Message copied'**
  String get chatMessageCopied;

  /// No description provided for @chatCopyTooltip.
  ///
  /// In en, this message translates to:
  /// **'Long press to copy message'**
  String get chatCopyTooltip;

  /// No description provided for @chatEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask Sheba AI'**
  String get chatEmptyTitle;

  /// No description provided for @chatEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask a question about your health or symptoms in Bangla or English.'**
  String get chatEmptySubtitle;

  /// No description provided for @chatExamplePromptsHeader.
  ///
  /// In en, this message translates to:
  /// **'Quick actions'**
  String get chatExamplePromptsHeader;

  /// No description provided for @chatQuickActionAddMedicine.
  ///
  /// In en, this message translates to:
  /// **'Add a medicine'**
  String get chatQuickActionAddMedicine;

  /// No description provided for @chatQuickActionAddMedicineExample.
  ///
  /// In en, this message translates to:
  /// **'Add Metformin 500mg at 8:00 AM and 9:00 PM after meal'**
  String get chatQuickActionAddMedicineExample;

  /// No description provided for @chatQuickActionRecordSugar.
  ///
  /// In en, this message translates to:
  /// **'Record sugar'**
  String get chatQuickActionRecordSugar;

  /// No description provided for @chatQuickActionRecordSugarExample.
  ///
  /// In en, this message translates to:
  /// **'My fasting sugar is 7.2 mmol/L'**
  String get chatQuickActionRecordSugarExample;

  /// No description provided for @chatQuickActionTookMedicine.
  ///
  /// In en, this message translates to:
  /// **'I took my medicine'**
  String get chatQuickActionTookMedicine;

  /// No description provided for @chatQuickActionTookMedicineExample.
  ///
  /// In en, this message translates to:
  /// **'I took my morning medicine'**
  String get chatQuickActionTookMedicineExample;

  /// No description provided for @chatQuickActionTodayMedicines.
  ///
  /// In en, this message translates to:
  /// **'Today\'s medicines'**
  String get chatQuickActionTodayMedicines;

  /// No description provided for @chatQuickActionTodayMedicinesQuery.
  ///
  /// In en, this message translates to:
  /// **'What are my medicines for today?'**
  String get chatQuickActionTodayMedicinesQuery;

  /// No description provided for @chatLoadingMessages.
  ///
  /// In en, this message translates to:
  /// **'Loading conversation...'**
  String get chatLoadingMessages;

  /// No description provided for @chatLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load conversation. Please try again.'**
  String get chatLoadError;

  /// No description provided for @chatRateLimitReached.
  ///
  /// In en, this message translates to:
  /// **'You have reached today\'s chat limit. Please try again tomorrow.'**
  String get chatRateLimitReached;

  /// No description provided for @chatInputDisabledTomorrowHint.
  ///
  /// In en, this message translates to:
  /// **'Daily limit reached — available again tomorrow'**
  String get chatInputDisabledTomorrowHint;

  /// No description provided for @chatErrorLlmUnavailable.
  ///
  /// In en, this message translates to:
  /// **'AI assistant is temporarily unavailable. Please try again later.'**
  String get chatErrorLlmUnavailable;

  /// No description provided for @chatErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Please try again.'**
  String get chatErrorNetwork;

  /// No description provided for @chatErrorServiceNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Service is currently not available.'**
  String get chatErrorServiceNotAvailable;

  /// No description provided for @chatSessionsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Past chats'**
  String get chatSessionsTooltip;

  /// No description provided for @chatSessionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Chat History'**
  String get chatSessionsTitle;

  /// No description provided for @chatNewChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get chatNewChat;

  /// No description provided for @chatUntitledSession.
  ///
  /// In en, this message translates to:
  /// **'Conversation'**
  String get chatUntitledSession;

  /// No description provided for @chatSessionsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading past chats...'**
  String get chatSessionsLoading;

  /// No description provided for @chatSessionsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No past chats yet'**
  String get chatSessionsEmptyTitle;

  /// No description provided for @chatSessionsEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start a new chat to ask Sheba AI a health question.'**
  String get chatSessionsEmptySubtitle;

  /// No description provided for @chatSessionsError.
  ///
  /// In en, this message translates to:
  /// **'Could not load past chats. Please try again.'**
  String get chatSessionsError;

  /// No description provided for @triageYellowMessage.
  ///
  /// In en, this message translates to:
  /// **'Please see a doctor soon'**
  String get triageYellowMessage;

  /// No description provided for @findADoctor.
  ///
  /// In en, this message translates to:
  /// **'Find a doctor'**
  String get findADoctor;

  /// No description provided for @emergencySeriousTitle.
  ///
  /// In en, this message translates to:
  /// **'This may be serious'**
  String get emergencySeriousTitle;

  /// No description provided for @call999.
  ///
  /// In en, this message translates to:
  /// **'Call 999'**
  String get call999;

  /// No description provided for @nearestHospitals.
  ///
  /// In en, this message translates to:
  /// **'Nearest hospitals'**
  String get nearestHospitals;

  /// No description provided for @guardianNotifiedStatus.
  ///
  /// In en, this message translates to:
  /// **'Your guardian has been notified'**
  String get guardianNotifiedStatus;

  /// No description provided for @guardianAlertFailedStatus.
  ///
  /// In en, this message translates to:
  /// **'Alert could not be sent, please call someone'**
  String get guardianAlertFailedStatus;

  /// No description provided for @noGuardianConnectedStatus.
  ///
  /// In en, this message translates to:
  /// **'No guardian connected'**
  String get noGuardianConnectedStatus;

  /// No description provided for @connectAGuardian.
  ///
  /// In en, this message translates to:
  /// **'Connect a guardian'**
  String get connectAGuardian;

  /// No description provided for @selfHarmSupportiveMessage.
  ///
  /// In en, this message translates to:
  /// **'You are not alone. Please reach out to someone you trust or call for help right now.'**
  String get selfHarmSupportiveMessage;

  /// No description provided for @dialerLaunchFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the phone dialer. Please call 999.'**
  String get dialerLaunchFailed;

  /// No description provided for @mapsLaunchFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open Maps on this device.'**
  String get mapsLaunchFailed;

  /// No description provided for @locationExplanationTitle.
  ///
  /// In en, this message translates to:
  /// **'Location for Emergencies'**
  String get locationExplanationTitle;

  /// No description provided for @locationExplanationBody.
  ///
  /// In en, this message translates to:
  /// **'ShebaBondhu requests location access to share your location with your guardian in an emergency.'**
  String get locationExplanationBody;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @allowLocation.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get allowLocation;

  /// No description provided for @alertLatestReadingLabel.
  ///
  /// In en, this message translates to:
  /// **'Latest reading: {reading}'**
  String alertLatestReadingLabel(String reading);

  /// No description provided for @openLocationInMaps.
  ///
  /// In en, this message translates to:
  /// **'Open location in Maps'**
  String get openLocationInMaps;

  /// No description provided for @viewPatientDashboardAction.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get viewPatientDashboardAction;

  /// No description provided for @voiceMicStartTooltip.
  ///
  /// In en, this message translates to:
  /// **'Start voice input'**
  String get voiceMicStartTooltip;

  /// No description provided for @voiceMicStopTooltip.
  ///
  /// In en, this message translates to:
  /// **'Stop voice input'**
  String get voiceMicStopTooltip;

  /// No description provided for @voiceListeningIndicator.
  ///
  /// In en, this message translates to:
  /// **'Listening... Tap mic to stop'**
  String get voiceListeningIndicator;

  /// No description provided for @voiceBanglaUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Bangla voice input is not available on this phone, please type'**
  String get voiceBanglaUnavailable;

  /// No description provided for @voicePermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission was denied. Please allow microphone access or type your message.'**
  String get voicePermissionDenied;

  /// No description provided for @voicePermissionPermanentlyDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission is turned off. Open Settings to allow microphone access, or type your message.'**
  String get voicePermissionPermanentlyDenied;

  /// No description provided for @voiceOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get voiceOpenSettings;

  /// No description provided for @voiceNoSpeechDetected.
  ///
  /// In en, this message translates to:
  /// **'No speech detected. Tap the microphone to try again, or type your message.'**
  String get voiceNoSpeechDetected;

  /// No description provided for @voiceErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Voice input could not complete. Please try again or type your message.'**
  String get voiceErrorGeneric;

  /// No description provided for @voiceUnavailableOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Voice input is not available on this phone, please type.'**
  String get voiceUnavailableOnDevice;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @debugApiUrl.
  ///
  /// In en, this message translates to:
  /// **'API: {url}'**
  String debugApiUrl(String url);

  /// No description provided for @verifyEmailStep1.
  ///
  /// In en, this message translates to:
  /// **'Open your email inbox (check Spam or Promotions too).'**
  String get verifyEmailStep1;

  /// No description provided for @verifyEmailStep2.
  ///
  /// In en, this message translates to:
  /// **'Tap the verification link sent by ShebaBondhu.'**
  String get verifyEmailStep2;

  /// No description provided for @verifyEmailStep3.
  ///
  /// In en, this message translates to:
  /// **'Return here and tap \"I verified\" below.'**
  String get verifyEmailStep3;

  /// No description provided for @step1Of2.
  ///
  /// In en, this message translates to:
  /// **'Step 1 of 2'**
  String get step1Of2;

  /// No description provided for @step2Of2.
  ///
  /// In en, this message translates to:
  /// **'Step 2 of 2'**
  String get step2Of2;

  /// No description provided for @languageBnDesc.
  ///
  /// In en, this message translates to:
  /// **'Read menus, reminders, and Sheba AI in Bangla'**
  String get languageBnDesc;

  /// No description provided for @languageEnDesc.
  ///
  /// In en, this message translates to:
  /// **'Read menus, reminders, and Sheba AI in English'**
  String get languageEnDesc;

  /// No description provided for @dobInvalidFormat.
  ///
  /// In en, this message translates to:
  /// **'Invalid date format (YYYY-MM-DD)'**
  String get dobInvalidFormat;

  /// No description provided for @selectDobTooltip.
  ///
  /// In en, this message translates to:
  /// **'Pick date from calendar'**
  String get selectDobTooltip;

  /// No description provided for @bodyInfoSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Body Information'**
  String get bodyInfoSectionTitle;

  /// No description provided for @emergencyContactSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Emergency Contact'**
  String get emergencyContactSectionTitle;

  /// No description provided for @heightRangeError.
  ///
  /// In en, this message translates to:
  /// **'Enter 1–300 cm'**
  String get heightRangeError;

  /// No description provided for @weightRangeError.
  ///
  /// In en, this message translates to:
  /// **'Enter 1–500 kg'**
  String get weightRangeError;

  /// No description provided for @greetingMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning'**
  String get greetingMorning;

  /// No description provided for @greetingAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon'**
  String get greetingAfternoon;

  /// No description provided for @greetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening'**
  String get greetingEvening;

  /// No description provided for @greetingNight.
  ///
  /// In en, this message translates to:
  /// **'Good night'**
  String get greetingNight;

  /// No description provided for @greetingMorningWithName.
  ///
  /// In en, this message translates to:
  /// **'Good morning, {name}'**
  String greetingMorningWithName(String name);

  /// No description provided for @greetingAfternoonWithName.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon, {name}'**
  String greetingAfternoonWithName(String name);

  /// No description provided for @greetingEveningWithName.
  ///
  /// In en, this message translates to:
  /// **'Good evening, {name}'**
  String greetingEveningWithName(String name);

  /// No description provided for @greetingNightWithName.
  ///
  /// In en, this message translates to:
  /// **'Good night, {name}'**
  String greetingNightWithName(String name);

  /// No description provided for @familyStatusSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Family Status'**
  String get familyStatusSectionTitle;

  /// No description provided for @loadingGuardians.
  ///
  /// In en, this message translates to:
  /// **'Loading family status...'**
  String get loadingGuardians;

  /// No description provided for @failedToLoadGuardians.
  ///
  /// In en, this message translates to:
  /// **'Could not load family status'**
  String get failedToLoadGuardians;

  /// No description provided for @healthSnapshotEmptyDesc.
  ///
  /// In en, this message translates to:
  /// **'Record your blood sugar or blood pressure to track your daily health.'**
  String get healthSnapshotEmptyDesc;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettings;

  /// No description provided for @medicineActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get medicineActive;

  /// No description provided for @medicineInactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get medicineInactive;

  /// No description provided for @endDateShortLabel.
  ///
  /// In en, this message translates to:
  /// **'End Date'**
  String get endDateShortLabel;

  /// No description provided for @exactAlarmsDisabledTitle.
  ///
  /// In en, this message translates to:
  /// **'Exact Alarms Disabled'**
  String get exactAlarmsDisabledTitle;

  /// No description provided for @exactAlarmsDisabledDesc.
  ///
  /// In en, this message translates to:
  /// **'Reminders may be delayed by system battery saving. Enable exact alarms in Settings for precise reminder times.'**
  String get exactAlarmsDisabledDesc;

  /// No description provided for @testReminderTooltip.
  ///
  /// In en, this message translates to:
  /// **'Test reminder (10s)'**
  String get testReminderTooltip;

  /// No description provided for @testReminderScheduled.
  ///
  /// In en, this message translates to:
  /// **'Test reminder scheduled for 10 seconds from now'**
  String get testReminderScheduled;

  /// No description provided for @viewWeeklyAdherenceSub.
  ///
  /// In en, this message translates to:
  /// **'See your 7-day dose history and progress'**
  String get viewWeeklyAdherenceSub;

  /// No description provided for @medicineBasicInfoSection.
  ///
  /// In en, this message translates to:
  /// **'Medicine Details'**
  String get medicineBasicInfoSection;

  /// No description provided for @medicineScheduleSection.
  ///
  /// In en, this message translates to:
  /// **'Schedule & Reminders'**
  String get medicineScheduleSection;

  /// No description provided for @medicineInstructionsDurationSection.
  ///
  /// In en, this message translates to:
  /// **'Instructions & Duration'**
  String get medicineInstructionsDurationSection;

  /// No description provided for @adherenceLast7DaysSub.
  ///
  /// In en, this message translates to:
  /// **'Based on scheduled doses over the last 7 days'**
  String get adherenceLast7DaysSub;

  /// No description provided for @adherenceDaysTracked.
  ///
  /// In en, this message translates to:
  /// **'{count} days tracked'**
  String adherenceDaysTracked(String count);

  /// No description provided for @adherenceLegendGood.
  ///
  /// In en, this message translates to:
  /// **'On track (80%+)'**
  String get adherenceLegendGood;

  /// No description provided for @adherenceLegendModerate.
  ///
  /// In en, this message translates to:
  /// **'Moderate (50–79%)'**
  String get adherenceLegendModerate;

  /// No description provided for @adherenceLegendPoor.
  ///
  /// In en, this message translates to:
  /// **'Needs attention (<50%)'**
  String get adherenceLegendPoor;

  /// No description provided for @adherenceStatusGood.
  ///
  /// In en, this message translates to:
  /// **'On track'**
  String get adherenceStatusGood;

  /// No description provided for @adherenceStatusModerate.
  ///
  /// In en, this message translates to:
  /// **'Moderate'**
  String get adherenceStatusModerate;

  /// No description provided for @adherenceStatusPoor.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get adherenceStatusPoor;

  /// No description provided for @weekdayMonShort.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get weekdayMonShort;

  /// No description provided for @weekdayTueShort.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get weekdayTueShort;

  /// No description provided for @weekdayWedShort.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get weekdayWedShort;

  /// No description provided for @weekdayThuShort.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get weekdayThuShort;

  /// No description provided for @weekdayFriShort.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get weekdayFriShort;

  /// No description provided for @weekdaySatShort.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get weekdaySatShort;

  /// No description provided for @weekdaySunShort.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get weekdaySunShort;

  /// No description provided for @readingStatusNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get readingStatusNormal;

  /// No description provided for @readingStatusHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get readingStatusHigh;

  /// No description provided for @readingStatusLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get readingStatusLow;

  /// No description provided for @readingLatestLabel.
  ///
  /// In en, this message translates to:
  /// **'Latest reading'**
  String get readingLatestLabel;

  /// No description provided for @normalRangeLegend.
  ///
  /// In en, this message translates to:
  /// **'Normal range'**
  String get normalRangeLegend;

  /// No description provided for @triageYellowTitle.
  ///
  /// In en, this message translates to:
  /// **'Doctor recommended'**
  String get triageYellowTitle;

  /// No description provided for @chatSessionSeverityUrgent.
  ///
  /// In en, this message translates to:
  /// **'Urgent'**
  String get chatSessionSeverityUrgent;

  /// No description provided for @chatSessionSeverityCaution.
  ///
  /// In en, this message translates to:
  /// **'Doctor advised'**
  String get chatSessionSeverityCaution;

  /// No description provided for @relativeDateToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get relativeDateToday;

  /// No description provided for @relativeDateYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get relativeDateYesterday;

  /// No description provided for @relativeDateDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} days ago'**
  String relativeDateDaysAgo(String count);

  /// No description provided for @chatSessionMessageCount.
  ///
  /// In en, this message translates to:
  /// **'{count} messages'**
  String chatSessionMessageCount(String count);

  /// No description provided for @familyGuardianVisibilityNote.
  ///
  /// In en, this message translates to:
  /// **'Guardians can view your medicine adherence, vitals, and emergency alerts.'**
  String get familyGuardianVisibilityNote;

  /// No description provided for @familyPermissionVitals.
  ///
  /// In en, this message translates to:
  /// **'Vitals'**
  String get familyPermissionVitals;

  /// No description provided for @familyPermissionMedicines.
  ///
  /// In en, this message translates to:
  /// **'Medicines'**
  String get familyPermissionMedicines;

  /// No description provided for @familyPermissionAlerts.
  ///
  /// In en, this message translates to:
  /// **'Emergency alerts'**
  String get familyPermissionAlerts;

  /// No description provided for @inviteStepsTitle.
  ///
  /// In en, this message translates to:
  /// **'How to connect'**
  String get inviteStepsTitle;

  /// No description provided for @inviteStep1.
  ///
  /// In en, this message translates to:
  /// **'Share this 8-character code with your family member or guardian.'**
  String get inviteStep1;

  /// No description provided for @inviteStep2.
  ///
  /// In en, this message translates to:
  /// **'Ask them to open ShebaBondhu, go to Family, and enter the code.'**
  String get inviteStep2;

  /// No description provided for @inviteStep3.
  ///
  /// In en, this message translates to:
  /// **'Approve their connection request when it appears in your Family tab.'**
  String get inviteStep3;

  /// No description provided for @connectWithCode.
  ///
  /// In en, this message translates to:
  /// **'Connect with code'**
  String get connectWithCode;

  /// No description provided for @relativeTimeJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get relativeTimeJustNow;

  /// No description provided for @relativeTimeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} min ago'**
  String relativeTimeMinutesAgo(String count);

  /// No description provided for @relativeTimeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} hr ago'**
  String relativeTimeHoursAgo(String count);

  /// No description provided for @noAlertsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Missed dose alerts and urgent health updates will appear here.'**
  String get noAlertsSubtitle;

  /// No description provided for @accountSection.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get accountSection;

  /// No description provided for @languageSection.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageSection;

  /// No description provided for @signOutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get signOutConfirmTitle;

  /// No description provided for @signOutConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You will need to sign in again to access your health records.'**
  String get signOutConfirmMessage;

  /// No description provided for @appearanceSection.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceSection;

  /// No description provided for @themeModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get themeModeLabel;

  /// No description provided for @themeModeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeModeSystem;

  /// No description provided for @themeModeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeModeLight;

  /// No description provided for @themeModeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeModeDark;

  /// No description provided for @languageBnShort.
  ///
  /// In en, this message translates to:
  /// **'বাংলা'**
  String get languageBnShort;

  /// No description provided for @languageUpdateError.
  ///
  /// In en, this message translates to:
  /// **'Could not update language. Please try again.'**
  String get languageUpdateError;

  /// No description provided for @doseTakenSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'When did you take it?'**
  String get doseTakenSheetTitle;

  /// No description provided for @doseTakenChoiceJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get doseTakenChoiceJustNow;

  /// No description provided for @doseTakenChoiceScheduled.
  ///
  /// In en, this message translates to:
  /// **'At the scheduled time ({time})'**
  String doseTakenChoiceScheduled(String time);

  /// No description provided for @doseTakenChoiceAnother.
  ///
  /// In en, this message translates to:
  /// **'Another time'**
  String get doseTakenChoiceAnother;

  /// No description provided for @doseTakenSelectTime.
  ///
  /// In en, this message translates to:
  /// **'Select time'**
  String get doseTakenSelectTime;

  /// No description provided for @doseTakenAllowedRangeHint.
  ///
  /// In en, this message translates to:
  /// **'Allowed: {start} – {end}'**
  String doseTakenAllowedRangeHint(String start, String end);

  /// No description provided for @doseTakenTimeBeforeAllowed.
  ///
  /// In en, this message translates to:
  /// **'Time cannot be earlier than {time}'**
  String doseTakenTimeBeforeAllowed(String time);

  /// No description provided for @doseTakenTimeInFuture.
  ///
  /// In en, this message translates to:
  /// **'Time cannot be in the future'**
  String get doseTakenTimeInFuture;

  /// No description provided for @doseAvailableFrom.
  ///
  /// In en, this message translates to:
  /// **'Available from {time}'**
  String doseAvailableFrom(String time);

  /// No description provided for @doseErrorTooEarly.
  ///
  /// In en, this message translates to:
  /// **'It is too early to mark this dose as taken.'**
  String get doseErrorTooEarly;

  /// No description provided for @doseErrorTooEarlyWithTime.
  ///
  /// In en, this message translates to:
  /// **'Too early to mark this dose. Available from {time}.'**
  String doseErrorTooEarlyWithTime(String time);

  /// No description provided for @doseErrorFutureTime.
  ///
  /// In en, this message translates to:
  /// **'Taken time cannot be in the future.'**
  String get doseErrorFutureTime;

  /// No description provided for @doseMarkedTakenSnackbar.
  ///
  /// In en, this message translates to:
  /// **'Marked as taken.'**
  String get doseMarkedTakenSnackbar;

  /// No description provided for @undoAction.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undoAction;

  /// No description provided for @doseMarkAsNotTaken.
  ///
  /// In en, this message translates to:
  /// **'Mark as not taken'**
  String get doseMarkAsNotTaken;

  /// No description provided for @doseUndoConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Mark as not taken?'**
  String get doseUndoConfirmTitle;

  /// No description provided for @doseUndoConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to mark {name} as not taken?'**
  String doseUndoConfirmMessage(String name);

  /// No description provided for @doseMarkedNotTaken.
  ///
  /// In en, this message translates to:
  /// **'Marked as not taken.'**
  String get doseMarkedNotTaken;

  /// No description provided for @doseErrorUndoLimit.
  ///
  /// In en, this message translates to:
  /// **'Undo limit reached for this dose.'**
  String get doseErrorUndoLimit;

  /// No description provided for @doseUndoFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not undo dose. Please try again.'**
  String get doseUndoFailed;

  /// No description provided for @doseChipTakenAt.
  ///
  /// In en, this message translates to:
  /// **'Taken {time}'**
  String doseChipTakenAt(String time);

  /// No description provided for @doseChipTakenLateAt.
  ///
  /// In en, this message translates to:
  /// **'Taken late {time}'**
  String doseChipTakenLateAt(String time);

  /// No description provided for @doseChipTakenRecordedLater.
  ///
  /// In en, this message translates to:
  /// **'Taken {time} (recorded later)'**
  String doseChipTakenRecordedLater(String time);

  /// No description provided for @doseRecordedAt.
  ///
  /// In en, this message translates to:
  /// **'Recorded at {time}'**
  String doseRecordedAt(String time);

  /// No description provided for @doseMoreActionsTooltip.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get doseMoreActionsTooltip;

  /// No description provided for @actionConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get actionConfirmButton;

  /// No description provided for @actionEditButton.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEditButton;

  /// No description provided for @actionCancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancelButton;

  /// No description provided for @actionConfirmingLabel.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get actionConfirmingLabel;

  /// No description provided for @actionCancellingLabel.
  ///
  /// In en, this message translates to:
  /// **'Cancelling...'**
  String get actionCancellingLabel;

  /// No description provided for @actionYesNoHint.
  ///
  /// In en, this message translates to:
  /// **'You can also say yes or no'**
  String get actionYesNoHint;

  /// No description provided for @actionTimeLeftMinutesSeconds.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m {seconds}s left'**
  String actionTimeLeftMinutesSeconds(String minutes, String seconds);

  /// No description provided for @actionTimeLeftSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s left'**
  String actionTimeLeftSeconds(String seconds);

  /// No description provided for @actionStatusConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get actionStatusConfirmed;

  /// No description provided for @actionStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get actionStatusCancelled;

  /// No description provided for @actionStatusExpired.
  ///
  /// In en, this message translates to:
  /// **'This confirmation has expired. Please ask again if you still want to make this change.'**
  String get actionStatusExpired;

  /// No description provided for @actionStatusAlreadyDone.
  ///
  /// In en, this message translates to:
  /// **'This action has already been completed or cancelled.'**
  String get actionStatusAlreadyDone;

  /// No description provided for @actionErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Could not complete this action. Please try again.'**
  String get actionErrorGeneric;

  /// No description provided for @actionCardSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Action confirmation: {title}'**
  String actionCardSemanticLabel(String title);

  /// No description provided for @actionConfirmSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm {title}'**
  String actionConfirmSemanticLabel(String title);

  /// No description provided for @actionEditSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Edit {title}'**
  String actionEditSemanticLabel(String title);

  /// No description provided for @actionCancelSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Cancel {title}'**
  String actionCancelSemanticLabel(String title);

  /// No description provided for @actionWarningSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Important note'**
  String get actionWarningSemanticLabel;

  /// No description provided for @voiceSection.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get voiceSection;

  /// No description provided for @voiceAutoSendSettingTitle.
  ///
  /// In en, this message translates to:
  /// **'Send voice messages automatically'**
  String get voiceAutoSendSettingTitle;

  /// No description provided for @voiceAutoSendSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Wait 3 seconds after speaking, then send automatically. Actions still require your confirmation.'**
  String get voiceAutoSendSettingSubtitle;

  /// No description provided for @voiceAutoSendingLabel.
  ///
  /// In en, this message translates to:
  /// **'Sending… ({seconds}s)'**
  String voiceAutoSendingLabel(String seconds);

  /// No description provided for @voiceAutoSendCancelSemantic.
  ///
  /// In en, this message translates to:
  /// **'Cancel automatic sending'**
  String get voiceAutoSendCancelSemantic;

  /// No description provided for @chatFromMedicineList.
  ///
  /// In en, this message translates to:
  /// **'From your medicine list'**
  String get chatFromMedicineList;

  /// No description provided for @chatOpenMedicineTab.
  ///
  /// In en, this message translates to:
  /// **'Open Medicine tab'**
  String get chatOpenMedicineTab;

  /// No description provided for @chatInteractionInfoLabel.
  ///
  /// In en, this message translates to:
  /// **'Medicine check info'**
  String get chatInteractionInfoLabel;

  /// No description provided for @chatQuickActionCheckMedicine.
  ///
  /// In en, this message translates to:
  /// **'Check a medicine'**
  String get chatQuickActionCheckMedicine;

  /// No description provided for @chatCheckMedicineDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Check a medicine'**
  String get chatCheckMedicineDialogTitle;

  /// No description provided for @chatCheckMedicineFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Medicine name'**
  String get chatCheckMedicineFieldLabel;

  /// No description provided for @chatCheckMedicineFieldHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Napa, Aspirin'**
  String get chatCheckMedicineFieldHint;

  /// No description provided for @chatCheckMedicineSubmitButton.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get chatCheckMedicineSubmitButton;

  /// No description provided for @chatCheckMedicineQuery.
  ///
  /// In en, this message translates to:
  /// **'Can I take {name} with my medicines?'**
  String chatCheckMedicineQuery(String name);

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// No description provided for @doctorHomeAppointmentsComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Appointments coming soon'**
  String get doctorHomeAppointmentsComingSoon;

  /// No description provided for @doctorHomeAppointmentsComingSoonDesc.
  ///
  /// In en, this message translates to:
  /// **'You will be able to view and manage patient appointment requests here soon.'**
  String get doctorHomeAppointmentsComingSoonDesc;

  /// No description provided for @doctorStatusBannerPending.
  ///
  /// In en, this message translates to:
  /// **'Your account is waiting for verification, patients cannot see you yet.'**
  String get doctorStatusBannerPending;

  /// No description provided for @doctorStatusBannerApproved.
  ///
  /// In en, this message translates to:
  /// **'Your account is verified. Patients can now find your profile.'**
  String get doctorStatusBannerApproved;

  /// No description provided for @doctorStatusBannerRejected.
  ///
  /// In en, this message translates to:
  /// **'Your verification request was not approved. Please review your details and update your profile.'**
  String get doctorStatusBannerRejected;

  /// No description provided for @specialtySelectHint.
  ///
  /// In en, this message translates to:
  /// **'Select medical specialty'**
  String get specialtySelectHint;

  /// No description provided for @specialtyOtherLabel.
  ///
  /// In en, this message translates to:
  /// **'Other Specialty'**
  String get specialtyOtherLabel;

  /// No description provided for @specialtyOtherHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your specialty'**
  String get specialtyOtherHint;

  /// No description provided for @specialtyOtherRequired.
  ///
  /// In en, this message translates to:
  /// **'Please specify your specialty'**
  String get specialtyOtherRequired;

  /// No description provided for @specialtyOtherTooLong.
  ///
  /// In en, this message translates to:
  /// **'Specialty must be at most 100 characters'**
  String get specialtyOtherTooLong;

  /// No description provided for @citySelectHint.
  ///
  /// In en, this message translates to:
  /// **'Select city'**
  String get citySelectHint;

  /// No description provided for @doctorSearchTitle.
  ///
  /// In en, this message translates to:
  /// **'Find a Doctor'**
  String get doctorSearchTitle;

  /// No description provided for @doctorSearchNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Doctor name'**
  String get doctorSearchNameLabel;

  /// No description provided for @doctorSearchNameHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name'**
  String get doctorSearchNameHint;

  /// No description provided for @doctorSearchAllSpecialties.
  ///
  /// In en, this message translates to:
  /// **'All specialties'**
  String get doctorSearchAllSpecialties;

  /// No description provided for @doctorSearchAllCities.
  ///
  /// In en, this message translates to:
  /// **'All cities'**
  String get doctorSearchAllCities;

  /// No description provided for @doctorSearchAreaOptionalLabel.
  ///
  /// In en, this message translates to:
  /// **'Area (optional)'**
  String get doctorSearchAreaOptionalLabel;

  /// No description provided for @doctorSearchButton.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get doctorSearchButton;

  /// No description provided for @doctorSearchClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get doctorSearchClearFilters;

  /// No description provided for @doctorSearchLoading.
  ///
  /// In en, this message translates to:
  /// **'Searching doctors...'**
  String get doctorSearchLoading;

  /// No description provided for @doctorSearchEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No doctors found'**
  String get doctorSearchEmptyTitle;

  /// No description provided for @doctorSearchEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Try clearing a filter or searching in another area.'**
  String get doctorSearchEmptyMessage;

  /// No description provided for @doctorSearchError.
  ///
  /// In en, this message translates to:
  /// **'Could not load doctors. Please try again.'**
  String get doctorSearchError;

  /// No description provided for @doctorSearchLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get doctorSearchLoadMore;

  /// No description provided for @doctorSearchLoadingMore.
  ///
  /// In en, this message translates to:
  /// **'Loading more doctors...'**
  String get doctorSearchLoadingMore;

  /// No description provided for @doctorSearchLoadMoreError.
  ///
  /// In en, this message translates to:
  /// **'Could not load more doctors.'**
  String get doctorSearchLoadMoreError;

  /// No description provided for @doctorSearchResultsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} doctors found'**
  String doctorSearchResultsCount(String count);

  /// No description provided for @doctorProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Doctor Profile'**
  String get doctorProfileTitle;

  /// No description provided for @doctorProfileLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading doctor profile...'**
  String get doctorProfileLoading;

  /// No description provided for @doctorProfileNotFound.
  ///
  /// In en, this message translates to:
  /// **'Doctor profile not found or not available.'**
  String get doctorProfileNotFound;

  /// No description provided for @doctorProfileLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load doctor profile.'**
  String get doctorProfileLoadError;

  /// No description provided for @doctorViewProfile.
  ///
  /// In en, this message translates to:
  /// **'View profile'**
  String get doctorViewProfile;

  /// No description provided for @requestAppointment.
  ///
  /// In en, this message translates to:
  /// **'Request appointment'**
  String get requestAppointment;

  /// No description provided for @appointmentComingSoonHint.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get appointmentComingSoonHint;

  /// No description provided for @doctorChamberSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Chamber & Consultation'**
  String get doctorChamberSectionTitle;

  /// No description provided for @doctorTabSearch.
  ///
  /// In en, this message translates to:
  /// **'Doctors'**
  String get doctorTabSearch;

  /// No description provided for @doctorTabAppointments.
  ///
  /// In en, this message translates to:
  /// **'Appointments'**
  String get doctorTabAppointments;

  /// No description provided for @doctorTabPrescriptions.
  ///
  /// In en, this message translates to:
  /// **'Prescriptions'**
  String get doctorTabPrescriptions;

  /// No description provided for @viewAction.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get viewAction;

  /// No description provided for @appointmentRequestTitle.
  ///
  /// In en, this message translates to:
  /// **'Request Appointment'**
  String get appointmentRequestTitle;

  /// No description provided for @appointmentPreferredDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Preferred date'**
  String get appointmentPreferredDateLabel;

  /// No description provided for @appointmentPreferredDateHint.
  ///
  /// In en, this message translates to:
  /// **'Select a date (today to 60 days ahead)'**
  String get appointmentPreferredDateHint;

  /// No description provided for @appointmentDateRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Please select a preferred date.'**
  String get appointmentDateRequiredError;

  /// No description provided for @appointmentDateRangeError.
  ///
  /// In en, this message translates to:
  /// **'Please choose a date between today and 60 days ahead.'**
  String get appointmentDateRangeError;

  /// No description provided for @appointmentTimePreferenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Time preference (optional)'**
  String get appointmentTimePreferenceLabel;

  /// No description provided for @appointmentTimeMorning.
  ///
  /// In en, this message translates to:
  /// **'Morning'**
  String get appointmentTimeMorning;

  /// No description provided for @appointmentTimeAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Afternoon'**
  String get appointmentTimeAfternoon;

  /// No description provided for @appointmentTimeEvening.
  ///
  /// In en, this message translates to:
  /// **'Evening'**
  String get appointmentTimeEvening;

  /// No description provided for @appointmentTimeExact.
  ///
  /// In en, this message translates to:
  /// **'Exact time'**
  String get appointmentTimeExact;

  /// No description provided for @appointmentTimeExactSelected.
  ///
  /// In en, this message translates to:
  /// **'Exact: {time}'**
  String appointmentTimeExactSelected(String time);

  /// No description provided for @appointmentTimeNotSpecified.
  ///
  /// In en, this message translates to:
  /// **'Not specified'**
  String get appointmentTimeNotSpecified;

  /// No description provided for @appointmentTimeClear.
  ///
  /// In en, this message translates to:
  /// **'Clear time'**
  String get appointmentTimeClear;

  /// No description provided for @appointmentReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason for appointment'**
  String get appointmentReasonLabel;

  /// No description provided for @appointmentReasonHint.
  ///
  /// In en, this message translates to:
  /// **'Briefly describe your symptoms or question'**
  String get appointmentReasonHint;

  /// No description provided for @appointmentReasonRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Please enter the reason for your appointment.'**
  String get appointmentReasonRequiredError;

  /// No description provided for @appointmentReasonTooLongError.
  ///
  /// In en, this message translates to:
  /// **'Reason must be at most {max} characters.'**
  String appointmentReasonTooLongError(String max);

  /// No description provided for @appointmentReasonCounter.
  ///
  /// In en, this message translates to:
  /// **'{count}/{max}'**
  String appointmentReasonCounter(String count, String max);

  /// No description provided for @appointmentShareSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Share my health summary with the doctor'**
  String get appointmentShareSummaryTitle;

  /// No description provided for @appointmentShareSummarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Allow the doctor to view your health summary. You can switch it off any time.'**
  String get appointmentShareSummarySubtitle;

  /// No description provided for @appointmentSubmitButton.
  ///
  /// In en, this message translates to:
  /// **'Submit request'**
  String get appointmentSubmitButton;

  /// No description provided for @appointmentSubmitting.
  ///
  /// In en, this message translates to:
  /// **'Submitting request...'**
  String get appointmentSubmitting;

  /// No description provided for @appointmentRequestSuccess.
  ///
  /// In en, this message translates to:
  /// **'Appointment request sent.'**
  String get appointmentRequestSuccess;

  /// No description provided for @appointmentErrorLimitReached.
  ///
  /// In en, this message translates to:
  /// **'You already have 3 open appointments. Please complete or cancel one before requesting another.'**
  String get appointmentErrorLimitReached;

  /// No description provided for @appointmentErrorDuplicateOpen.
  ///
  /// In en, this message translates to:
  /// **'You already have an open appointment with this doctor.'**
  String get appointmentErrorDuplicateOpen;

  /// No description provided for @appointmentErrorDoctorNotFound.
  ///
  /// In en, this message translates to:
  /// **'This doctor is currently unavailable for appointments.'**
  String get appointmentErrorDoctorNotFound;

  /// No description provided for @appointmentErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Could not send appointment request. Please try again.'**
  String get appointmentErrorGeneric;

  /// No description provided for @myAppointmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'My Appointments'**
  String get myAppointmentsTitle;

  /// No description provided for @appointmentsSegmentUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get appointmentsSegmentUpcoming;

  /// No description provided for @appointmentsSegmentRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get appointmentsSegmentRequests;

  /// No description provided for @appointmentsSegmentPast.
  ///
  /// In en, this message translates to:
  /// **'Past'**
  String get appointmentsSegmentPast;

  /// No description provided for @appointmentsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading appointments...'**
  String get appointmentsLoading;

  /// No description provided for @appointmentsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load appointments. Please try again.'**
  String get appointmentsLoadError;

  /// No description provided for @appointmentsLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get appointmentsLoadMore;

  /// No description provided for @appointmentsLoadMoreError.
  ///
  /// In en, this message translates to:
  /// **'Could not load more appointments.'**
  String get appointmentsLoadMoreError;

  /// No description provided for @appointmentsEmptyUpcomingTitle.
  ///
  /// In en, this message translates to:
  /// **'No upcoming appointments'**
  String get appointmentsEmptyUpcomingTitle;

  /// No description provided for @appointmentsEmptyUpcomingMessage.
  ///
  /// In en, this message translates to:
  /// **'Confirmed appointments with a scheduled time will appear here.'**
  String get appointmentsEmptyUpcomingMessage;

  /// No description provided for @appointmentsEmptyRequestsTitle.
  ///
  /// In en, this message translates to:
  /// **'No pending requests'**
  String get appointmentsEmptyRequestsTitle;

  /// No description provided for @appointmentsEmptyRequestsMessage.
  ///
  /// In en, this message translates to:
  /// **'Find a doctor to request an appointment.'**
  String get appointmentsEmptyRequestsMessage;

  /// No description provided for @appointmentsEmptyPastTitle.
  ///
  /// In en, this message translates to:
  /// **'No past appointments'**
  String get appointmentsEmptyPastTitle;

  /// No description provided for @appointmentsEmptyPastMessage.
  ///
  /// In en, this message translates to:
  /// **'Completed, cancelled, declined, or expired appointments will appear here.'**
  String get appointmentsEmptyPastMessage;

  /// No description provided for @appointmentStatusRequested.
  ///
  /// In en, this message translates to:
  /// **'Requested'**
  String get appointmentStatusRequested;

  /// No description provided for @appointmentStatusConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get appointmentStatusConfirmed;

  /// No description provided for @appointmentStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get appointmentStatusCompleted;

  /// No description provided for @appointmentStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get appointmentStatusCancelled;

  /// No description provided for @appointmentStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get appointmentStatusRejected;

  /// No description provided for @appointmentStatusExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get appointmentStatusExpired;

  /// No description provided for @appointmentDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Appointment Details'**
  String get appointmentDetailTitle;

  /// No description provided for @appointmentDetailLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading appointment details...'**
  String get appointmentDetailLoading;

  /// No description provided for @appointmentDetailNotFound.
  ///
  /// In en, this message translates to:
  /// **'Appointment not found.'**
  String get appointmentDetailNotFound;

  /// No description provided for @appointmentDetailLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load appointment details.'**
  String get appointmentDetailLoadError;

  /// No description provided for @appointmentScheduledTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Scheduled time'**
  String get appointmentScheduledTimeLabel;

  /// No description provided for @appointmentPreferredDateValueLabel.
  ///
  /// In en, this message translates to:
  /// **'Preferred date'**
  String get appointmentPreferredDateValueLabel;

  /// No description provided for @appointmentPreferredTimeValueLabel.
  ///
  /// In en, this message translates to:
  /// **'Preferred time'**
  String get appointmentPreferredTimeValueLabel;

  /// No description provided for @appointmentReasonSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get appointmentReasonSectionTitle;

  /// No description provided for @appointmentStatusNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get appointmentStatusNoteLabel;

  /// No description provided for @appointmentTimelineTitle.
  ///
  /// In en, this message translates to:
  /// **'Status timeline'**
  String get appointmentTimelineTitle;

  /// No description provided for @appointmentTimelineRequested.
  ///
  /// In en, this message translates to:
  /// **'Request sent'**
  String get appointmentTimelineRequested;

  /// No description provided for @appointmentTimelineWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for doctor confirmation'**
  String get appointmentTimelineWaiting;

  /// No description provided for @appointmentTimelineConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed by doctor'**
  String get appointmentTimelineConfirmed;

  /// No description provided for @appointmentTimelineCompleted.
  ///
  /// In en, this message translates to:
  /// **'Appointment completed'**
  String get appointmentTimelineCompleted;

  /// No description provided for @appointmentTimelineRejected.
  ///
  /// In en, this message translates to:
  /// **'Declined by doctor'**
  String get appointmentTimelineRejected;

  /// No description provided for @appointmentTimelineCancelledByPatient.
  ///
  /// In en, this message translates to:
  /// **'Cancelled by you'**
  String get appointmentTimelineCancelledByPatient;

  /// No description provided for @appointmentTimelineCancelledByDoctor.
  ///
  /// In en, this message translates to:
  /// **'Cancelled by doctor'**
  String get appointmentTimelineCancelledByDoctor;

  /// No description provided for @appointmentTimelineCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get appointmentTimelineCancelled;

  /// No description provided for @appointmentTimelineExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired (preferred date passed without confirmation)'**
  String get appointmentTimelineExpired;

  /// No description provided for @appointmentSummaryPermissionUpdated.
  ///
  /// In en, this message translates to:
  /// **'Health summary sharing preference updated.'**
  String get appointmentSummaryPermissionUpdated;

  /// No description provided for @appointmentSummaryPermissionError.
  ///
  /// In en, this message translates to:
  /// **'Could not update health summary sharing preference.'**
  String get appointmentSummaryPermissionError;

  /// No description provided for @appointmentSummaryPermissionLocked.
  ///
  /// In en, this message translates to:
  /// **'Sharing preference can only be changed while the appointment is requested or confirmed.'**
  String get appointmentSummaryPermissionLocked;

  /// No description provided for @appointmentCancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel appointment'**
  String get appointmentCancelButton;

  /// No description provided for @appointmentCancelDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel this appointment?'**
  String get appointmentCancelDialogTitle;

  /// No description provided for @appointmentCancelDialogMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to cancel this appointment?'**
  String get appointmentCancelDialogMessage;

  /// No description provided for @appointmentCancelReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get appointmentCancelReasonLabel;

  /// No description provided for @appointmentCancelReasonHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Need to reschedule'**
  String get appointmentCancelReasonHint;

  /// No description provided for @appointmentCancelKeepButton.
  ///
  /// In en, this message translates to:
  /// **'Keep appointment'**
  String get appointmentCancelKeepButton;

  /// No description provided for @appointmentCancelConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Yes, cancel'**
  String get appointmentCancelConfirmButton;

  /// No description provided for @appointmentCancelSuccess.
  ///
  /// In en, this message translates to:
  /// **'Appointment cancelled.'**
  String get appointmentCancelSuccess;

  /// No description provided for @appointmentCancelError.
  ///
  /// In en, this message translates to:
  /// **'Could not cancel appointment. Please try again.'**
  String get appointmentCancelError;

  /// No description provided for @prescriptionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Prescriptions'**
  String get prescriptionsTitle;

  /// No description provided for @prescriptionsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading prescriptions...'**
  String get prescriptionsLoading;

  /// No description provided for @prescriptionsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load prescriptions. Please try again.'**
  String get prescriptionsLoadError;

  /// No description provided for @prescriptionsLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get prescriptionsLoadMore;

  /// No description provided for @prescriptionsLoadMoreError.
  ///
  /// In en, this message translates to:
  /// **'Could not load more prescriptions.'**
  String get prescriptionsLoadMoreError;

  /// No description provided for @prescriptionsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No prescriptions yet'**
  String get prescriptionsEmptyTitle;

  /// No description provided for @prescriptionsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Medicine lists shared by your doctor after an appointment will appear here.'**
  String get prescriptionsEmptyMessage;

  /// No description provided for @prescriptionMedicinesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} medicines'**
  String prescriptionMedicinesCount(String count);

  /// No description provided for @prescriptionStatusSent.
  ///
  /// In en, this message translates to:
  /// **'Pending review'**
  String get prescriptionStatusSent;

  /// No description provided for @prescriptionStatusConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get prescriptionStatusConfirmed;

  /// No description provided for @prescriptionStatusDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get prescriptionStatusDeclined;

  /// No description provided for @prescriptionReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Prescription Review'**
  String get prescriptionReviewTitle;

  /// No description provided for @prescriptionReviewLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading prescription...'**
  String get prescriptionReviewLoading;

  /// No description provided for @prescriptionReviewNotFound.
  ///
  /// In en, this message translates to:
  /// **'Prescription not found.'**
  String get prescriptionReviewNotFound;

  /// No description provided for @prescriptionReviewLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load prescription.'**
  String get prescriptionReviewLoadError;

  /// No description provided for @prescriptionAppointmentDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get prescriptionAppointmentDateLabel;

  /// No description provided for @prescriptionDoctorNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Doctor\'s note'**
  String get prescriptionDoctorNoteTitle;

  /// No description provided for @prescriptionMedicinesSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Medicines'**
  String get prescriptionMedicinesSectionTitle;

  /// No description provided for @prescriptionDurationDays.
  ///
  /// In en, this message translates to:
  /// **'{days} days'**
  String prescriptionDurationDays(String days);

  /// No description provided for @prescriptionEndDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Until {date}'**
  String prescriptionEndDateLabel(String date);

  /// No description provided for @prescriptionInteractionTitle.
  ///
  /// In en, this message translates to:
  /// **'Medicine check notes'**
  String get prescriptionInteractionTitle;

  /// No description provided for @prescriptionInteractionPair.
  ///
  /// In en, this message translates to:
  /// **'{newMed} with {activeMed}'**
  String prescriptionInteractionPair(String newMed, String activeMed);

  /// No description provided for @prescriptionInteractionAdviceFallback.
  ///
  /// In en, this message translates to:
  /// **'This list is small and not complete. No warning does not mean it is safe. Please ask your doctor or pharmacist.'**
  String get prescriptionInteractionAdviceFallback;

  /// No description provided for @prescriptionDisclaimerFallback.
  ///
  /// In en, this message translates to:
  /// **'This is the medicine list shared by your doctor through ShebaBondhu. It is not an official prescription; keep your official prescription.'**
  String get prescriptionDisclaimerFallback;

  /// No description provided for @prescriptionAddAllButton.
  ///
  /// In en, this message translates to:
  /// **'Add all'**
  String get prescriptionAddAllButton;

  /// No description provided for @prescriptionAddSelectedButton.
  ///
  /// In en, this message translates to:
  /// **'Add selected ({count})'**
  String prescriptionAddSelectedButton(String count);

  /// No description provided for @prescriptionDeclineButton.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get prescriptionDeclineButton;

  /// No description provided for @prescriptionDeclineDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Decline this medicine list?'**
  String get prescriptionDeclineDialogTitle;

  /// No description provided for @prescriptionDeclineDialogMessage.
  ///
  /// In en, this message translates to:
  /// **'None of these medicines will be added to your medicine list.'**
  String get prescriptionDeclineDialogMessage;

  /// No description provided for @prescriptionDeclineConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get prescriptionDeclineConfirmButton;

  /// No description provided for @prescriptionDeclineSuccess.
  ///
  /// In en, this message translates to:
  /// **'Medicine list declined.'**
  String get prescriptionDeclineSuccess;

  /// No description provided for @prescriptionActionError.
  ///
  /// In en, this message translates to:
  /// **'Could not complete request. Please try again.'**
  String get prescriptionActionError;

  /// No description provided for @prescriptionResultTitle.
  ///
  /// In en, this message translates to:
  /// **'Medicines updated'**
  String get prescriptionResultTitle;

  /// No description provided for @prescriptionResultAddedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} added to your medicines'**
  String prescriptionResultAddedCount(String count);

  /// No description provided for @prescriptionResultSkippedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} skipped (already active)'**
  String prescriptionResultSkippedCount(String count);

  /// No description provided for @prescriptionResultRemindersUpdated.
  ///
  /// In en, this message translates to:
  /// **'Your Medicine tab, Home dose card, and local reminders have been updated.'**
  String get prescriptionResultRemindersUpdated;

  /// No description provided for @doctorPatientAgeYears.
  ///
  /// In en, this message translates to:
  /// **'{age} yrs'**
  String doctorPatientAgeYears(String age);

  /// No description provided for @doctorAppointmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Appointments'**
  String get doctorAppointmentsTitle;

  /// No description provided for @doctorTabRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get doctorTabRequests;

  /// No description provided for @doctorTabUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get doctorTabUpcoming;

  /// No description provided for @doctorTabPast.
  ///
  /// In en, this message translates to:
  /// **'Past'**
  String get doctorTabPast;

  /// No description provided for @doctorRequestsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No pending requests'**
  String get doctorRequestsEmptyTitle;

  /// No description provided for @doctorRequestsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'New appointment requests from patients will appear here.'**
  String get doctorRequestsEmptyMessage;

  /// No description provided for @doctorUpcomingEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No upcoming appointments'**
  String get doctorUpcomingEmptyTitle;

  /// No description provided for @doctorUpcomingEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Confirmed appointments will appear here.'**
  String get doctorUpcomingEmptyMessage;

  /// No description provided for @doctorPastEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No past appointments'**
  String get doctorPastEmptyTitle;

  /// No description provided for @doctorPastEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Completed, cancelled, declined, or expired appointments will appear here.'**
  String get doctorPastEmptyMessage;

  /// No description provided for @doctorSummarySharedLabel.
  ///
  /// In en, this message translates to:
  /// **'Health summary shared'**
  String get doctorSummarySharedLabel;

  /// No description provided for @doctorSummaryNotSharedLabel.
  ///
  /// In en, this message translates to:
  /// **'Health summary not shared'**
  String get doctorSummaryNotSharedLabel;

  /// No description provided for @doctorConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get doctorConfirmButton;

  /// No description provided for @doctorRejectButton.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get doctorRejectButton;

  /// No description provided for @doctorConfirmDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm appointment'**
  String get doctorConfirmDialogTitle;

  /// No description provided for @doctorConfirmDialogDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Appointment date'**
  String get doctorConfirmDialogDateLabel;

  /// No description provided for @doctorConfirmDialogTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Appointment time (12-hour)'**
  String get doctorConfirmDialogTimeLabel;

  /// No description provided for @doctorConfirmDialogPastTimeError.
  ///
  /// In en, this message translates to:
  /// **'Please choose a date and time in the future.'**
  String get doctorConfirmDialogPastTimeError;

  /// No description provided for @doctorConfirmDialogSubmitButton.
  ///
  /// In en, this message translates to:
  /// **'Confirm appointment'**
  String get doctorConfirmDialogSubmitButton;

  /// No description provided for @doctorConfirmSuccess.
  ///
  /// In en, this message translates to:
  /// **'Appointment confirmed.'**
  String get doctorConfirmSuccess;

  /// No description provided for @doctorRejectDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Reject appointment request?'**
  String get doctorRejectDialogTitle;

  /// No description provided for @doctorRejectDialogMessage.
  ///
  /// In en, this message translates to:
  /// **'The patient will be notified that this request was declined.'**
  String get doctorRejectDialogMessage;

  /// No description provided for @doctorRejectReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get doctorRejectReasonLabel;

  /// No description provided for @doctorRejectReasonHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Unavailable on this date'**
  String get doctorRejectReasonHint;

  /// No description provided for @doctorRejectConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Reject request'**
  String get doctorRejectConfirmButton;

  /// No description provided for @doctorRejectSuccess.
  ///
  /// In en, this message translates to:
  /// **'Appointment request rejected.'**
  String get doctorRejectSuccess;

  /// No description provided for @doctorCompleteButton.
  ///
  /// In en, this message translates to:
  /// **'Mark completed'**
  String get doctorCompleteButton;

  /// No description provided for @doctorCompleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Mark appointment as completed?'**
  String get doctorCompleteConfirmTitle;

  /// No description provided for @doctorCompleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'This marks the consultation as finished.'**
  String get doctorCompleteConfirmMessage;

  /// No description provided for @doctorCompleteSuccess.
  ///
  /// In en, this message translates to:
  /// **'Appointment marked as completed.'**
  String get doctorCompleteSuccess;

  /// No description provided for @doctorCompleteTooEarlyHint.
  ///
  /// In en, this message translates to:
  /// **'Available after the scheduled appointment time.'**
  String get doctorCompleteTooEarlyHint;

  /// No description provided for @doctorCancelDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel confirmed appointment?'**
  String get doctorCancelDialogTitle;

  /// No description provided for @doctorCancelDialogMessage.
  ///
  /// In en, this message translates to:
  /// **'The patient will be notified about this cancellation.'**
  String get doctorCancelDialogMessage;

  /// No description provided for @doctorWritePrescriptionButton.
  ///
  /// In en, this message translates to:
  /// **'Write prescription'**
  String get doctorWritePrescriptionButton;

  /// No description provided for @doctorSentPrescriptionsButton.
  ///
  /// In en, this message translates to:
  /// **'Sent prescriptions'**
  String get doctorSentPrescriptionsButton;

  /// No description provided for @doctorSentPrescriptionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Sent Prescriptions'**
  String get doctorSentPrescriptionsTitle;

  /// No description provided for @doctorSentPrescriptionsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No sent prescriptions'**
  String get doctorSentPrescriptionsEmptyTitle;

  /// No description provided for @doctorSentPrescriptionsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Prescriptions you share with patients will appear here.'**
  String get doctorSentPrescriptionsEmptyMessage;

  /// No description provided for @doctorPatientBasicsTitle.
  ///
  /// In en, this message translates to:
  /// **'Patient basics'**
  String get doctorPatientBasicsTitle;

  /// No description provided for @doctorPatientNameUnknown.
  ///
  /// In en, this message translates to:
  /// **'Patient'**
  String get doctorPatientNameUnknown;

  /// No description provided for @doctorTimelineWaitingDoctor.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your confirmation'**
  String get doctorTimelineWaitingDoctor;

  /// No description provided for @doctorTimelineConfirmedByYou.
  ///
  /// In en, this message translates to:
  /// **'Confirmed by you'**
  String get doctorTimelineConfirmedByYou;

  /// No description provided for @doctorTimelineRejectedByYou.
  ///
  /// In en, this message translates to:
  /// **'Rejected by you'**
  String get doctorTimelineRejectedByYou;

  /// No description provided for @doctorTimelineCancelledByPatient.
  ///
  /// In en, this message translates to:
  /// **'Cancelled by patient'**
  String get doctorTimelineCancelledByPatient;

  /// No description provided for @doctorTimelineCancelledByYou.
  ///
  /// In en, this message translates to:
  /// **'Cancelled by you'**
  String get doctorTimelineCancelledByYou;

  /// No description provided for @doctorErrorInvalidTransition.
  ///
  /// In en, this message translates to:
  /// **'This appointment status has already changed. Please refresh and try again.'**
  String get doctorErrorInvalidTransition;

  /// No description provided for @doctorErrorScheduledTimePast.
  ///
  /// In en, this message translates to:
  /// **'The scheduled appointment time must be in the future.'**
  String get doctorErrorScheduledTimePast;

  /// No description provided for @doctorErrorNotApproved.
  ///
  /// In en, this message translates to:
  /// **'Your doctor account is not approved for this action yet.'**
  String get doctorErrorNotApproved;

  /// No description provided for @doctorErrorCompleteBeforeScheduledTime.
  ///
  /// In en, this message translates to:
  /// **'You can mark this appointment completed only after its scheduled time.'**
  String get doctorErrorCompleteBeforeScheduledTime;

  /// No description provided for @doctorErrorValidationFailed.
  ///
  /// In en, this message translates to:
  /// **'Please check the entered details and try again.'**
  String get doctorErrorValidationFailed;

  /// No description provided for @doctorErrorActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete this action. Please try again.'**
  String get doctorErrorActionFailed;

  /// No description provided for @doctorPrescriptionFormTitle.
  ///
  /// In en, this message translates to:
  /// **'Write Prescription'**
  String get doctorPrescriptionFormTitle;

  /// No description provided for @doctorPrescriptionSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Review Prescription'**
  String get doctorPrescriptionSummaryTitle;

  /// No description provided for @doctorPrescriptionMedicineItemHeader.
  ///
  /// In en, this message translates to:
  /// **'Medicine {number}'**
  String doctorPrescriptionMedicineItemHeader(String number);

  /// No description provided for @doctorPrescriptionMedicineNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Medicine name'**
  String get doctorPrescriptionMedicineNameLabel;

  /// No description provided for @doctorPrescriptionMedicineNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Amlodipine'**
  String get doctorPrescriptionMedicineNameHint;

  /// No description provided for @doctorPrescriptionDoseLabel.
  ///
  /// In en, this message translates to:
  /// **'Dose (optional)'**
  String get doctorPrescriptionDoseLabel;

  /// No description provided for @doctorPrescriptionDoseHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 5mg'**
  String get doctorPrescriptionDoseHint;

  /// No description provided for @doctorPrescriptionScheduleTimesMode.
  ///
  /// In en, this message translates to:
  /// **'Exact times'**
  String get doctorPrescriptionScheduleTimesMode;

  /// No description provided for @doctorPrescriptionScheduleFreqMode.
  ///
  /// In en, this message translates to:
  /// **'Frequency note'**
  String get doctorPrescriptionScheduleFreqMode;

  /// No description provided for @doctorPrescriptionAddTimeButton.
  ///
  /// In en, this message translates to:
  /// **'Add time'**
  String get doctorPrescriptionAddTimeButton;

  /// No description provided for @doctorPrescriptionFreqNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Frequency note'**
  String get doctorPrescriptionFreqNoteLabel;

  /// No description provided for @doctorPrescriptionFreqNoteHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 1+0+1 or twice daily'**
  String get doctorPrescriptionFreqNoteHint;

  /// No description provided for @doctorPrescriptionInstructionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Instructions (optional)'**
  String get doctorPrescriptionInstructionsLabel;

  /// No description provided for @doctorPrescriptionInstructionsHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. After meals'**
  String get doctorPrescriptionInstructionsHint;

  /// No description provided for @doctorPrescriptionDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Duration in days (optional)'**
  String get doctorPrescriptionDurationLabel;

  /// No description provided for @doctorPrescriptionDurationHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 30'**
  String get doctorPrescriptionDurationHint;

  /// No description provided for @doctorPrescriptionAddMedicineButton.
  ///
  /// In en, this message translates to:
  /// **'Add medicine'**
  String get doctorPrescriptionAddMedicineButton;

  /// No description provided for @doctorPrescriptionMaxItemsNotice.
  ///
  /// In en, this message translates to:
  /// **'Maximum of 10 medicines per prescription.'**
  String get doctorPrescriptionMaxItemsNotice;

  /// No description provided for @doctorPrescriptionNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note to patient (optional)'**
  String get doctorPrescriptionNoteLabel;

  /// No description provided for @doctorPrescriptionNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Any follow-up advice or instructions'**
  String get doctorPrescriptionNoteHint;

  /// No description provided for @doctorPrescriptionReviewButton.
  ///
  /// In en, this message translates to:
  /// **'Review & Send'**
  String get doctorPrescriptionReviewButton;

  /// No description provided for @doctorPrescriptionEditButton.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get doctorPrescriptionEditButton;

  /// No description provided for @doctorPrescriptionSendButton.
  ///
  /// In en, this message translates to:
  /// **'Send Prescription'**
  String get doctorPrescriptionSendButton;

  /// No description provided for @doctorPrescriptionSending.
  ///
  /// In en, this message translates to:
  /// **'Sending...'**
  String get doctorPrescriptionSending;

  /// No description provided for @doctorPrescriptionSendSuccess.
  ///
  /// In en, this message translates to:
  /// **'Prescription sent to patient.'**
  String get doctorPrescriptionSendSuccess;

  /// No description provided for @doctorPrescriptionSendError.
  ///
  /// In en, this message translates to:
  /// **'Could not send prescription. Please try again.'**
  String get doctorPrescriptionSendError;

  /// No description provided for @doctorPrescriptionErrorMedicineRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a medicine name.'**
  String get doctorPrescriptionErrorMedicineRequired;

  /// No description provided for @doctorPrescriptionErrorScheduleRequired.
  ///
  /// In en, this message translates to:
  /// **'Add at least one time or enter a frequency note.'**
  String get doctorPrescriptionErrorScheduleRequired;

  /// No description provided for @doctorPrescriptionErrorDurationInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number of days between 1 and 365.'**
  String get doctorPrescriptionErrorDurationInvalid;

  /// No description provided for @doctorPrescriptionErrorMaxItems.
  ///
  /// In en, this message translates to:
  /// **'You can add at most 10 medicines.'**
  String get doctorPrescriptionErrorMaxItems;

  /// No description provided for @doctorPrescriptionSummaryForPatient.
  ///
  /// In en, this message translates to:
  /// **'For {name}'**
  String doctorPrescriptionSummaryForPatient(String name);

  /// No description provided for @doctorPrescriptionDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Prescription Details'**
  String get doctorPrescriptionDetailTitle;

  /// No description provided for @doctorPrescriptionStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Patient status'**
  String get doctorPrescriptionStatusLabel;

  /// No description provided for @doctorAppointmentPrescriptionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Prescriptions for this appointment'**
  String get doctorAppointmentPrescriptionsTitle;

  /// No description provided for @doctorSummaryButton.
  ///
  /// In en, this message translates to:
  /// **'Doctor summary'**
  String get doctorSummaryButton;

  /// No description provided for @doctorSummarySheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Doctor summary PDF'**
  String get doctorSummarySheetTitle;

  /// No description provided for @doctorSummaryPeriodLabel.
  ///
  /// In en, this message translates to:
  /// **'Time period'**
  String get doctorSummaryPeriodLabel;

  /// No description provided for @doctorSummaryPeriodDays.
  ///
  /// In en, this message translates to:
  /// **'{days} days'**
  String doctorSummaryPeriodDays(String days);

  /// No description provided for @doctorSummaryLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language: {language}'**
  String doctorSummaryLanguageLabel(String language);

  /// No description provided for @doctorSummaryLanguageEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get doctorSummaryLanguageEn;

  /// No description provided for @doctorSummaryLanguageBn.
  ///
  /// In en, this message translates to:
  /// **'Bangla'**
  String get doctorSummaryLanguageBn;

  /// No description provided for @doctorSummaryNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note for the doctor (optional)'**
  String get doctorSummaryNoteLabel;

  /// No description provided for @doctorSummaryNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Add any symptoms, questions, or details to include'**
  String get doctorSummaryNoteHint;

  /// No description provided for @doctorSummaryNoteCounter.
  ///
  /// In en, this message translates to:
  /// **'{count}/{max}'**
  String doctorSummaryNoteCounter(String count, String max);

  /// No description provided for @doctorSummaryNoteTooLongError.
  ///
  /// In en, this message translates to:
  /// **'Note must be at most {max} characters.'**
  String doctorSummaryNoteTooLongError(String max);

  /// No description provided for @doctorSummaryPrivacyNotice.
  ///
  /// In en, this message translates to:
  /// **'This PDF contains your health information. You decide whom to send it to.'**
  String get doctorSummaryPrivacyNotice;

  /// No description provided for @doctorSummaryCreatePdfButton.
  ///
  /// In en, this message translates to:
  /// **'Create PDF'**
  String get doctorSummaryCreatePdfButton;

  /// No description provided for @doctorSummaryCreatingPdf.
  ///
  /// In en, this message translates to:
  /// **'Creating PDF...'**
  String get doctorSummaryCreatingPdf;

  /// No description provided for @pdfPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Doctor summary'**
  String get pdfPreviewTitle;

  /// No description provided for @pdfShareButton.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get pdfShareButton;

  /// No description provided for @pdfPrintButton.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get pdfPrintButton;

  /// No description provided for @pdfActionError.
  ///
  /// In en, this message translates to:
  /// **'Could not complete this PDF action. Please try again.'**
  String get pdfActionError;

  /// No description provided for @pdfErrorForbidden.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to view this summary.'**
  String get pdfErrorForbidden;

  /// No description provided for @pdfErrorSummaryNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'The patient has not shared their health summary for this appointment.'**
  String get pdfErrorSummaryNotAllowed;

  /// No description provided for @pdfErrorDoctorNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Only approved active doctors can view patient summaries.'**
  String get pdfErrorDoctorNotVerified;

  /// No description provided for @pdfErrorAppointmentNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Patient summary is only available for confirmed appointments.'**
  String get pdfErrorAppointmentNotConfirmed;

  /// No description provided for @pdfErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'You have created too many PDFs recently. Please wait a while and try again.'**
  String get pdfErrorRateLimited;

  /// No description provided for @pdfErrorBusy.
  ///
  /// In en, this message translates to:
  /// **'The PDF service is busy right now. Please try again in a moment.'**
  String get pdfErrorBusy;

  /// No description provided for @pdfErrorFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the PDF right now. Please try again.'**
  String get pdfErrorFailed;

  /// No description provided for @pdfErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No internet connection or the request timed out. Please try again.'**
  String get pdfErrorNetwork;

  /// No description provided for @pdfErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Could not load the PDF. Please try again.'**
  String get pdfErrorGeneric;

  /// No description provided for @chatSuggestedDoctorsTitle.
  ///
  /// In en, this message translates to:
  /// **'Suggested doctors'**
  String get chatSuggestedDoctorsTitle;

  /// No description provided for @appointmentSummaryAccessStatus.
  ///
  /// In en, this message translates to:
  /// **'Doctor can see your summary: {state}'**
  String appointmentSummaryAccessStatus(String state);

  /// No description provided for @appointmentSummaryStateOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get appointmentSummaryStateOn;

  /// No description provided for @appointmentSummaryStateOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get appointmentSummaryStateOff;

  /// No description provided for @appointmentSummaryLastViewed.
  ///
  /// In en, this message translates to:
  /// **'Last viewed by the doctor: {dateTime}'**
  String appointmentSummaryLastViewed(String dateTime);

  /// No description provided for @doctorPatientSummaryButton.
  ///
  /// In en, this message translates to:
  /// **'Patient summary'**
  String get doctorPatientSummaryButton;

  /// No description provided for @doctorPatientSummaryLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading patient summary...'**
  String get doctorPatientSummaryLoading;

  /// No description provided for @doctorSummaryNotSharedByPatient.
  ///
  /// In en, this message translates to:
  /// **'Not shared by the patient'**
  String get doctorSummaryNotSharedByPatient;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['bn', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
