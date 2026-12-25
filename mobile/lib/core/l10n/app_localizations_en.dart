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
  String get seeAll => 'See all';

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
    return 'A verification link has been sent to $email. Please verify your email to continue.';
  }

  @override
  String get emailNotVerifiedYet =>
      'Email is not verified yet. Please click the link sent to your email, or tap Resend.';

  @override
  String get registerStep2Title => 'Complete Your Profile';

  @override
  String get registerStep2SubtitlePatient =>
      'Step 2 of 2: Health Profile (Optional)';

  @override
  String get registerStep2SubtitleGuardian => 'Step 2 of 2: Guardian Details';

  @override
  String get registerStep2SubtitleDoctor => 'Step 2 of 2: Doctor Information';

  @override
  String get skipForNow => 'Skip for now';

  @override
  String get saveAndContinue => 'Save & Continue';

  @override
  String get saveChanges => 'Save Changes';

  @override
  String get profileSaved => 'Profile updated successfully';

  @override
  String get completeProfilePromptTitle => 'Complete your profile';

  @override
  String get completeProfilePromptSubtitlePatient =>
      'Add your health info, blood group and emergency contact for better care.';

  @override
  String get completeProfilePromptSubtitleGuardian =>
      'Add your WhatsApp number to receive emergency health alerts.';

  @override
  String get completeProfilePromptSubtitleDoctor =>
      'Add your BMDC registration number and specialty for verification.';

  @override
  String get completeProfileButton => 'Complete Profile';

  @override
  String get profileTitle => 'My Profile';

  @override
  String get editProfile => 'Edit Profile';

  @override
  String get viewProfile => 'Profile Details';

  @override
  String get personalInfo => 'Personal Information';

  @override
  String get healthInfo => 'Health Information';

  @override
  String get contactInfo => 'Contact Information';

  @override
  String get professionalInfo => 'Professional Information';

  @override
  String get conditionsLabel => 'Existing Health Conditions';

  @override
  String get conditionsHint => 'Select or enter health conditions';

  @override
  String get addCondition => 'Add condition';

  @override
  String get conditionDiabetes => 'Diabetes';

  @override
  String get conditionHypertension => 'Hypertension (High BP)';

  @override
  String get conditionHeartDisease => 'Heart Disease';

  @override
  String get conditionKidneyDisease => 'Kidney Disease';

  @override
  String get conditionAsthma => 'Asthma';

  @override
  String get allergiesLabel => 'Known Allergies';

  @override
  String get allergiesHint => 'e.g. Penicillin, Dust, Peanuts';

  @override
  String get addAllergy => 'Add allergy';

  @override
  String get bloodGroupLabel => 'Blood Group';

  @override
  String get bloodGroupHint => 'Select blood group';

  @override
  String get heightCmLabel => 'Height (cm)';

  @override
  String get heightCmHint => 'e.g. 165';

  @override
  String get weightKgLabel => 'Weight (kg)';

  @override
  String get weightKgHint => 'e.g. 68';

  @override
  String get emergencyContactLabel => 'Emergency Contact Phone';

  @override
  String get emergencyContactHint => '+8801XXXXXXXXX';

  @override
  String get whatsappNumberLabel => 'WhatsApp Number';

  @override
  String get whatsappNumberHint => '+8801XXXXXXXXX';

  @override
  String get whatsappNumberDesc =>
      'Emergency alerts and health updates will be shared via this number.';

  @override
  String get specialtyLabel => 'Medical Specialty';

  @override
  String get specialtyHint => 'e.g. Internal Medicine, Cardiology';

  @override
  String get specialtyRequired => 'Specialty is required';

  @override
  String get bmdcNumberLabel => 'BMDC Registration Number';

  @override
  String get bmdcNumberHint => 'e.g. A-12345';

  @override
  String get bmdcRequired => 'BMDC number is required';

  @override
  String get cityLabel => 'City';

  @override
  String get cityHint => 'e.g. Dhaka';

  @override
  String get areaLabel => 'Area / Locality';

  @override
  String get areaHint => 'e.g. Dhanmondi';

  @override
  String get chamberAddressLabel => 'Chamber / Hospital Address';

  @override
  String get chamberAddressHint => 'e.g. Room 402, Lab Aid Hospital';

  @override
  String get consultationFeeLabel => 'Consultation Fee';

  @override
  String get consultationFeeHint => 'e.g. 800 BDT';

  @override
  String get verificationStatusLabel => 'Verification Status';

  @override
  String get statusPending => 'Verification Pending';

  @override
  String get statusApproved => 'Approved';

  @override
  String get statusRejected => 'Rejected';

  @override
  String get doctorVerificationNote =>
      'Your profile will be reviewed by administrators before appearing in doctor searches.';

  @override
  String get noInfoProvided => 'Not provided';

  @override
  String get navHome => 'Home';

  @override
  String get navShebaAi => 'Sheba AI';

  @override
  String get navMedicine => 'Medicine';

  @override
  String get navDoctor => 'Doctor';

  @override
  String get navFamily => 'Family';

  @override
  String get comingSoon => 'Coming Soon';

  @override
  String get comingSoonDesc =>
      'This feature will be available in an upcoming update.';

  @override
  String get medicinesTitle => 'My Medicines';

  @override
  String get addMedicine => 'Add Medicine';

  @override
  String get noMedicinesTitle => 'No medicines added yet';

  @override
  String get noMedicinesDesc =>
      'Add your medicines to get timely reminders and track your doses.';

  @override
  String get loadingMedicines => 'Loading medicines...';

  @override
  String get failedToLoadMedicines => 'Failed to load medicines';

  @override
  String get editMedicine => 'Edit';

  @override
  String get deactivateMedicine => 'Deactivate';

  @override
  String get deactivateMedicineTitle => 'Deactivate Medicine';

  @override
  String deactivateMedicineConfirm(String name) {
    return 'Are you sure you want to deactivate $name? Future doses will no longer be scheduled.';
  }

  @override
  String get medicineDeactivated => 'Medicine deactivated successfully';

  @override
  String get deactivateFailed => 'Failed to deactivate medicine';

  @override
  String get addMedicineTitle => 'Add Medicine';

  @override
  String get editMedicineTitle => 'Edit Medicine';

  @override
  String get medicineNameLabel => 'Medicine Name';

  @override
  String get medicineNameHint => 'e.g. Metformin, Napa, Seclo';

  @override
  String get medicineNameRequired => 'Medicine name is required';

  @override
  String get doseLabel => 'Dose';

  @override
  String get doseHint => 'e.g. 500mg, 1 tablet, 10ml';

  @override
  String get doseRequired => 'Dose is required';

  @override
  String get frequencyLabel => 'Frequency';

  @override
  String get frequencyRequired => 'Please select frequency';

  @override
  String get freqOnce => 'Once daily';

  @override
  String get freqTwice => 'Twice daily';

  @override
  String get freqThrice => 'Three times daily';

  @override
  String get freqCustom => 'Custom';

  @override
  String get reminderTimesLabel => 'Reminder Times';

  @override
  String get addReminderTime => 'Add Time';

  @override
  String get reminderTimesRequired => 'At least one reminder time is required';

  @override
  String get instructionsLabel => 'Instructions (Optional)';

  @override
  String get instructionsHint => 'e.g. After meal, Before meal';

  @override
  String get instructionAfterMeal => 'After meal';

  @override
  String get instructionBeforeMeal => 'Before meal';

  @override
  String get instructionWithFood => 'With food';

  @override
  String get instructionAtBedtime => 'At bedtime';

  @override
  String get startDateLabel => 'Start Date';

  @override
  String get endDateLabel => 'End Date (Optional)';

  @override
  String get endDateBeforeStartDate => 'End date must be after start date';

  @override
  String get saveMedicine => 'Save Medicine';

  @override
  String get medicineSaved => 'Medicine saved successfully';

  @override
  String get medicineSaveFailed => 'Failed to save medicine';

  @override
  String get selectDate => 'Select date';

  @override
  String get clearDate => 'Clear';

  @override
  String get todaysMedicinesTitle => 'Today\'s Medicines';

  @override
  String get todaysMedicinesLoading => 'Loading today\'s medicines...';

  @override
  String get todaysMedicinesError => 'Could not load today\'s medicines';

  @override
  String get noDosesToday => 'No medicines scheduled for today';

  @override
  String get doseStatusPending => 'Pending';

  @override
  String get doseStatusTaken => 'Taken';

  @override
  String get doseStatusMissed => 'Missed';

  @override
  String get doseStatusTakenLate => 'Taken late';

  @override
  String get doseActionTaken => 'Taken';

  @override
  String get doseMarkedTaken => 'Dose marked as taken';

  @override
  String get doseMarkFailed =>
      'Failed to mark dose as taken. Please try again.';

  @override
  String get timeGroupMorning => 'Morning';

  @override
  String get timeGroupAfternoon => 'Afternoon';

  @override
  String get timeGroupEvening => 'Evening';

  @override
  String get timeGroupNight => 'Night';

  @override
  String get weeklyAdherenceTitle => 'Weekly Adherence';

  @override
  String weeklyAdherenceAverage(String pct) {
    return 'Average: $pct%';
  }

  @override
  String get weeklyAdherenceOverall => 'Overall Adherence';

  @override
  String get noAdherenceData =>
      'No adherence data available for the last 7 days';

  @override
  String get loadingAdherence => 'Loading weekly adherence...';

  @override
  String get failedToLoadAdherence => 'Failed to load adherence data';

  @override
  String get todayScheduleTitle => 'Today\'s Schedule';

  @override
  String get allMedicinesSectionTitle => 'My Medicine List';

  @override
  String get viewAllMedicines => 'View all';

  @override
  String dosesSummary(int taken, int total) {
    return '$taken of $total doses taken';
  }

  @override
  String get familyTitle => 'Family & Guardians';

  @override
  String get familyTitleGuardian => 'My Patients';

  @override
  String get inviteGuardian => 'Invite a guardian';

  @override
  String get inviteCardTitle => 'Guardian Invite Code';

  @override
  String get inviteCardSubtitle =>
      'Share this code with your family member or guardian to connect.';

  @override
  String codeExpiresAt(String time) {
    return 'Expires: $time';
  }

  @override
  String get codeExpiresIn => 'Valid for 48 hours';

  @override
  String get copyCode => 'Copy Code';

  @override
  String get codeCopied => 'Invite code copied to clipboard';

  @override
  String get shareCode => 'Share Code';

  @override
  String get shareSubject => 'ShebaBondhu Guardian Invite Code';

  @override
  String shareMessage(String code) {
    return 'Use this invite code to connect with me on ShebaBondhu: $code. It expires in 48 hours.';
  }

  @override
  String get generatingCode => 'Generating code...';

  @override
  String get generateNewCode => 'Generate new code';

  @override
  String get generateCodeFailed => 'Failed to generate invite code';

  @override
  String get guardiansListTitle => 'Connected Guardians';

  @override
  String get pendingRequestsTitle => 'Pending Requests';

  @override
  String get activeGuardiansTitle => 'Active Guardians';

  @override
  String get noGuardiansTitle => 'No guardians connected';

  @override
  String get noGuardiansDesc =>
      'Invite a family member or caregiver to monitor your health and receive alerts.';

  @override
  String get familyStatusPending => 'Pending';

  @override
  String get familyStatusActive => 'Active';

  @override
  String get accept => 'Accept';

  @override
  String get decline => 'Decline';

  @override
  String get remove => 'Remove';

  @override
  String get removeGuardianTitle => 'Remove Guardian';

  @override
  String removeGuardianConfirm(String name) {
    return 'Are you sure you want to remove $name? They will no longer have access to your health updates.';
  }

  @override
  String get removePatientTitle => 'Remove Patient';

  @override
  String removePatientConfirm(String name) {
    return 'Are you sure you want to disconnect from $name? You will no longer receive their health alerts.';
  }

  @override
  String get guardianRemoved => 'Guardian removed successfully';

  @override
  String get patientRemoved => 'Disconnected from patient';

  @override
  String get requestAccepted => 'Guardian request accepted';

  @override
  String get requestDeclined => 'Guardian request declined';

  @override
  String get connectWithPatient => 'Connect with a patient';

  @override
  String get connectScreenTitle => 'Connect with Patient';

  @override
  String get connectScreenSubtitle =>
      'Enter the 8-character invite code provided by the patient.';

  @override
  String get inviteCodeLabel => 'Invite Code';

  @override
  String get inviteCodeHint => 'e.g. A7X9K2BM';

  @override
  String get inviteCodeRequired => 'Invite code is required';

  @override
  String get inviteCodeLength => 'Invite code must be 8 characters';

  @override
  String get connectButton => 'Connect';

  @override
  String get connecting => 'Connecting...';

  @override
  String get connectSuccess => 'Connection request sent successfully';

  @override
  String get errorInvalidCode =>
      'Invalid invite code. Please check and try again.';

  @override
  String get errorExpiredCode =>
      'This invite code has expired. Please ask the patient for a new code.';

  @override
  String get errorAlreadyUsedCode => 'This invite code has already been used.';

  @override
  String get errorRateLimited =>
      'Too many failed attempts. Please try again in an hour.';

  @override
  String get errorAlreadyConnected =>
      'You are already connected or have a pending request with this patient.';

  @override
  String get errorSelfConnect => 'You cannot connect to yourself.';

  @override
  String get noPatientsTitle => 'No patients connected';

  @override
  String get noPatientsDesc =>
      'Connect with a patient using their invite code to monitor their health.';

  @override
  String get guardianDashboardComingSoon => 'Patient dashboard coming soon';

  @override
  String guardianDashboardSubtitle(String name) {
    return 'Health trends, dose adherence, and alert history for $name will be available in Slice 6.2.';
  }

  @override
  String get connectedPatientsTitle => 'Connected Patients';

  @override
  String get dashboardComingSoon => 'Dashboard coming soon';

  @override
  String get familyNotificationTitle => 'Family Update';

  @override
  String get alertsChannelName => 'Alerts';

  @override
  String get alertsChannelDescription =>
      'High-importance alerts for missed doses and urgent updates';

  @override
  String get healthSnapshotTitle => 'Health Snapshot';

  @override
  String get readingsSectionLink => 'Readings';

  @override
  String get noReadingsYet => 'No readings yet';

  @override
  String get addReading => 'Add reading';

  @override
  String get healthSnapshotLoading => 'Loading readings...';

  @override
  String get healthSnapshotError => 'Could not load readings';

  @override
  String get latestSugarLabel => 'Sugar';

  @override
  String get latestBpLabel => 'Blood Pressure';

  @override
  String measuredAtLabel(String time) {
    return 'Measured $time';
  }

  @override
  String get trendUpTooltip => 'Trend: up';

  @override
  String get trendDownTooltip => 'Trend: down';

  @override
  String get trendStableTooltip => 'Trend: stable';

  @override
  String get addReadingTitle => 'Add Reading';

  @override
  String get readingTypeSugar => 'Sugar';

  @override
  String get readingTypeBp => 'Blood pressure';

  @override
  String get sugarValueLabel => 'Blood Sugar';

  @override
  String get sugarValueHintMgDl => '20 – 600';

  @override
  String get sugarValueHintMmolL => '1.1 – 33.3';

  @override
  String get sugarUnitLabel => 'Unit';

  @override
  String get unitMgDl => 'mg/dL';

  @override
  String get unitMmolL => 'mmol/L';

  @override
  String get unitMmHg => 'mmHg';

  @override
  String get sugarContextLabel => 'When measured (Optional)';

  @override
  String get contextFasting => 'Fasting';

  @override
  String get contextAfterMeal => 'After meal';

  @override
  String get contextRandom => 'Random';

  @override
  String get bpSystolicLabel => 'Systolic (Top)';

  @override
  String get bpSystolicHint => '60 – 300';

  @override
  String get bpDiastolicLabel => 'Diastolic (Bottom)';

  @override
  String get bpDiastolicHint => '30 – 200';

  @override
  String get readingDateLabel => 'Date';

  @override
  String get readingTimeLabel => 'Time';

  @override
  String get readingNotesLabel => 'Notes (Optional)';

  @override
  String get readingNotesHint => 'Optional note';

  @override
  String get saveReading => 'Save Reading';

  @override
  String get readingSaved => 'Reading saved';

  @override
  String get readingSaveFailed => 'Failed to save reading';

  @override
  String get sugarRequired => 'Please enter a sugar value';

  @override
  String get sugarInvalidNumber => 'Please enter a valid number';

  @override
  String get sugarRangeMgDl => 'Enter a value between 20 and 600 mg/dL';

  @override
  String get sugarRangeMmolL => 'Enter a value between 1.1 and 33.3 mmol/L';

  @override
  String get systolicRequired => 'Please enter systolic pressure';

  @override
  String get diastolicRequired => 'Please enter diastolic pressure';

  @override
  String get bpWholeNumber => 'Please enter a whole number';

  @override
  String get systolicRangeError => 'Systolic must be between 60 and 300 mmHg';

  @override
  String get diastolicRangeError => 'Diastolic must be between 30 and 200 mmHg';

  @override
  String get systolicGreaterThanDiastolic =>
      'Systolic must be greater than diastolic';

  @override
  String get measuredAtFutureError =>
      'Measurement time cannot be in the future';

  @override
  String get measuredAtTooOldError =>
      'Measurement time cannot be older than 30 days';

  @override
  String get readingsHistoryTitle => 'Readings';

  @override
  String get days7Filter => '7 days';

  @override
  String get days30Filter => '30 days';

  @override
  String get trendChartTitle => 'Trend';

  @override
  String sugarAxisLabel(String unit) {
    return 'Sugar ($unit)';
  }

  @override
  String get bpAxisLabel => 'BP (mmHg)';

  @override
  String get systolicLegend => 'Systolic';

  @override
  String get diastolicLegend => 'Diastolic';

  @override
  String get noTrendData => 'No readings in this period';

  @override
  String get noHistoryReadings => 'No readings recorded in this period';

  @override
  String get loadingReadingsHistory => 'Loading reading history...';

  @override
  String get failedToLoadReadingsHistory => 'Failed to load reading history';

  @override
  String readingAverageStat(String value) {
    return 'Avg: $value';
  }

  @override
  String get guardianStatusGreen => 'All taken / nothing due';

  @override
  String get guardianStatusYellow => 'A dose is late';

  @override
  String get guardianStatusRed => 'Missed';

  @override
  String get goToFamilyToConnect => 'Go to Family tab to connect';

  @override
  String get loadingPatients => 'Loading connected patients...';

  @override
  String get failedToLoadPatients => 'Could not load connected patients';

  @override
  String patientDashboardTitle(String name) {
    return '$name\'s Health';
  }

  @override
  String get patientDashboardDefaultTitle => 'Patient Dashboard';

  @override
  String get loadingPatientDashboard => 'Loading patient dashboard...';

  @override
  String get failedToLoadPatientDashboard => 'Could not load patient status';

  @override
  String get todaysMedicineStatusTitle => 'Today\'s Medicine Status';

  @override
  String adherencePctLabel(String pct) {
    return '$pct% adherence';
  }

  @override
  String get countTakenLabel => 'Taken';

  @override
  String get countMissedLabel => 'Missed';

  @override
  String get countPendingLabel => 'Pending';

  @override
  String get callOnWhatsApp => 'Call on WhatsApp';

  @override
  String get whatsappUnavailableHint =>
      'Patient has not added a phone number for WhatsApp.';

  @override
  String get whatsappCannotOpen => 'Could not open WhatsApp on this device.';

  @override
  String get doctorButtonLabel => 'Doctor';

  @override
  String get latestReadingsTitle => 'Latest Readings & Trends';

  @override
  String get sugarTrendTitle => 'Blood Sugar Trend';

  @override
  String get bpTrendTitle => 'Blood Pressure Trend';

  @override
  String get alertHistoryTitle => 'Alert History';

  @override
  String get loadingAlerts => 'Loading alerts...';

  @override
  String get failedToLoadAlerts => 'Could not load alert history';

  @override
  String get noAlertsYet => 'No alerts recorded yet';

  @override
  String get loadMoreAlerts => 'Load more';

  @override
  String get missedDoseDetailsLabel => 'Missed doses:';

  @override
  String get accessRemovedByPatient => 'Access removed by the patient';

  @override
  String get chatDisclaimer =>
      'This is guidance, not a diagnosis. In an emergency call 999.';

  @override
  String get chatInputHint => 'Ask or try: \"My fasting sugar is 7.2 mmol/L\"';

  @override
  String get chatSendTooltip => 'Send message';

  @override
  String chatCharCounter(String count, String max) {
    return '$count/$max';
  }

  @override
  String get chatTypingIndicator => 'Sheba AI is typing...';

  @override
  String get chatMessageCopied => 'Message copied';

  @override
  String get chatCopyTooltip => 'Long press to copy message';

  @override
  String get chatEmptyTitle => 'Ask Sheba AI';

  @override
  String get chatEmptySubtitle =>
      'Ask a question about your health or symptoms in Bangla or English.';

  @override
  String get chatExamplePromptsHeader => 'Quick actions';

  @override
  String get chatQuickActionAddMedicine => 'Add a medicine';

  @override
  String get chatQuickActionAddMedicineExample =>
      'Add Metformin 500mg at 8:00 AM and 9:00 PM after meal';

  @override
  String get chatQuickActionRecordSugar => 'Record sugar';

  @override
  String get chatQuickActionRecordSugarExample =>
      'My fasting sugar is 7.2 mmol/L';

  @override
  String get chatQuickActionTookMedicine => 'I took my medicine';

  @override
  String get chatQuickActionTookMedicineExample => 'I took my morning medicine';

  @override
  String get chatQuickActionTodayMedicines => 'Today\'s medicines';

  @override
  String get chatQuickActionTodayMedicinesQuery =>
      'What are my medicines for today?';

  @override
  String get chatLoadingMessages => 'Loading conversation...';

  @override
  String get chatLoadError => 'Could not load conversation. Please try again.';

  @override
  String get chatRateLimitReached =>
      'You have reached today\'s chat limit. Please try again tomorrow.';

  @override
  String get chatInputDisabledTomorrowHint =>
      'Daily limit reached — available again tomorrow';

  @override
  String get chatErrorLlmUnavailable =>
      'AI assistant is temporarily unavailable. Please try again later.';

  @override
  String get chatErrorNetwork => 'No internet connection. Please try again.';

  @override
  String get chatErrorServiceNotAvailable =>
      'Service is currently not available.';

  @override
  String get chatSessionsTooltip => 'Past chats';

  @override
  String get chatSessionsTitle => 'Chat History';

  @override
  String get chatNewChat => 'New chat';

  @override
  String get chatUntitledSession => 'Conversation';

  @override
  String get chatSessionsLoading => 'Loading past chats...';

  @override
  String get chatSessionsEmptyTitle => 'No past chats yet';

  @override
  String get chatSessionsEmptySubtitle =>
      'Start a new chat to ask Sheba AI a health question.';

  @override
  String get chatSessionsError =>
      'Could not load past chats. Please try again.';

  @override
  String get triageYellowMessage => 'Please see a doctor soon';

  @override
  String get findADoctor => 'Find a doctor';

  @override
  String get emergencySeriousTitle => 'This may be serious';

  @override
  String get call999 => 'Call 999';

  @override
  String get nearestHospitals => 'Nearest hospitals';

  @override
  String get guardianNotifiedStatus => 'Your guardian has been notified';

  @override
  String get guardianAlertFailedStatus =>
      'Alert could not be sent, please call someone';

  @override
  String get noGuardianConnectedStatus => 'No guardian connected';

  @override
  String get connectAGuardian => 'Connect a guardian';

  @override
  String get selfHarmSupportiveMessage =>
      'You are not alone. Please reach out to someone you trust or call for help right now.';

  @override
  String get dialerLaunchFailed =>
      'Could not open the phone dialer. Please call 999.';

  @override
  String get mapsLaunchFailed => 'Could not open Maps on this device.';

  @override
  String get locationExplanationTitle => 'Location for Emergencies';

  @override
  String get locationExplanationBody =>
      'ShebaBondhu requests location access to share your location with your guardian in an emergency.';

  @override
  String get notNow => 'Not now';

  @override
  String get allowLocation => 'Continue';

  @override
  String alertLatestReadingLabel(String reading) {
    return 'Latest reading: $reading';
  }

  @override
  String get openLocationInMaps => 'Open location in Maps';

  @override
  String get viewPatientDashboardAction => 'View';

  @override
  String get voiceMicStartTooltip => 'Start voice input';

  @override
  String get voiceMicStopTooltip => 'Stop voice input';

  @override
  String get voiceListeningIndicator => 'Listening... Tap mic to stop';

  @override
  String get voiceBanglaUnavailable =>
      'Bangla voice input is not available on this phone, please type';

  @override
  String get voicePermissionDenied =>
      'Microphone permission was denied. Please allow microphone access or type your message.';

  @override
  String get voicePermissionPermanentlyDenied =>
      'Microphone permission is turned off. Open Settings to allow microphone access, or type your message.';

  @override
  String get voiceOpenSettings => 'Open Settings';

  @override
  String get voiceNoSpeechDetected =>
      'No speech detected. Tap the microphone to try again, or type your message.';

  @override
  String get voiceErrorGeneric =>
      'Voice input could not complete. Please try again or type your message.';

  @override
  String get voiceUnavailableOnDevice =>
      'Voice input is not available on this phone, please type.';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String debugApiUrl(String url) {
    return 'API: $url';
  }

  @override
  String get verifyEmailStep1 =>
      'Open your email inbox (check Spam or Promotions too).';

  @override
  String get verifyEmailStep2 =>
      'Tap the verification link sent by ShebaBondhu.';

  @override
  String get verifyEmailStep3 => 'Return here and tap \"I verified\" below.';

  @override
  String get step1Of2 => 'Step 1 of 2';

  @override
  String get step2Of2 => 'Step 2 of 2';

  @override
  String get languageBnDesc => 'Read menus, reminders, and Sheba AI in Bangla';

  @override
  String get languageEnDesc => 'Read menus, reminders, and Sheba AI in English';

  @override
  String get dobInvalidFormat => 'Invalid date format (YYYY-MM-DD)';

  @override
  String get selectDobTooltip => 'Pick date from calendar';

  @override
  String get bodyInfoSectionTitle => 'Body Information';

  @override
  String get emergencyContactSectionTitle => 'Emergency Contact';

  @override
  String get heightRangeError => 'Enter 1–300 cm';

  @override
  String get weightRangeError => 'Enter 1–500 kg';

  @override
  String get greetingMorning => 'Good morning';

  @override
  String get greetingAfternoon => 'Good afternoon';

  @override
  String get greetingEvening => 'Good evening';

  @override
  String get greetingNight => 'Good night';

  @override
  String greetingMorningWithName(String name) {
    return 'Good morning, $name';
  }

  @override
  String greetingAfternoonWithName(String name) {
    return 'Good afternoon, $name';
  }

  @override
  String greetingEveningWithName(String name) {
    return 'Good evening, $name';
  }

  @override
  String greetingNightWithName(String name) {
    return 'Good night, $name';
  }

  @override
  String get familyStatusSectionTitle => 'Family Status';

  @override
  String get loadingGuardians => 'Loading family status...';

  @override
  String get failedToLoadGuardians => 'Could not load family status';

  @override
  String get healthSnapshotEmptyDesc =>
      'Record your blood sugar or blood pressure to track your daily health.';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get medicineActive => 'Active';

  @override
  String get medicineInactive => 'Inactive';

  @override
  String get endDateShortLabel => 'End Date';

  @override
  String get exactAlarmsDisabledTitle => 'Exact Alarms Disabled';

  @override
  String get exactAlarmsDisabledDesc =>
      'Reminders may be delayed by system battery saving. Enable exact alarms in Settings for precise reminder times.';

  @override
  String get testReminderTooltip => 'Test reminder (10s)';

  @override
  String get testReminderScheduled =>
      'Test reminder scheduled for 10 seconds from now';

  @override
  String get viewWeeklyAdherenceSub =>
      'See your 7-day dose history and progress';

  @override
  String get medicineBasicInfoSection => 'Medicine Details';

  @override
  String get medicineScheduleSection => 'Schedule & Reminders';

  @override
  String get medicineInstructionsDurationSection => 'Instructions & Duration';

  @override
  String get adherenceLast7DaysSub =>
      'Based on scheduled doses over the last 7 days';

  @override
  String adherenceDaysTracked(String count) {
    return '$count days tracked';
  }

  @override
  String get adherenceLegendGood => 'On track (80%+)';

  @override
  String get adherenceLegendModerate => 'Moderate (50–79%)';

  @override
  String get adherenceLegendPoor => 'Needs attention (<50%)';

  @override
  String get adherenceStatusGood => 'On track';

  @override
  String get adherenceStatusModerate => 'Moderate';

  @override
  String get adherenceStatusPoor => 'Needs attention';

  @override
  String get weekdayMonShort => 'Mon';

  @override
  String get weekdayTueShort => 'Tue';

  @override
  String get weekdayWedShort => 'Wed';

  @override
  String get weekdayThuShort => 'Thu';

  @override
  String get weekdayFriShort => 'Fri';

  @override
  String get weekdaySatShort => 'Sat';

  @override
  String get weekdaySunShort => 'Sun';

  @override
  String get readingStatusNormal => 'Normal';

  @override
  String get readingStatusHigh => 'High';

  @override
  String get readingStatusLow => 'Low';

  @override
  String get readingLatestLabel => 'Latest reading';

  @override
  String get normalRangeLegend => 'Normal range';

  @override
  String get triageYellowTitle => 'Doctor recommended';

  @override
  String get chatSessionSeverityUrgent => 'Urgent';

  @override
  String get chatSessionSeverityCaution => 'Doctor advised';

  @override
  String get relativeDateToday => 'Today';

  @override
  String get relativeDateYesterday => 'Yesterday';

  @override
  String relativeDateDaysAgo(String count) {
    return '$count days ago';
  }

  @override
  String chatSessionMessageCount(String count) {
    return '$count messages';
  }

  @override
  String get familyGuardianVisibilityNote =>
      'Guardians can view your medicine adherence, vitals, and emergency alerts.';

  @override
  String get familyPermissionVitals => 'Vitals';

  @override
  String get familyPermissionMedicines => 'Medicines';

  @override
  String get familyPermissionAlerts => 'Emergency alerts';

  @override
  String get inviteStepsTitle => 'How to connect';

  @override
  String get inviteStep1 =>
      'Share this 8-character code with your family member or guardian.';

  @override
  String get inviteStep2 =>
      'Ask them to open ShebaBondhu, go to Family, and enter the code.';

  @override
  String get inviteStep3 =>
      'Approve their connection request when it appears in your Family tab.';

  @override
  String get connectWithCode => 'Connect with code';

  @override
  String get relativeTimeJustNow => 'Just now';

  @override
  String relativeTimeMinutesAgo(String count) {
    return '$count min ago';
  }

  @override
  String relativeTimeHoursAgo(String count) {
    return '$count hr ago';
  }

  @override
  String get noAlertsSubtitle =>
      'Missed dose alerts and urgent health updates will appear here.';

  @override
  String get accountSection => 'Account';

  @override
  String get languageSection => 'Language';

  @override
  String get signOutConfirmTitle => 'Sign out?';

  @override
  String get signOutConfirmMessage =>
      'You will need to sign in again to access your health records.';

  @override
  String get appearanceSection => 'Appearance';

  @override
  String get themeModeLabel => 'Theme';

  @override
  String get themeModeSystem => 'System';

  @override
  String get themeModeLight => 'Light';

  @override
  String get themeModeDark => 'Dark';

  @override
  String get languageBnShort => 'বাংলা';

  @override
  String get languageUpdateError =>
      'Could not update language. Please try again.';

  @override
  String get doseTakenSheetTitle => 'When did you take it?';

  @override
  String get doseTakenChoiceJustNow => 'Just now';

  @override
  String doseTakenChoiceScheduled(String time) {
    return 'At the scheduled time ($time)';
  }

  @override
  String get doseTakenChoiceAnother => 'Another time';

  @override
  String get doseTakenSelectTime => 'Select time';

  @override
  String doseTakenAllowedRangeHint(String start, String end) {
    return 'Allowed: $start – $end';
  }

  @override
  String doseTakenTimeBeforeAllowed(String time) {
    return 'Time cannot be earlier than $time';
  }

  @override
  String get doseTakenTimeInFuture => 'Time cannot be in the future';

  @override
  String doseAvailableFrom(String time) {
    return 'Available from $time';
  }

  @override
  String get doseErrorTooEarly => 'It is too early to mark this dose as taken.';

  @override
  String doseErrorTooEarlyWithTime(String time) {
    return 'Too early to mark this dose. Available from $time.';
  }

  @override
  String get doseErrorFutureTime => 'Taken time cannot be in the future.';

  @override
  String get doseMarkedTakenSnackbar => 'Marked as taken.';

  @override
  String get undoAction => 'Undo';

  @override
  String get doseMarkAsNotTaken => 'Mark as not taken';

  @override
  String get doseUndoConfirmTitle => 'Mark as not taken?';

  @override
  String doseUndoConfirmMessage(String name) {
    return 'Are you sure you want to mark $name as not taken?';
  }

  @override
  String get doseMarkedNotTaken => 'Marked as not taken.';

  @override
  String get doseErrorUndoLimit => 'Undo limit reached for this dose.';

  @override
  String get doseUndoFailed => 'Could not undo dose. Please try again.';

  @override
  String doseChipTakenAt(String time) {
    return 'Taken $time';
  }

  @override
  String doseChipTakenLateAt(String time) {
    return 'Taken late $time';
  }

  @override
  String doseChipTakenRecordedLater(String time) {
    return 'Taken $time (recorded later)';
  }

  @override
  String doseRecordedAt(String time) {
    return 'Recorded at $time';
  }

  @override
  String get doseMoreActionsTooltip => 'More actions';

  @override
  String get actionConfirmButton => 'Confirm';

  @override
  String get actionEditButton => 'Edit';

  @override
  String get actionCancelButton => 'Cancel';

  @override
  String get actionConfirmingLabel => 'Saving...';

  @override
  String get actionCancellingLabel => 'Cancelling...';

  @override
  String get actionYesNoHint => 'You can also say yes or no';

  @override
  String actionTimeLeftMinutesSeconds(String minutes, String seconds) {
    return '${minutes}m ${seconds}s left';
  }

  @override
  String actionTimeLeftSeconds(String seconds) {
    return '${seconds}s left';
  }

  @override
  String get actionStatusConfirmed => 'Confirmed';

  @override
  String get actionStatusCancelled => 'Cancelled';

  @override
  String get actionStatusExpired =>
      'This confirmation has expired. Please ask again if you still want to make this change.';

  @override
  String get actionStatusAlreadyDone =>
      'This action has already been completed or cancelled.';

  @override
  String get actionErrorGeneric =>
      'Could not complete this action. Please try again.';

  @override
  String actionCardSemanticLabel(String title) {
    return 'Action confirmation: $title';
  }

  @override
  String actionConfirmSemanticLabel(String title) {
    return 'Confirm $title';
  }

  @override
  String actionEditSemanticLabel(String title) {
    return 'Edit $title';
  }

  @override
  String actionCancelSemanticLabel(String title) {
    return 'Cancel $title';
  }

  @override
  String get actionWarningSemanticLabel => 'Important note';

  @override
  String get voiceSection => 'Voice';

  @override
  String get voiceAutoSendSettingTitle => 'Send voice messages automatically';

  @override
  String get voiceAutoSendSettingSubtitle =>
      'Wait 3 seconds after speaking, then send automatically. Actions still require your confirmation.';

  @override
  String voiceAutoSendingLabel(String seconds) {
    return 'Sending… (${seconds}s)';
  }

  @override
  String get voiceAutoSendCancelSemantic => 'Cancel automatic sending';

  @override
  String get chatFromMedicineList => 'From your medicine list';

  @override
  String get chatOpenMedicineTab => 'Open Medicine tab';

  @override
  String get chatInteractionInfoLabel => 'Medicine check info';

  @override
  String get chatQuickActionCheckMedicine => 'Check a medicine';

  @override
  String get chatCheckMedicineDialogTitle => 'Check a medicine';

  @override
  String get chatCheckMedicineFieldLabel => 'Medicine name';

  @override
  String get chatCheckMedicineFieldHint => 'e.g. Napa, Aspirin';

  @override
  String get chatCheckMedicineSubmitButton => 'Check';

  @override
  String chatCheckMedicineQuery(String name) {
    return 'Can I take $name with my medicines?';
  }

  @override
  String get navProfile => 'Profile';

  @override
  String get doctorHomeAppointmentsComingSoon => 'Appointments coming soon';

  @override
  String get doctorHomeAppointmentsComingSoonDesc =>
      'You will be able to view and manage patient appointment requests here soon.';

  @override
  String get doctorStatusBannerPending =>
      'Your account is waiting for verification, patients cannot see you yet.';

  @override
  String get doctorStatusBannerApproved =>
      'Your account is verified. Patients can now find your profile.';

  @override
  String get doctorStatusBannerRejected =>
      'Your verification request was not approved. Please review your details and update your profile.';

  @override
  String get specialtySelectHint => 'Select medical specialty';

  @override
  String get specialtyOtherLabel => 'Other Specialty';

  @override
  String get specialtyOtherHint => 'Enter your specialty';

  @override
  String get specialtyOtherRequired => 'Please specify your specialty';

  @override
  String get specialtyOtherTooLong =>
      'Specialty must be at most 100 characters';

  @override
  String get citySelectHint => 'Select city';

  @override
  String get doctorSearchTitle => 'Find a Doctor';

  @override
  String get doctorSearchNameLabel => 'Doctor name';

  @override
  String get doctorSearchNameHint => 'Search by name';

  @override
  String get doctorSearchAllSpecialties => 'All specialties';

  @override
  String get doctorSearchAllCities => 'All cities';

  @override
  String get doctorSearchAreaOptionalLabel => 'Area (optional)';

  @override
  String get doctorSearchButton => 'Search';

  @override
  String get doctorSearchClearFilters => 'Clear filters';

  @override
  String get doctorSearchLoading => 'Searching doctors...';

  @override
  String get doctorSearchEmptyTitle => 'No doctors found';

  @override
  String get doctorSearchEmptyMessage =>
      'Try clearing a filter or searching in another area.';

  @override
  String get doctorSearchError => 'Could not load doctors. Please try again.';

  @override
  String get doctorSearchLoadMore => 'Load more';

  @override
  String get doctorSearchLoadingMore => 'Loading more doctors...';

  @override
  String get doctorSearchLoadMoreError => 'Could not load more doctors.';

  @override
  String doctorSearchResultsCount(String count) {
    return '$count doctors found';
  }

  @override
  String get doctorProfileTitle => 'Doctor Profile';

  @override
  String get doctorProfileLoading => 'Loading doctor profile...';

  @override
  String get doctorProfileNotFound =>
      'Doctor profile not found or not available.';

  @override
  String get doctorProfileLoadError => 'Could not load doctor profile.';

  @override
  String get doctorViewProfile => 'View profile';

  @override
  String get requestAppointment => 'Request appointment';

  @override
  String get appointmentComingSoonHint => 'Coming soon';

  @override
  String get doctorChamberSectionTitle => 'Chamber & Consultation';

  @override
  String get doctorTabSearch => 'Doctors';

  @override
  String get doctorTabAppointments => 'Appointments';

  @override
  String get doctorTabPrescriptions => 'Prescriptions';

  @override
  String get viewAction => 'View';

  @override
  String get appointmentRequestTitle => 'Request Appointment';

  @override
  String get appointmentPreferredDateLabel => 'Preferred date';

  @override
  String get appointmentPreferredDateHint =>
      'Select a date (today to 60 days ahead)';

  @override
  String get appointmentDateRequiredError => 'Please select a preferred date.';

  @override
  String get appointmentDateRangeError =>
      'Please choose a date between today and 60 days ahead.';

  @override
  String get appointmentTimePreferenceLabel => 'Time preference (optional)';

  @override
  String get appointmentTimeMorning => 'Morning';

  @override
  String get appointmentTimeAfternoon => 'Afternoon';

  @override
  String get appointmentTimeEvening => 'Evening';

  @override
  String get appointmentTimeExact => 'Exact time';

  @override
  String appointmentTimeExactSelected(String time) {
    return 'Exact: $time';
  }

  @override
  String get appointmentTimeNotSpecified => 'Not specified';

  @override
  String get appointmentTimeClear => 'Clear time';

  @override
  String get appointmentReasonLabel => 'Reason for appointment';

  @override
  String get appointmentReasonHint =>
      'Briefly describe your symptoms or question';

  @override
  String get appointmentReasonRequiredError =>
      'Please enter the reason for your appointment.';

  @override
  String appointmentReasonTooLongError(String max) {
    return 'Reason must be at most $max characters.';
  }

  @override
  String appointmentReasonCounter(String count, String max) {
    return '$count/$max';
  }

  @override
  String get appointmentShareSummaryTitle =>
      'Share my health summary with the doctor';

  @override
  String get appointmentShareSummarySubtitle =>
      'Allow the doctor to view your health summary. You can switch it off any time.';

  @override
  String get appointmentSubmitButton => 'Submit request';

  @override
  String get appointmentSubmitting => 'Submitting request...';

  @override
  String get appointmentRequestSuccess => 'Appointment request sent.';

  @override
  String get appointmentErrorLimitReached =>
      'You already have 3 open appointments. Please complete or cancel one before requesting another.';

  @override
  String get appointmentErrorDuplicateOpen =>
      'You already have an open appointment with this doctor.';

  @override
  String get appointmentErrorDoctorNotFound =>
      'This doctor is currently unavailable for appointments.';

  @override
  String get appointmentErrorGeneric =>
      'Could not send appointment request. Please try again.';

  @override
  String get myAppointmentsTitle => 'My Appointments';

  @override
  String get appointmentsSegmentUpcoming => 'Upcoming';

  @override
  String get appointmentsSegmentRequests => 'Requests';

  @override
  String get appointmentsSegmentPast => 'Past';

  @override
  String get appointmentsLoading => 'Loading appointments...';

  @override
  String get appointmentsLoadError =>
      'Could not load appointments. Please try again.';

  @override
  String get appointmentsLoadMore => 'Load more';

  @override
  String get appointmentsLoadMoreError => 'Could not load more appointments.';

  @override
  String get appointmentsEmptyUpcomingTitle => 'No upcoming appointments';

  @override
  String get appointmentsEmptyUpcomingMessage =>
      'Confirmed appointments with a scheduled time will appear here.';

  @override
  String get appointmentsEmptyRequestsTitle => 'No pending requests';

  @override
  String get appointmentsEmptyRequestsMessage =>
      'Find a doctor to request an appointment.';

  @override
  String get appointmentsEmptyPastTitle => 'No past appointments';

  @override
  String get appointmentsEmptyPastMessage =>
      'Completed, cancelled, declined, or expired appointments will appear here.';

  @override
  String get appointmentStatusRequested => 'Requested';

  @override
  String get appointmentStatusConfirmed => 'Confirmed';

  @override
  String get appointmentStatusCompleted => 'Completed';

  @override
  String get appointmentStatusCancelled => 'Cancelled';

  @override
  String get appointmentStatusRejected => 'Declined';

  @override
  String get appointmentStatusExpired => 'Expired';

  @override
  String get appointmentDetailTitle => 'Appointment Details';

  @override
  String get appointmentDetailLoading => 'Loading appointment details...';

  @override
  String get appointmentDetailNotFound => 'Appointment not found.';

  @override
  String get appointmentDetailLoadError =>
      'Could not load appointment details.';

  @override
  String get appointmentScheduledTimeLabel => 'Scheduled time';

  @override
  String get appointmentPreferredDateValueLabel => 'Preferred date';

  @override
  String get appointmentPreferredTimeValueLabel => 'Preferred time';

  @override
  String get appointmentReasonSectionTitle => 'Reason';

  @override
  String get appointmentStatusNoteLabel => 'Note';

  @override
  String get appointmentTimelineTitle => 'Status timeline';

  @override
  String get appointmentTimelineRequested => 'Request sent';

  @override
  String get appointmentTimelineWaiting => 'Waiting for doctor confirmation';

  @override
  String get appointmentTimelineConfirmed => 'Confirmed by doctor';

  @override
  String get appointmentTimelineCompleted => 'Appointment completed';

  @override
  String get appointmentTimelineRejected => 'Declined by doctor';

  @override
  String get appointmentTimelineCancelledByPatient => 'Cancelled by you';

  @override
  String get appointmentTimelineCancelledByDoctor => 'Cancelled by doctor';

  @override
  String get appointmentTimelineCancelled => 'Cancelled';

  @override
  String get appointmentTimelineExpired =>
      'Expired (preferred date passed without confirmation)';

  @override
  String get appointmentSummaryPermissionUpdated =>
      'Health summary sharing preference updated.';

  @override
  String get appointmentSummaryPermissionError =>
      'Could not update health summary sharing preference.';

  @override
  String get appointmentSummaryPermissionLocked =>
      'Sharing preference can only be changed while the appointment is requested or confirmed.';

  @override
  String get appointmentCancelButton => 'Cancel appointment';

  @override
  String get appointmentCancelDialogTitle => 'Cancel this appointment?';

  @override
  String get appointmentCancelDialogMessage =>
      'Are you sure you want to cancel this appointment?';

  @override
  String get appointmentCancelReasonLabel => 'Reason (optional)';

  @override
  String get appointmentCancelReasonHint => 'e.g. Need to reschedule';

  @override
  String get appointmentCancelKeepButton => 'Keep appointment';

  @override
  String get appointmentCancelConfirmButton => 'Yes, cancel';

  @override
  String get appointmentCancelSuccess => 'Appointment cancelled.';

  @override
  String get appointmentCancelError =>
      'Could not cancel appointment. Please try again.';

  @override
  String get prescriptionsTitle => 'Prescriptions';

  @override
  String get prescriptionsLoading => 'Loading prescriptions...';

  @override
  String get prescriptionsLoadError =>
      'Could not load prescriptions. Please try again.';

  @override
  String get prescriptionsLoadMore => 'Load more';

  @override
  String get prescriptionsLoadMoreError => 'Could not load more prescriptions.';

  @override
  String get prescriptionsEmptyTitle => 'No prescriptions yet';

  @override
  String get prescriptionsEmptyMessage =>
      'Medicine lists shared by your doctor after an appointment will appear here.';

  @override
  String prescriptionMedicinesCount(String count) {
    return '$count medicines';
  }

  @override
  String get prescriptionStatusSent => 'Pending review';

  @override
  String get prescriptionStatusConfirmed => 'Confirmed';

  @override
  String get prescriptionStatusDeclined => 'Declined';

  @override
  String get prescriptionReviewTitle => 'Prescription Review';

  @override
  String get prescriptionReviewLoading => 'Loading prescription...';

  @override
  String get prescriptionReviewNotFound => 'Prescription not found.';

  @override
  String get prescriptionReviewLoadError => 'Could not load prescription.';

  @override
  String get prescriptionAppointmentDateLabel => 'Date';

  @override
  String get prescriptionDoctorNoteTitle => 'Doctor\'s note';

  @override
  String get prescriptionMedicinesSectionTitle => 'Medicines';

  @override
  String prescriptionDurationDays(String days) {
    return '$days days';
  }

  @override
  String prescriptionEndDateLabel(String date) {
    return 'Until $date';
  }

  @override
  String get prescriptionInteractionTitle => 'Medicine check notes';

  @override
  String prescriptionInteractionPair(String newMed, String activeMed) {
    return '$newMed with $activeMed';
  }

  @override
  String get prescriptionInteractionAdviceFallback =>
      'This list is small and not complete. No warning does not mean it is safe. Please ask your doctor or pharmacist.';

  @override
  String get prescriptionDisclaimerFallback =>
      'This is the medicine list shared by your doctor through ShebaBondhu. It is not an official prescription; keep your official prescription.';

  @override
  String get prescriptionAddAllButton => 'Add all';

  @override
  String prescriptionAddSelectedButton(String count) {
    return 'Add selected ($count)';
  }

  @override
  String get prescriptionDeclineButton => 'Decline';

  @override
  String get prescriptionDeclineDialogTitle => 'Decline this medicine list?';

  @override
  String get prescriptionDeclineDialogMessage =>
      'None of these medicines will be added to your medicine list.';

  @override
  String get prescriptionDeclineConfirmButton => 'Decline';

  @override
  String get prescriptionDeclineSuccess => 'Medicine list declined.';

  @override
  String get prescriptionActionError =>
      'Could not complete request. Please try again.';

  @override
  String get prescriptionResultTitle => 'Medicines updated';

  @override
  String prescriptionResultAddedCount(String count) {
    return '$count added to your medicines';
  }

  @override
  String prescriptionResultSkippedCount(String count) {
    return '$count skipped (already active)';
  }

  @override
  String get prescriptionResultRemindersUpdated =>
      'Your Medicine tab, Home dose card, and local reminders have been updated.';

  @override
  String doctorPatientAgeYears(String age) {
    return '$age yrs';
  }

  @override
  String get doctorAppointmentsTitle => 'Appointments';

  @override
  String get doctorTabRequests => 'Requests';

  @override
  String get doctorTabUpcoming => 'Upcoming';

  @override
  String get doctorTabPast => 'Past';

  @override
  String get doctorRequestsEmptyTitle => 'No pending requests';

  @override
  String get doctorRequestsEmptyMessage =>
      'New appointment requests from patients will appear here.';

  @override
  String get doctorUpcomingEmptyTitle => 'No upcoming appointments';

  @override
  String get doctorUpcomingEmptyMessage =>
      'Confirmed appointments will appear here.';

  @override
  String get doctorPastEmptyTitle => 'No past appointments';

  @override
  String get doctorPastEmptyMessage =>
      'Completed, cancelled, declined, or expired appointments will appear here.';

  @override
  String get doctorSummarySharedLabel => 'Health summary shared';

  @override
  String get doctorSummaryNotSharedLabel => 'Health summary not shared';

  @override
  String get doctorConfirmButton => 'Confirm';

  @override
  String get doctorRejectButton => 'Reject';

  @override
  String get doctorConfirmDialogTitle => 'Confirm appointment';

  @override
  String get doctorConfirmDialogDateLabel => 'Appointment date';

  @override
  String get doctorConfirmDialogTimeLabel => 'Appointment time (12-hour)';

  @override
  String get doctorConfirmDialogPastTimeError =>
      'Please choose a date and time in the future.';

  @override
  String get doctorConfirmDialogSubmitButton => 'Confirm appointment';

  @override
  String get doctorConfirmSuccess => 'Appointment confirmed.';

  @override
  String get doctorRejectDialogTitle => 'Reject appointment request?';

  @override
  String get doctorRejectDialogMessage =>
      'The patient will be notified that this request was declined.';

  @override
  String get doctorRejectReasonLabel => 'Reason (optional)';

  @override
  String get doctorRejectReasonHint => 'e.g. Unavailable on this date';

  @override
  String get doctorRejectConfirmButton => 'Reject request';

  @override
  String get doctorRejectSuccess => 'Appointment request rejected.';

  @override
  String get doctorCompleteButton => 'Mark completed';

  @override
  String get doctorCompleteConfirmTitle => 'Mark appointment as completed?';

  @override
  String get doctorCompleteConfirmMessage =>
      'This marks the consultation as finished.';

  @override
  String get doctorCompleteSuccess => 'Appointment marked as completed.';

  @override
  String get doctorCompleteTooEarlyHint =>
      'Available after the scheduled appointment time.';

  @override
  String get doctorCancelDialogTitle => 'Cancel confirmed appointment?';

  @override
  String get doctorCancelDialogMessage =>
      'The patient will be notified about this cancellation.';

  @override
  String get doctorWritePrescriptionButton => 'Write prescription';

  @override
  String get doctorSentPrescriptionsButton => 'Sent prescriptions';

  @override
  String get doctorSentPrescriptionsTitle => 'Sent Prescriptions';

  @override
  String get doctorSentPrescriptionsEmptyTitle => 'No sent prescriptions';

  @override
  String get doctorSentPrescriptionsEmptyMessage =>
      'Prescriptions you share with patients will appear here.';

  @override
  String get doctorPatientBasicsTitle => 'Patient basics';

  @override
  String get doctorPatientNameUnknown => 'Patient';

  @override
  String get doctorTimelineWaitingDoctor => 'Waiting for your confirmation';

  @override
  String get doctorTimelineConfirmedByYou => 'Confirmed by you';

  @override
  String get doctorTimelineRejectedByYou => 'Rejected by you';

  @override
  String get doctorTimelineCancelledByPatient => 'Cancelled by patient';

  @override
  String get doctorTimelineCancelledByYou => 'Cancelled by you';

  @override
  String get doctorErrorInvalidTransition =>
      'This appointment status has already changed. Please refresh and try again.';

  @override
  String get doctorErrorScheduledTimePast =>
      'The scheduled appointment time must be in the future.';

  @override
  String get doctorErrorNotApproved =>
      'Your doctor account is not approved for this action yet.';

  @override
  String get doctorErrorCompleteBeforeScheduledTime =>
      'You can mark this appointment completed only after its scheduled time.';

  @override
  String get doctorErrorValidationFailed =>
      'Please check the entered details and try again.';

  @override
  String get doctorErrorActionFailed =>
      'Could not complete this action. Please try again.';

  @override
  String get doctorPrescriptionFormTitle => 'Write Prescription';

  @override
  String get doctorPrescriptionSummaryTitle => 'Review Prescription';

  @override
  String doctorPrescriptionMedicineItemHeader(String number) {
    return 'Medicine $number';
  }

  @override
  String get doctorPrescriptionMedicineNameLabel => 'Medicine name';

  @override
  String get doctorPrescriptionMedicineNameHint => 'e.g. Amlodipine';

  @override
  String get doctorPrescriptionDoseLabel => 'Dose (optional)';

  @override
  String get doctorPrescriptionDoseHint => 'e.g. 5mg';

  @override
  String get doctorPrescriptionScheduleTimesMode => 'Exact times';

  @override
  String get doctorPrescriptionScheduleFreqMode => 'Frequency note';

  @override
  String get doctorPrescriptionAddTimeButton => 'Add time';

  @override
  String get doctorPrescriptionFreqNoteLabel => 'Frequency note';

  @override
  String get doctorPrescriptionFreqNoteHint => 'e.g. 1+0+1 or twice daily';

  @override
  String get doctorPrescriptionInstructionsLabel => 'Instructions (optional)';

  @override
  String get doctorPrescriptionInstructionsHint => 'e.g. After meals';

  @override
  String get doctorPrescriptionDurationLabel => 'Duration in days (optional)';

  @override
  String get doctorPrescriptionDurationHint => 'e.g. 30';

  @override
  String get doctorPrescriptionAddMedicineButton => 'Add medicine';

  @override
  String get doctorPrescriptionMaxItemsNotice =>
      'Maximum of 10 medicines per prescription.';

  @override
  String get doctorPrescriptionNoteLabel => 'Note to patient (optional)';

  @override
  String get doctorPrescriptionNoteHint =>
      'Any follow-up advice or instructions';

  @override
  String get doctorPrescriptionReviewButton => 'Review & Send';

  @override
  String get doctorPrescriptionEditButton => 'Edit';

  @override
  String get doctorPrescriptionSendButton => 'Send Prescription';

  @override
  String get doctorPrescriptionSending => 'Sending...';

  @override
  String get doctorPrescriptionSendSuccess => 'Prescription sent to patient.';

  @override
  String get doctorPrescriptionSendError =>
      'Could not send prescription. Please try again.';

  @override
  String get doctorPrescriptionErrorMedicineRequired =>
      'Please enter a medicine name.';

  @override
  String get doctorPrescriptionErrorScheduleRequired =>
      'Add at least one time or enter a frequency note.';

  @override
  String get doctorPrescriptionErrorDurationInvalid =>
      'Enter a whole number of days between 1 and 365.';

  @override
  String get doctorPrescriptionErrorMaxItems =>
      'You can add at most 10 medicines.';

  @override
  String doctorPrescriptionSummaryForPatient(String name) {
    return 'For $name';
  }

  @override
  String get doctorPrescriptionDetailTitle => 'Prescription Details';

  @override
  String get doctorPrescriptionStatusLabel => 'Patient status';

  @override
  String get doctorAppointmentPrescriptionsTitle =>
      'Prescriptions for this appointment';

  @override
  String get doctorSummaryButton => 'Doctor summary';

  @override
  String get doctorSummarySheetTitle => 'Doctor summary PDF';

  @override
  String get doctorSummaryPeriodLabel => 'Time period';

  @override
  String doctorSummaryPeriodDays(String days) {
    return '$days days';
  }

  @override
  String doctorSummaryLanguageLabel(String language) {
    return 'Language: $language';
  }

  @override
  String get doctorSummaryLanguageEn => 'English';

  @override
  String get doctorSummaryLanguageBn => 'Bangla';

  @override
  String get doctorSummaryNoteLabel => 'Note for the doctor (optional)';

  @override
  String get doctorSummaryNoteHint =>
      'Add any symptoms, questions, or details to include';

  @override
  String doctorSummaryNoteCounter(String count, String max) {
    return '$count/$max';
  }

  @override
  String doctorSummaryNoteTooLongError(String max) {
    return 'Note must be at most $max characters.';
  }

  @override
  String get doctorSummaryPrivacyNotice =>
      'This PDF contains your health information. You decide whom to send it to.';

  @override
  String get doctorSummaryCreatePdfButton => 'Create PDF';

  @override
  String get doctorSummaryCreatingPdf => 'Creating PDF...';

  @override
  String get pdfPreviewTitle => 'Doctor summary';

  @override
  String get pdfShareButton => 'Share';

  @override
  String get pdfPrintButton => 'Print';

  @override
  String get pdfActionError =>
      'Could not complete this PDF action. Please try again.';

  @override
  String get pdfErrorForbidden =>
      'You do not have permission to view this summary.';

  @override
  String get pdfErrorSummaryNotAllowed =>
      'The patient has not shared their health summary for this appointment.';

  @override
  String get pdfErrorDoctorNotVerified =>
      'Only approved active doctors can view patient summaries.';

  @override
  String get pdfErrorAppointmentNotConfirmed =>
      'Patient summary is only available for confirmed appointments.';

  @override
  String get pdfErrorRateLimited =>
      'You have created too many PDFs recently. Please wait a while and try again.';

  @override
  String get pdfErrorBusy =>
      'The PDF service is busy right now. Please try again in a moment.';

  @override
  String get pdfErrorFailed =>
      'Could not create the PDF right now. Please try again.';

  @override
  String get pdfErrorNetwork =>
      'No internet connection or the request timed out. Please try again.';

  @override
  String get pdfErrorGeneric => 'Could not load the PDF. Please try again.';

  @override
  String get chatSuggestedDoctorsTitle => 'Suggested doctors';

  @override
  String appointmentSummaryAccessStatus(String state) {
    return 'Doctor can see your summary: $state';
  }

  @override
  String get appointmentSummaryStateOn => 'On';

  @override
  String get appointmentSummaryStateOff => 'Off';

  @override
  String appointmentSummaryLastViewed(String dateTime) {
    return 'Last viewed by the doctor: $dateTime';
  }

  @override
  String get doctorPatientSummaryButton => 'Patient summary';

  @override
  String get doctorPatientSummaryLoading => 'Loading patient summary...';

  @override
  String get doctorSummaryNotSharedByPatient => 'Not shared by the patient';
}
