// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Bengali Bangla (`bn`).
class AppLocalizationsBn extends AppLocalizations {
  AppLocalizationsBn([String locale = 'bn']) : super(locale);

  @override
  String get appName => 'সেবাবন্ধু';

  @override
  String get welcome => 'সেবাবন্ধুতে স্বাগতম';

  @override
  String get checkBackend => 'ব্যাকএন্ড পরীক্ষা করুন';

  @override
  String get digitalHealthAssistant => 'ডিজিটাল স্বাস্থ্য সহকারী';

  @override
  String get signOut => 'লগ আউট';

  @override
  String get cancel => 'বাতিল';

  @override
  String get confirm => 'নিশ্চিত করুন';

  @override
  String get continueButton => 'এগিয়ে যান';

  @override
  String get loading => 'অনুগ্রহ করে অপেক্ষা করুন...';

  @override
  String get errorOccurred => 'একটি ত্রুটি ঘটেছে';

  @override
  String get retry => 'আবার চেষ্টা করুন';

  @override
  String get seeAll => 'সব দেখুন';

  @override
  String get loginTitle => 'সেবাবন্ধুতে লগইন করুন';

  @override
  String get loginSubtitle => 'পরিবারের স্বাস্থ্য ও ওষুধের যত্ন এক সাথে';

  @override
  String get emailLabel => 'ইমেইল';

  @override
  String get emailHint => 'আপনার ইমেইল ঠিকানা লিখুন';

  @override
  String get emailRequired => 'ইমেইল প্রদান করা আবশ্যক';

  @override
  String get emailInvalid => 'একটি সঠিক ইমেইল ঠিকানা লিখুন';

  @override
  String get passwordLabel => 'পাসওয়ার্ড';

  @override
  String get passwordHint => 'আপনার পাসওয়ার্ড লিখুন';

  @override
  String get passwordRequired => 'পাসওয়ার্ড প্রদান করা আবশ্যক';

  @override
  String get passwordMinLength => 'পাসওয়ার্ড অন্তত ৬ অক্ষরের হতে হবে';

  @override
  String get confirmPasswordLabel => 'পাসওয়ার্ড নিশ্চিত করুন';

  @override
  String get confirmPasswordHint => 'আপনার পাসওয়ার্ড পুনরায় লিখুন';

  @override
  String get confirmPasswordRequired => 'পাসওয়ার্ড নিশ্চিত করা আবশ্যক';

  @override
  String get passwordsDoNotMatch => 'পাসওয়ার্ড দুটি মিলছে না';

  @override
  String get signInButton => 'লগইন করুন';

  @override
  String get signUpButton => 'অ্যাকাউন্ট তৈরি করুন';

  @override
  String get dontHaveAccount => 'অ্যাকাউন্ট নেই? নতুন অ্যাকাউন্ট খুলুন';

  @override
  String get alreadyHaveAccount => 'অ্যাকাউন্ট আছে? লগইন করুন';

  @override
  String get orDivider => 'অথবা';

  @override
  String get continueWithGoogle => 'Google দিয়ে চালিয়ে যান';

  @override
  String get authFailed =>
      'লগইন ব্যর্থ হয়েছে। তথ্য যাচাই করে পুনরায় চেষ্টা করুন।';

  @override
  String get emailAlreadyInUse =>
      'এই ইমেইল ঠিকানাটি ইতিমধ্যে ব্যবহৃত হচ্ছে। অনুগ্রহ করে লগইন করুন।';

  @override
  String get invalidCredential =>
      'ভুল ইমেইল বা পাসওয়ার্ড। যাচাই করে পুনরায় চেষ্টা করুন।';

  @override
  String get wrongPassword => 'ভুল পাসওয়ার্ড। আবার চেষ্টা করুন।';

  @override
  String get userNotFound =>
      'এই ইমেইল দিয়ে কোনো অ্যাকাউন্ট পাওয়া যায়নি। অনুগ্রহ করে অ্যাকাউন্ট তৈরি করুন।';

  @override
  String get weakPassword =>
      'পাসওয়ার্ড অত্যন্ত দুর্বল। অন্তত ৬টি অক্ষর ব্যবহার করুন।';

  @override
  String get networkRequestFailed =>
      'নেটওয়ার্ক সংযোগ ত্রুটি। আপনার ইন্টারনেট সংযোগ পরীক্ষা করুন।';

  @override
  String get googleSignInFailed =>
      'Google সাইন-ইন ব্যর্থ হয়েছে। আবার চেষ্টা করুন।';

  @override
  String get googleSignInCancelled => 'Google সাইন-ইন বাতিল করা হয়েছে।';

  @override
  String get cannotReachServer => 'সার্ভারের সাথে সংযোগ স্থাপন করা যাচ্ছে না';

  @override
  String get serverErrorDetails =>
      'ব্যাকএন্ড সার্ভারে সংযোগ স্থাপন করা সম্ভব হয়নি। সার্ভার চালু আছে কিনা দেখে পুনরায় চেষ্টা করুন।';

  @override
  String get registerTitle => 'অ্যাকাউন্ট তৈরি করুন';

  @override
  String get registerSubtitle => 'ধাপ ১/২: প্রাথমিক তথ্য';

  @override
  String get fullNameLabel => 'পুরো নাম';

  @override
  String get fullNameHint => 'আপনার পুরো নাম লিখুন';

  @override
  String get nameRequired => 'নাম প্রদান করা আবশ্যক';

  @override
  String get dobLabel => 'জন্মতারিখ';

  @override
  String get dobHint => 'YYYY-MM-DD';

  @override
  String get dobRequired => 'জন্মতারিখ প্রদান করা আবশ্যক';

  @override
  String get dobMustBeInPast => 'জন্মতারিখ অতীতের হতে হবে';

  @override
  String get genderLabel => 'লিঙ্গ';

  @override
  String get genderMale => 'পুরুষ';

  @override
  String get genderFemale => 'নারী';

  @override
  String get genderOther => 'অন্যান্য';

  @override
  String get genderRequired => 'অনুগ্রহ করে লিঙ্গ নির্বাচন করুন';

  @override
  String get roleLabel => 'আপনার ভূমিকা নির্বাচন করুন';

  @override
  String get rolePatient => 'রোগী';

  @override
  String get rolePatientDesc => 'আমার চিকিৎসা ও ওষুধের যত্ন প্রয়োজন';

  @override
  String get roleGuardian => 'অভিভাবক';

  @override
  String get roleGuardianDesc => 'আমি পরিবারের বয়োজ্যেষ্ঠ সদস্যের যত্ন নিচ্ছি';

  @override
  String get roleDoctor => 'ডাক্তার';

  @override
  String get roleDoctorDesc => 'আমি একজন নিবন্ধিত চিকিৎসক';

  @override
  String get roleRequired => 'অনুগ্রহ করে একটি ভূমিকা নির্বাচন করুন';

  @override
  String get languageLabel => 'পছন্দের ভাষা';

  @override
  String get languageBn => 'বাংলা (Bangla)';

  @override
  String get languageEn => 'English';

  @override
  String get phoneLabel => 'ফোন নম্বর (ঐচ্ছিক)';

  @override
  String get phoneHint => '+88017XXXXXXXX';

  @override
  String get consentTitle => 'স্বাস্থ্য তথ্য ব্যবহারের সম্মতি';

  @override
  String get consentSubtitle =>
      'এগিয়ে যাওয়ার আগে সেবাবন্ধু কীভাবে আপনার স্বাস্থ্য তথ্য ব্যবহার ও সুরক্ষা করে তা পর্যালোচনা করুন।';

  @override
  String get consentPoint1Title => 'তথ্যের ব্যবহার ও সুরক্ষা';

  @override
  String get consentPoint1Desc =>
      'আমরা শুধুমাত্র সঠিক সময়ে ওষুধের রিমাইন্ডার এবং সেবা নিশ্চিত করতে প্রয়োজনীয় স্বাস্থ্য তথ্য (ওষুধ, রিডিং) সংগ্রহ করি।';

  @override
  String get consentPoint2Title => 'এআই শুধুমাত্র সহায়ক, চূড়ান্ত চিকিৎসা নয়';

  @override
  String get consentPoint2Desc =>
      'সেবা এআই স্বাস্থ্য বিষয়ক পরামর্শ ও ট্রায়াজ নির্দেশনা প্রদান করে। এটি কোনো সরাসরি ডাক্তারি প্রেসক্রিপশন বা জরুরি চিকিৎসার বিকল্প নয়।';

  @override
  String get consentPoint3Title => 'অনুমতি সাপেক্ষে পারিবারিক শেয়ারিং';

  @override
  String get consentPoint3Desc =>
      'আপনার স্বাস্থ্য তথ্য ও নোটিফিকেশন শুধুমাত্র আপনার স্পষ্ট অনুমতি এবং সংযোগ স্থাপন করলেই পরিবারের সদস্যদের সাথে শেয়ার করা হয়।';

  @override
  String get consentCheckboxLabel =>
      'আমি উপরের সকল শর্তাবলি ও তথ্যের ব্যবহার নীতি পড়েছি, বুঝেছি এবং সম্মতি প্রদান করছি।';

  @override
  String get consentAgreeButton => 'আমি সম্মত ও এগিয়ে যান';

  @override
  String get consentRequiredNotice =>
      'অ্যাপ্লিকেশনটি ব্যবহার করতে আপনাকে অবশ্যই সম্মতি প্রদান করতে হবে।';

  @override
  String homeGreeting(String name) {
    return 'স্বাগতম, $name!';
  }

  @override
  String homeRole(String role) {
    return 'ভূমিকা: $role';
  }

  @override
  String get homeLoggedInNotice => 'আপনি সফলভাবে সেবাবন্ধুতে লগইন করেছেন।';

  @override
  String verificationEmailSent(String email) {
    return '$email ঠিকানায় ভেরিফিকেশন ইমেইল পাঠানো হয়েছে। স্প্যাম ফোল্ডারও পরীক্ষা করুন।';
  }

  @override
  String get verificationEmailFailed =>
      'ভেরিফিকেশন ইমেইল পাঠাতে ব্যর্থ হয়েছে। আবার চেষ্টা করুন।';

  @override
  String get pleaseVerifyEmail => 'অনুগ্রহ করে আপনার ইমেইল ভেরিফাই করুন';

  @override
  String get resendEmail => 'পুনরায় পাঠান';

  @override
  String resendEmailCountdown(String seconds) {
    return 'পুনরায় পাঠান ($secondsসে)';
  }

  @override
  String get iVerified => 'আমি ভেরিফাই করেছি';

  @override
  String get dismiss => 'বাতিল';

  @override
  String get verifyEmailTitle => 'আপনার ইমেইল ভেরিফাই করুন';

  @override
  String verifyEmailDescription(String email) {
    return '$email ঠিকানায় একটি ভেরিফিকেশন লিঙ্ক পাঠানো হয়েছে। পরবর্তী ধাপে এগিয়ে যেতে অনুগ্রহ করে ইমেইল ভেরিফাই করুন।';
  }

  @override
  String get emailNotVerifiedYet =>
      'ইমেইল এখনও ভেরিফাই করা হয়নি। অনুগ্রহ করে ইনবক্স চেক করে লিঙ্কে ক্লিক করুন অথবা পুনরায় পাঠান।';

  @override
  String get registerStep2Title => 'প্রোফাইল সম্পূর্ণ করুন';

  @override
  String get registerStep2SubtitlePatient =>
      'ধাপ ২ এর ২: স্বাস্থ্য তথ্য (ঐচ্ছিক)';

  @override
  String get registerStep2SubtitleGuardian => 'ধাপ ২ এর ২: অভিভাবকের তথ্য';

  @override
  String get registerStep2SubtitleDoctor => 'ধাপ ২ এর ২: চিকিৎসকের তথ্য';

  @override
  String get skipForNow => 'এখনই নয়, পরে করব';

  @override
  String get saveAndContinue => 'সংরক্ষণ করুন ও এগিয়ে যান';

  @override
  String get saveChanges => 'পরিবর্তন সংরক্ষণ করুন';

  @override
  String get profileSaved => 'প্রোফাইল সফলভাবে আপডেট হয়েছে';

  @override
  String get completeProfilePromptTitle => 'আপনার প্রোফাইল সম্পন্ন করুন';

  @override
  String get completeProfilePromptSubtitlePatient =>
      'জরুরি স্বাস্থ্যসেবার সুবিধার্থে রক্তের গ্রুপ, শারীরিক অবস্থা ও জরুরি যোগাযোগ নম্বর যোগ করুন।';

  @override
  String get completeProfilePromptSubtitleGuardian =>
      'জরুরি সতর্কবার্তা পেতে আপনার হোয়াটসঅ্যাপ নম্বর যুক্ত করুন।';

  @override
  String get completeProfilePromptSubtitleDoctor =>
      'যাচাইকরণের জন্য আপনার বিএমডিসি নিবন্ধন নম্বর ও বিশেষত্ব প্রদান করুন।';

  @override
  String get completeProfileButton => 'প্রোফাইল পূরণ করুন';

  @override
  String get profileTitle => 'আমার প্রোফাইল';

  @override
  String get editProfile => 'প্রোফাইল সম্পাদনা';

  @override
  String get viewProfile => 'প্রোফাইলের বিবরণ';

  @override
  String get personalInfo => 'ব্যক্তিগত তথ্য';

  @override
  String get healthInfo => 'স্বাস্থ্য তথ্য';

  @override
  String get contactInfo => 'যোগাযোগের তথ্য';

  @override
  String get professionalInfo => 'পেশাগত তথ্য';

  @override
  String get conditionsLabel => 'বিদ্যমান শারীরিক অবস্থা / রোগ';

  @override
  String get conditionsHint => 'রোগ বা সমস্যা নির্বাচন করুন';

  @override
  String get addCondition => 'রোগ যোগ করুন';

  @override
  String get conditionDiabetes => 'ডায়াবেটিস';

  @override
  String get conditionHypertension => 'উচ্চ রক্তচাপ';

  @override
  String get conditionHeartDisease => 'হৃদরোগ';

  @override
  String get conditionKidneyDisease => 'কিডনি রোগ';

  @override
  String get conditionAsthma => 'হাঁপানি / শ্বাসকষ্ট';

  @override
  String get allergiesLabel => 'অ্যালার্জি';

  @override
  String get allergiesHint => 'যেমন: পেনিসিলিন, ধুলোবালি';

  @override
  String get addAllergy => 'অ্যালার্জি যোগ করুন';

  @override
  String get bloodGroupLabel => 'রক্তের গ্রুপ';

  @override
  String get bloodGroupHint => 'রক্তের গ্রুপ নির্বাচন করুন';

  @override
  String get heightCmLabel => 'উচ্চতা (সেমি)';

  @override
  String get heightCmHint => 'যেমন: ১৬৫';

  @override
  String get weightKgLabel => 'ওজন (কেজি)';

  @override
  String get weightKgHint => 'যেমন: ৬৮';

  @override
  String get emergencyContactLabel => 'জরুরি যোগাযোগ ফোন নম্বর';

  @override
  String get emergencyContactHint => '+৮৮০১XXXXXXXXX';

  @override
  String get whatsappNumberLabel => 'হোয়াটসঅ্যাপ নম্বর';

  @override
  String get whatsappNumberHint => '+৮৮০১XXXXXXXXX';

  @override
  String get whatsappNumberDesc =>
      'জরুরি সতর্কতা এবং স্বাস্থ্য তথ্য এই নম্বরে পাঠানো হবে।';

  @override
  String get specialtyLabel => 'বিশেষত্ব / বিশেষজ্ঞতা';

  @override
  String get specialtyHint => 'যেমন: মেডিসিন, হৃদরোগ বিশেষজ্ঞ';

  @override
  String get specialtyRequired => 'বিশেষত্ব নির্বাচন আবশ্যক';

  @override
  String get bmdcNumberLabel => 'বিএমডিসি নিবন্ধন নম্বর';

  @override
  String get bmdcNumberHint => 'যেমন: A-১২৩৪৫';

  @override
  String get bmdcRequired => 'বিএমডিসি নম্বর আবশ্যক';

  @override
  String get cityLabel => 'শহর';

  @override
  String get cityHint => 'যেমন: ঢাকা';

  @override
  String get areaLabel => 'এলাকা';

  @override
  String get areaHint => 'যেমন: ধানমন্ডি';

  @override
  String get chamberAddressLabel => 'চেম্বার / হাসপাতালের ঠিকানা';

  @override
  String get chamberAddressHint => 'যেমন: রুম ৪০২, ল্যাব এইড হাসপাতাল';

  @override
  String get consultationFeeLabel => 'পরামর্শ ফি';

  @override
  String get consultationFeeHint => 'যেমন: ৮০০ টাকা';

  @override
  String get verificationStatusLabel => 'যাচাইকরণের অবস্থা';

  @override
  String get statusPending => 'যাচাইকরণ প্রক্রিয়াধীন';

  @override
  String get statusApproved => 'অনুমোদিত';

  @override
  String get statusRejected => 'প্রত্যাখ্যাত';

  @override
  String get doctorVerificationNote =>
      'রোগীদের অনুসন্ধানে প্রদর্শিত হওয়ার আগে আপনার প্রোফাইলটি যাচাই করা হবে।';

  @override
  String get noInfoProvided => 'প্রদান করা হয়নি';

  @override
  String get navHome => 'হোম';

  @override
  String get navShebaAi => 'সেবা এআই';

  @override
  String get navMedicine => 'ওষুধ';

  @override
  String get navDoctor => 'ডাক্তার';

  @override
  String get navFamily => 'পরিবার';

  @override
  String get comingSoon => 'শীঘ্রই আসছে';

  @override
  String get comingSoonDesc => 'এই ফিচারটি পরবর্তী আপডেটে যুক্ত করা হবে।';

  @override
  String get medicinesTitle => 'আমার ওষুধসমূহ';

  @override
  String get addMedicine => 'ওষুধ যোগ করুন';

  @override
  String get noMedicinesTitle => 'এখনো কোনো ওষুধ যোগ করা হয়নি';

  @override
  String get noMedicinesDesc =>
      'সময়মতো মনে করিয়ে দিতে এবং ডোজ ট্র্যাক করতে আপনার ওষুধ যোগ করুন।';

  @override
  String get loadingMedicines => 'ওষুধের তালিকা লোড হচ্ছে...';

  @override
  String get failedToLoadMedicines => 'ওষুধের তালিকা লোড করা যায়নি';

  @override
  String get editMedicine => 'সম্পাদনা';

  @override
  String get deactivateMedicine => 'বন্ধ করুন';

  @override
  String get deactivateMedicineTitle => 'ওষুধ বন্ধ করুন';

  @override
  String deactivateMedicineConfirm(String name) {
    return 'আপনি কি নিশ্চিত যে $name ওষুধটি বন্ধ করতে চান? এর পরবর্তী ডোজগুলো আর নির্ধারণ করা হবে না।';
  }

  @override
  String get medicineDeactivated => 'ওষুধটি সফলভাবে বন্ধ করা হয়েছে';

  @override
  String get deactivateFailed => 'ওষুধ বন্ধ করা যায়নি';

  @override
  String get addMedicineTitle => 'নতুন ওষুধ যোগ করুন';

  @override
  String get editMedicineTitle => 'ওষুধ সম্পাদনা করুন';

  @override
  String get medicineNameLabel => 'ওষুধের নাম';

  @override
  String get medicineNameHint => 'যেমন: মেটফরমিন, নাপা, সেকলো';

  @override
  String get medicineNameRequired => 'ওষুধের নাম আবশ্যক';

  @override
  String get doseLabel => 'ডোজের পরিমাণ';

  @override
  String get doseHint => 'যেমন: ৫০০ মিগ্রা, ১টি ট্যাবলেট, ১০ মিলি';

  @override
  String get doseRequired => 'ডোজের পরিমাণ আবশ্যক';

  @override
  String get frequencyLabel => 'ওষুধ গ্রহণের মাত্রা';

  @override
  String get frequencyRequired => 'ওষুধ গ্রহণের মাত্রা নির্বাচন করুন';

  @override
  String get freqOnce => 'দিনে ১ বার';

  @override
  String get freqTwice => 'দিনে ২ বার';

  @override
  String get freqThrice => 'দিনে ৩ বার';

  @override
  String get freqCustom => 'কাস্টম';

  @override
  String get reminderTimesLabel => 'গ্রহণের সময়সূচি';

  @override
  String get addReminderTime => 'সময় যোগ করুন';

  @override
  String get reminderTimesRequired => 'কমপক্ষে একটি সময় নির্বাচন করা আবশ্যক';

  @override
  String get instructionsLabel => 'নির্দেশনা (ঐচ্ছিক)';

  @override
  String get instructionsHint => 'যেমন: খাবারের পরে, খাবারের আগে';

  @override
  String get instructionAfterMeal => 'খাবারের পরে';

  @override
  String get instructionBeforeMeal => 'খাবারের আগে';

  @override
  String get instructionWithFood => 'খাবারের সাথে';

  @override
  String get instructionAtBedtime => 'ঘুমানোর আগে';

  @override
  String get startDateLabel => 'শুরুর তারিখ';

  @override
  String get endDateLabel => 'শেষের তারিখ (ঐচ্ছিক)';

  @override
  String get endDateBeforeStartDate =>
      'শেষের তারিখ অবশ্যই শুরুর তারিখের পরে হতে হবে';

  @override
  String get saveMedicine => 'ওষুধ সংরক্ষণ করুন';

  @override
  String get medicineSaved => 'ওষুধ সফলভাবে সংরক্ষণ করা হয়েছে';

  @override
  String get medicineSaveFailed => 'ওষুধ সংরক্ষণ করা যায়নি';

  @override
  String get selectDate => 'তারিখ নির্বাচন করুন';

  @override
  String get clearDate => 'মুছুন';

  @override
  String get todaysMedicinesTitle => 'আজকের ওষুধ';

  @override
  String get todaysMedicinesLoading => 'আজকের ওষুধের তথ্য লোড হচ্ছে...';

  @override
  String get todaysMedicinesError => 'আজকের ওষুধের তথ্য লোড করা যায়নি';

  @override
  String get noDosesToday => 'আজকের জন্য কোনো ওষুধ নির্ধারিত নেই';

  @override
  String get doseStatusPending => 'অপেক্ষমাণ';

  @override
  String get doseStatusTaken => 'নেওয়া হয়েছে';

  @override
  String get doseStatusMissed => 'বাদ পড়েছে';

  @override
  String get doseStatusTakenLate => 'দেরিতে নেওয়া হয়েছে';

  @override
  String get doseActionTaken => 'খেয়েছি';

  @override
  String get doseMarkedTaken => 'ওষুধ গ্রহণ সম্পন্ন হয়েছে';

  @override
  String get doseMarkFailed => 'ওষুধ গ্রহণ রেকর্ড করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get timeGroupMorning => 'সকাল';

  @override
  String get timeGroupAfternoon => 'দুপুর';

  @override
  String get timeGroupEvening => 'সন্ধ্যা';

  @override
  String get timeGroupNight => 'রাত';

  @override
  String get weeklyAdherenceTitle => 'সাপ্তাহিক ওষুধের নিয়মমান্য';

  @override
  String weeklyAdherenceAverage(String pct) {
    return 'গড় নিয়মমান্য: $pct%';
  }

  @override
  String get weeklyAdherenceOverall => 'মোট নিয়মমান্য';

  @override
  String get noAdherenceData => 'গত ৭ দিনের কোনো রেকর্ড পাওয়া যায়নি';

  @override
  String get loadingAdherence => 'সাপ্তাহিক নিয়মমান্য লোড হচ্ছে...';

  @override
  String get failedToLoadAdherence => 'নিয়মমান্য লোড করা যায়নি';

  @override
  String get todayScheduleTitle => 'আজকের সময়সূচি';

  @override
  String get allMedicinesSectionTitle => 'আমার ওষুধের তালিকা';

  @override
  String get viewAllMedicines => 'সবগুলো দেখুন';

  @override
  String dosesSummary(int taken, int total) {
    return '$total টির মধ্যে $taken টি ডোজ নেওয়া হয়েছে';
  }

  @override
  String get familyTitle => 'পরিবার ও অভিভাবক';

  @override
  String get familyTitleGuardian => 'আমার রোগী';

  @override
  String get inviteGuardian => 'অভিভাবক আমন্ত্রণ করুন';

  @override
  String get inviteCardTitle => 'অভিভাবক আমন্ত্রণ কোড';

  @override
  String get inviteCardSubtitle =>
      'যুক্ত হতে এই কোডটি আপনার পরিবারের সদস্য বা অভিভাবকের সাথে শেয়ার করুন।';

  @override
  String codeExpiresAt(String time) {
    return 'মেয়াদ শেষ: $time';
  }

  @override
  String get codeExpiresIn => '৪৮ ঘণ্টার জন্য প্রযোজ্য';

  @override
  String get copyCode => 'কোড কপি করুন';

  @override
  String get codeCopied => 'ইনভাইট কোড কপি করা হয়েছে';

  @override
  String get shareCode => 'কোড শেয়ার করুন';

  @override
  String get shareSubject => 'সেবাবন্ধু অভিভাবক আমন্ত্রণ কোড';

  @override
  String shareMessage(String code) {
    return 'সেবাবন্ধু অ্যাপে আমার অভিভাবক হিসেবে যুক্ত হতে এই ইনভাইট কোডটি ব্যবহার করুন: $code। এর মেয়াদ ৪৮ ঘণ্টা।';
  }

  @override
  String get generatingCode => 'কোড তৈরি হচ্ছে...';

  @override
  String get generateNewCode => 'নতুন কোড তৈরি করুন';

  @override
  String get generateCodeFailed => 'আমন্ত্রণ কোড তৈরি করতে ব্যর্থ হয়েছে';

  @override
  String get guardiansListTitle => 'সংযুক্ত অভিভাবকবৃন্দ';

  @override
  String get pendingRequestsTitle => 'অপেক্ষারত অনুরোধ';

  @override
  String get activeGuardiansTitle => 'সক্রিয় অভিভাবকবৃন্দ';

  @override
  String get noGuardiansTitle => 'কোন অভিভাবক যুক্ত নেই';

  @override
  String get noGuardiansDesc =>
      'আপনার স্বাস্থ্যের খোঁজখবর রাখতে এবং জরুরি সতর্কবার্তা পেতে পরিবারের কাউকে আমন্ত্রণ জানান।';

  @override
  String get familyStatusPending => 'অপেক্ষারত';

  @override
  String get familyStatusActive => 'সক্রিয়';

  @override
  String get accept => 'গ্রহণ করুন';

  @override
  String get decline => 'প্রত্যাখ্যান করুন';

  @override
  String get remove => 'মুছে ফেলুন';

  @override
  String get removeGuardianTitle => 'অভিভাবক মুছে ফেলুন';

  @override
  String removeGuardianConfirm(String name) {
    return 'আপনি কি নিশ্চিতভাবে $name-কে অভিভাবক তালিকা থেকে মুছে ফেলতে চান? তারা আর আপনার স্বাস্থ্যের আপডেট দেখতে পারবেন না।';
  }

  @override
  String get removePatientTitle => 'রোগী মুছে ফেলুন';

  @override
  String removePatientConfirm(String name) {
    return 'আপনি কি নিশ্চিতভাবে $name-এর সংযোগ বিচ্ছিন্ন করতে চান? আপনি আর তাদের জরুরি সতর্কবার্তা পাবেন না।';
  }

  @override
  String get guardianRemoved => 'অভিভাবক সফলভাবে মুছে ফেলা হয়েছে';

  @override
  String get patientRemoved => 'রোগীর সাথে সংযোগ বিচ্ছিন্ন করা হয়েছে';

  @override
  String get requestAccepted => 'অভিভাবকের অনুরোধ গ্রহণ করা হয়েছে';

  @override
  String get requestDeclined => 'অভিভাবকের অনুরোধ প্রত্যাখ্যান করা হয়েছে';

  @override
  String get connectWithPatient => 'রোগীর সাথে যুক্ত হোন';

  @override
  String get connectScreenTitle => 'রোগীর সাথে যুক্ত হোন';

  @override
  String get connectScreenSubtitle =>
      'রোগীর দেওয়া ৮ অক্ষরের ইনভাইট কোডটি লিখুন।';

  @override
  String get inviteCodeLabel => 'ইনভাইট কোড';

  @override
  String get inviteCodeHint => 'যেমন: A7X9K2BM';

  @override
  String get inviteCodeRequired => 'ইনভাইট কোড দেওয়া আবশ্যক';

  @override
  String get inviteCodeLength => 'ইনভাইট কোডটি ৮ অক্ষরের হতে হবে';

  @override
  String get connectButton => 'যুক্ত হোন';

  @override
  String get connecting => 'সংযুক্ত করা হচ্ছে...';

  @override
  String get connectSuccess => 'সংযোগের অনুরোধ সফলভাবে পাঠানো হয়েছে';

  @override
  String get errorInvalidCode =>
      'অকার্যকর ইনভাইট কোড। অনুগ্রহ করে সঠিক কোড দিন।';

  @override
  String get errorExpiredCode =>
      'এই ইনভাইট কোডের মেয়াদ শেষ হয়ে গেছে। রোগীকে নতুন কোড দিতে বলুন।';

  @override
  String get errorAlreadyUsedCode =>
      'এই ইনভাইট কোডটি ইতিমধ্যে ব্যবহার করা হয়েছে।';

  @override
  String get errorRateLimited =>
      'অতিরিক্ত ভুল চেষ্টার কারণে সংযোগ সাময়িকভাবে বন্ধ। এক ঘণ্টা পর চেষ্টা করুন।';

  @override
  String get errorAlreadyConnected =>
      'আপনি ইতিমধ্যে এই রোগীর সাথে যুক্ত আছেন অথবা আপনার অনুরোধ অপেক্ষারত আছে।';

  @override
  String get errorSelfConnect =>
      'আপনি নিজের অ্যাকাউন্টে অভিভাবক হিসেবে যুক্ত হতে পারবেন না।';

  @override
  String get noPatientsTitle => 'কোন রোগী যুক্ত নেই';

  @override
  String get noPatientsDesc =>
      'রোগীর স্বাস্থ্যের দেখভাল করতে তাদের ইনভাইট কোড দিয়ে যুক্ত হোন।';

  @override
  String get guardianDashboardComingSoon => 'রোগীর ড্যাশবোর্ড শীঘ্রই আসছে';

  @override
  String guardianDashboardSubtitle(String name) {
    return '$name-এর স্বাস্থ্য পরিসংখ্যান ও অ্যালার্ট শীঘ্রই স্লাইস ৬.২-এ যুক্ত হবে।';
  }

  @override
  String get connectedPatientsTitle => 'সংযুক্ত রোগীগণ';

  @override
  String get dashboardComingSoon => 'ড্যাশবোর্ড শীঘ্রই আসছে';

  @override
  String get familyNotificationTitle => 'পারিবারিক আপডেট';

  @override
  String get alertsChannelName => 'সতর্কবার্তা';

  @override
  String get alertsChannelDescription =>
      'মিস হওয়া ডোজ এবং স্বাস্থ্য সতর্কবার্তার বিজ্ঞপ্তি';

  @override
  String get healthSnapshotTitle => 'স্বাস্থ্য সংক্ষেপ';

  @override
  String get readingsSectionLink => 'রিডিংসমূহ';

  @override
  String get noReadingsYet => 'এখনো কোনো রিডিং নেই';

  @override
  String get addReading => 'রিডিং যোগ করুন';

  @override
  String get healthSnapshotLoading => 'রিডিং লোড হচ্ছে...';

  @override
  String get healthSnapshotError => 'রিডিং লোড করা যায়নি';

  @override
  String get latestSugarLabel => 'সুগার';

  @override
  String get latestBpLabel => 'রক্তচাপ';

  @override
  String measuredAtLabel(String time) {
    return 'মাপা হয়েছে $time';
  }

  @override
  String get trendUpTooltip => 'প্রবণতা: ঊর্ধ্বমুখী';

  @override
  String get trendDownTooltip => 'প্রবণতা: নিম্নমুখী';

  @override
  String get trendStableTooltip => 'প্রবণতা: স্থিতিশীল';

  @override
  String get addReadingTitle => 'নতুন রিডিং যোগ করুন';

  @override
  String get readingTypeSugar => 'সুগার';

  @override
  String get readingTypeBp => 'রক্তচাপ';

  @override
  String get sugarValueLabel => 'রক্তের সুগার';

  @override
  String get sugarValueHintMgDl => '২০ – ৬০০';

  @override
  String get sugarValueHintMmolL => '১.১ – ৩৩.৩';

  @override
  String get sugarUnitLabel => 'একক';

  @override
  String get unitMgDl => 'mg/dL';

  @override
  String get unitMmolL => 'mmol/L';

  @override
  String get unitMmHg => 'mmHg';

  @override
  String get sugarContextLabel => 'কখন মাপা হয়েছে (ঐচ্ছিক)';

  @override
  String get contextFasting => 'খালি পেটে';

  @override
  String get contextAfterMeal => 'খাবারের পরে';

  @override
  String get contextRandom => 'যেকোনো সময়';

  @override
  String get bpSystolicLabel => 'সিস্টোলিক (উপরের)';

  @override
  String get bpSystolicHint => '৬০ – ৩০০';

  @override
  String get bpDiastolicLabel => 'ডায়াস্টোলিক (নিচের)';

  @override
  String get bpDiastolicHint => '৩০ – ২০০';

  @override
  String get readingDateLabel => 'তারিখ';

  @override
  String get readingTimeLabel => 'সময়';

  @override
  String get readingNotesLabel => 'নোট (ঐচ্ছিক)';

  @override
  String get readingNotesHint => 'ঐচ্ছিক নোট';

  @override
  String get saveReading => 'রিডিং সংরক্ষণ করুন';

  @override
  String get readingSaved => 'রিডিং সংরক্ষণ করা হয়েছে';

  @override
  String get readingSaveFailed => 'রিডিং সংরক্ষণ করা যায়নি';

  @override
  String get sugarRequired => 'সুগারের মান লিখুন';

  @override
  String get sugarInvalidNumber => 'সঠিক সংখ্যা লিখুন';

  @override
  String get sugarRangeMgDl => '২০ থেকে ৬০০ mg/dL এর মধ্যে মান লিখুন';

  @override
  String get sugarRangeMmolL => '১.১ থেকে ৩৩.৩ mmol/L এর মধ্যে মান লিখুন';

  @override
  String get systolicRequired => 'সিস্টোলিক রক্তচাপ লিখুন';

  @override
  String get diastolicRequired => 'ডায়াস্টোলিক রক্তচাপ লিখুন';

  @override
  String get bpWholeNumber => 'পূর্ণসংখ্যা লিখুন';

  @override
  String get systolicRangeError =>
      'সিস্টোলিক ৬০ থেকে ৩০০ mmHg এর মধ্যে হতে হবে';

  @override
  String get diastolicRangeError =>
      'ডায়াস্টোলিক ৩০ থেকে ২০০ mmHg এর মধ্যে হতে হবে';

  @override
  String get systolicGreaterThanDiastolic =>
      'সিস্টোলিক অবশ্যই ডায়াস্টোলিকের চেয়ে বেশি হতে হবে';

  @override
  String get measuredAtFutureError => 'মাপার সময় ভবিষ্যতের হতে পারবে না';

  @override
  String get measuredAtTooOldError =>
      'মাপার সময় ৩০ দিনের বেশি পুরনো হতে পারবে না';

  @override
  String get readingsHistoryTitle => 'রিডিংসমূহ';

  @override
  String get days7Filter => '৭ দিন';

  @override
  String get days30Filter => '৩০ দিন';

  @override
  String get trendChartTitle => 'প্রবণতা';

  @override
  String sugarAxisLabel(String unit) {
    return 'সুগার ($unit)';
  }

  @override
  String get bpAxisLabel => 'রক্তচাপ (mmHg)';

  @override
  String get systolicLegend => 'সিস্টোলিক';

  @override
  String get diastolicLegend => 'ডায়াস্টোলিক';

  @override
  String get noTrendData => 'এই সময়ে কোনো রিডিং নেই';

  @override
  String get noHistoryReadings => 'এই সময়ে কোনো রিডিং রেকর্ড করা হয়নি';

  @override
  String get loadingReadingsHistory => 'রিডিং ইতিহাস লোড হচ্ছে...';

  @override
  String get failedToLoadReadingsHistory => 'রিডিং ইতিহাস লোড করা যায়নি';

  @override
  String readingAverageStat(String value) {
    return 'গড়: $value';
  }

  @override
  String get guardianStatusGreen => 'সব নেওয়া হয়েছে / এখনো সময় হয়নি';

  @override
  String get guardianStatusYellow => 'একটি ডোজ দেরি হচ্ছে';

  @override
  String get guardianStatusRed => 'বাদ পড়েছে';

  @override
  String get goToFamilyToConnect => 'যুক্ত হতে পরিবার ট্যাবে যান';

  @override
  String get loadingPatients => 'সংযুক্ত রোগীদের তথ্য লোড হচ্ছে...';

  @override
  String get failedToLoadPatients => 'রোগীদের তালিকা লোড করা যায়নি';

  @override
  String patientDashboardTitle(String name) {
    return '$name-এর স্বাস্থ্য';
  }

  @override
  String get patientDashboardDefaultTitle => 'রোগীর ড্যাশবোর্ড';

  @override
  String get loadingPatientDashboard => 'রোগীর ড্যাশবোর্ড লোড হচ্ছে...';

  @override
  String get failedToLoadPatientDashboard => 'রোগীর তথ্য লোড করা যায়নি';

  @override
  String get todaysMedicineStatusTitle => 'আজকের ওষুধের অবস্থা';

  @override
  String adherencePctLabel(String pct) {
    return '$pct% নিয়মমান্য';
  }

  @override
  String get countTakenLabel => 'নেওয়া হয়েছে';

  @override
  String get countMissedLabel => 'বাদ পড়েছে';

  @override
  String get countPendingLabel => 'অপেক্ষমাণ';

  @override
  String get callOnWhatsApp => 'হোয়াটসঅ্যাপে কল করুন';

  @override
  String get whatsappUnavailableHint =>
      'হোয়াটসঅ্যাপ কলের জন্য রোগীর ফোন নম্বর দেওয়া নেই।';

  @override
  String get whatsappCannotOpen => 'এই ডিভাইসে হোয়াটসঅ্যাপ খোলা সম্ভব হয়নি।';

  @override
  String get doctorButtonLabel => 'ডাক্তার';

  @override
  String get latestReadingsTitle => 'সর্বশেষ রিডিং ও প্রবণতা';

  @override
  String get sugarTrendTitle => 'রক্তের সুগারের প্রবণতা';

  @override
  String get bpTrendTitle => 'রক্তচাপের প্রবণতা';

  @override
  String get alertHistoryTitle => 'সতর্কবার্তার ইতিহাস';

  @override
  String get loadingAlerts => 'সতর্কবার্তা লোড হচ্ছে...';

  @override
  String get failedToLoadAlerts => 'সতর্কবার্তার ইতিহাস লোড করা যায়নি';

  @override
  String get noAlertsYet => 'এখনো কোনো সতর্কবার্তা নেই';

  @override
  String get loadMoreAlerts => 'আরও দেখুন';

  @override
  String get missedDoseDetailsLabel => 'মিস হওয়া ডোজ:';

  @override
  String get accessRemovedByPatient => 'রোগী অ্যাক্সেস সরিয়ে নিয়েছেন';

  @override
  String get chatDisclaimer =>
      'এটি স্বাস্থ্য পরামর্শ, রোগ নির্ণয় নয়। জরুরি অবস্থায় ৯৯৯ নম্বরে কল করুন।';

  @override
  String get chatInputHint =>
      'জিজ্ঞাসা করুন বা লিখুন: \"আমার খালি পেটে সুগার ৭.২ mmol/L\"';

  @override
  String get chatSendTooltip => 'পাঠান';

  @override
  String chatCharCounter(String count, String max) {
    return '$count/$max';
  }

  @override
  String get chatTypingIndicator => 'সেবা এআই লিখছে...';

  @override
  String get chatMessageCopied => 'মেসেজ কপি করা হয়েছে';

  @override
  String get chatCopyTooltip => 'মেসেজ কপি করতে চাপ দিয়ে ধরে রাখুন';

  @override
  String get chatEmptyTitle => 'সেবা এআই-কে জিজ্ঞাসা করুন';

  @override
  String get chatEmptySubtitle =>
      'বাংলা বা ইংরেজিতে আপনার স্বাস্থ্য বা লক্ষণ সম্পর্কে প্রশ্ন করুন।';

  @override
  String get chatExamplePromptsHeader => 'দ্রুত কাজ';

  @override
  String get chatQuickActionAddMedicine => 'ওষুধ যোগ করুন';

  @override
  String get chatQuickActionAddMedicineExample =>
      'মেটফরমিন ৫০০মিগ্রা সকাল ৮:০০ AM ও রাত ৯:০০ PM খাওয়ার পর যোগ করুন';

  @override
  String get chatQuickActionRecordSugar => 'সুগার লিখুন';

  @override
  String get chatQuickActionRecordSugarExample =>
      'আমার খালি পেটে সুগার ৭.২ mmol/L';

  @override
  String get chatQuickActionTookMedicine => 'ওষুধ খেয়েছি';

  @override
  String get chatQuickActionTookMedicineExample => 'আমি সকালের ওষুধ খেয়েছি';

  @override
  String get chatQuickActionTodayMedicines => 'আজকের ওষুধ';

  @override
  String get chatQuickActionTodayMedicinesQuery =>
      'আজকে আমার কোন কোন ওষুধ আছে?';

  @override
  String get chatLoadingMessages => 'কথোপকথন লোড হচ্ছে...';

  @override
  String get chatLoadError =>
      'কথোপকথন লোড করা যায়নি। অনুগ্রহ করে আবার চেষ্টা করুন।';

  @override
  String get chatRateLimitReached =>
      'আপনার আজকের চ্যাটের সীমা শেষ হয়েছে। অনুগ্রহ করে আগামীকাল আবার চেষ্টা করুন।';

  @override
  String get chatInputDisabledTomorrowHint =>
      'আজকের সীমা শেষ — আগামীকাল আবার চ্যাট করতে পারবেন';

  @override
  String get chatErrorLlmUnavailable =>
      'এআই সহকারী সাময়িকভাবে অনুপলব্ধ। অনুগ্রহ করে একটু পরে আবার চেষ্টা করুন।';

  @override
  String get chatErrorNetwork =>
      'ইন্টারনেট সংযোগ নেই। অনুগ্রহ করে আবার চেষ্টা করুন।';

  @override
  String get chatErrorServiceNotAvailable => 'সেবাটি বর্তমানে উপলব্ধ নয়।';

  @override
  String get chatSessionsTooltip => 'পূর্ববর্তী চ্যাট';

  @override
  String get chatSessionsTitle => 'চ্যাট ইতিহাস';

  @override
  String get chatNewChat => 'নতুন চ্যাট';

  @override
  String get chatUntitledSession => 'কথোপকথন';

  @override
  String get chatSessionsLoading => 'পূর্ববর্তী চ্যাট লোড হচ্ছে...';

  @override
  String get chatSessionsEmptyTitle => 'এখনো কোনো পূর্ববর্তী চ্যাট নেই';

  @override
  String get chatSessionsEmptySubtitle =>
      'সেবা এআই-কে প্রশ্ন করতে নতুন চ্যাট শুরু করুন।';

  @override
  String get chatSessionsError =>
      'পূর্ববর্তী চ্যাট লোড করা যায়নি। অনুগ্রহ করে আবার চেষ্টা করুন।';

  @override
  String get triageYellowMessage => 'অনুগ্রহ করে শীঘ্রই একজন ডাক্তার দেখান';

  @override
  String get findADoctor => 'ডাক্তার খুঁজুন';

  @override
  String get emergencySeriousTitle => 'এটি গুরুতর হতে পারে';

  @override
  String get call999 => '৯৯৯ নম্বরে কল করুন';

  @override
  String get nearestHospitals => 'নিকটস্থ হাসপাতাল';

  @override
  String get guardianNotifiedStatus => 'আপনার অভিভাবককে জানানো হয়েছে';

  @override
  String get guardianAlertFailedStatus =>
      'সতর্কবার্তা পাঠানো যায়নি, অনুগ্রহ করে কাউকে কল করুন';

  @override
  String get noGuardianConnectedStatus => 'কোনো অভিভাবক যুক্ত নেই';

  @override
  String get connectAGuardian => 'অভিভাবক যুক্ত করুন';

  @override
  String get selfHarmSupportiveMessage =>
      'আপনি একা নন। অনুগ্রহ করে এখনই আপনার বিশ্বাসযোগ্য কারো সাথে কথা বলুন বা সহায়তার জন্য কল করুন।';

  @override
  String get dialerLaunchFailed =>
      'ফোন ডায়ালার খোলা যায়নি। অনুগ্রহ করে ৯৯৯ নম্বরে কল করুন।';

  @override
  String get mapsLaunchFailed => 'এই ডিভাইসে ম্যাপ খোলা সম্ভব হয়নি।';

  @override
  String get locationExplanationTitle => 'জরুরি অবস্থায় অবস্থান শেয়ার';

  @override
  String get locationExplanationBody =>
      'জরুরি অবস্থায় আপনার অভিভাবকের সাথে আপনার অবস্থান শেয়ার করতে সেবাবন্ধু লোকেশন অনুমতি চায়।';

  @override
  String get notNow => 'এখন নয়';

  @override
  String get allowLocation => 'এগিয়ে যান';

  @override
  String alertLatestReadingLabel(String reading) {
    return 'সর্বশেষ রিডিং: $reading';
  }

  @override
  String get openLocationInMaps => 'ম্যাপে অবস্থান দেখুন';

  @override
  String get viewPatientDashboardAction => 'দেখুন';

  @override
  String get voiceMicStartTooltip => 'ভয়েস ইনপুট শুরু করুন';

  @override
  String get voiceMicStopTooltip => 'ভয়েস ইনপুট বন্ধ করুন';

  @override
  String get voiceListeningIndicator =>
      'শোনা হচ্ছে... বন্ধ করতে মাইকে ট্যাপ করুন';

  @override
  String get voiceBanglaUnavailable =>
      'এই ফোনে বাংলা ভয়েস ইনপুট সমর্থিত নয়, অনুগ্রহ করে টাইপ করুন';

  @override
  String get voicePermissionDenied =>
      'মাইক্রোফোনের অনুমতি দেওয়া হয়নি। অনুগ্রহ করে অনুমতি দিন অথবা আপনার প্রশ্ন টাইপ করুন।';

  @override
  String get voicePermissionPermanentlyDenied =>
      'মাইক্রোফোনের অনুমতি স্থায়ীভাবে বন্ধ আছে। সেটিংস খুলে অনুমতি দিন অথবা আপনার প্রশ্ন টাইপ করুন।';

  @override
  String get voiceOpenSettings => 'সেটিংস খুলুন';

  @override
  String get voiceNoSpeechDetected =>
      'কোনো কথা শোনা যায়নি। আবার চেষ্টা করতে মাইকে ট্যাপ করুন অথবা টাইপ করুন।';

  @override
  String get voiceErrorGeneric =>
      'ভয়েস ইনপুটে সমস্যা হয়েছে। অনুগ্রহ করে আবার চেষ্টা করুন অথবা টাইপ করুন।';

  @override
  String get voiceUnavailableOnDevice =>
      'এই ফোনে ভয়েস ইনপুট উপলব্ধ নয়, অনুগ্রহ করে টাইপ করুন।';

  @override
  String get showPassword => 'পাসওয়ার্ড দেখুন';

  @override
  String get hidePassword => 'পাসওয়ার্ড লুকান';

  @override
  String debugApiUrl(String url) {
    return 'API: $url';
  }

  @override
  String get verifyEmailStep1 =>
      'আপনার ইমেইলের ইনবক্স খুলুন (স্প্যাম ফোল্ডারও দেখুন)।';

  @override
  String get verifyEmailStep2 =>
      'সেবাবন্ধু থেকে পাঠানো ভেরিফিকেশন লিঙ্কে ট্যাপ করুন।';

  @override
  String get verifyEmailStep3 =>
      'এখানে ফিরে এসে নিচের \"আমি ভেরিফাই করেছি\" বোতামে ট্যাপ করুন।';

  @override
  String get step1Of2 => 'ধাপ ১ / ২';

  @override
  String get step2Of2 => 'ধাপ ২ / ২';

  @override
  String get languageBnDesc =>
      'অ্যাপের সব লেখা, রিমাইন্ডার ও সেবা এআই বাংলায় দেখুন';

  @override
  String get languageEnDesc =>
      'অ্যাপের সব লেখা, রিমাইন্ডার ও সেবা এআই ইংরেজিতে দেখুন';

  @override
  String get dobInvalidFormat => 'সঠিক ফরম্যাটে তারিখ লিখুন (YYYY-MM-DD)';

  @override
  String get selectDobTooltip => 'ক্যালেন্ডার থেকে তারিখ নির্বাচন করুন';

  @override
  String get bodyInfoSectionTitle => 'শারীরিক তথ্য';

  @override
  String get emergencyContactSectionTitle => 'জরুরি যোগাযোগ';

  @override
  String get heightRangeError => '১–৩০০ সেমি লিখুন';

  @override
  String get weightRangeError => '১–৫০০ কেজি লিখুন';

  @override
  String get greetingMorning => 'শুভ সকাল';

  @override
  String get greetingAfternoon => 'শুভ দুপুর';

  @override
  String get greetingEvening => 'শুভ সন্ধ্যা';

  @override
  String get greetingNight => 'শুভ রাত্রি';

  @override
  String greetingMorningWithName(String name) {
    return 'শুভ সকাল, $name';
  }

  @override
  String greetingAfternoonWithName(String name) {
    return 'শুভ দুপুর, $name';
  }

  @override
  String greetingEveningWithName(String name) {
    return 'শুভ সন্ধ্যা, $name';
  }

  @override
  String greetingNightWithName(String name) {
    return 'শুভ রাত্রি, $name';
  }

  @override
  String get familyStatusSectionTitle => 'পরিবারের অবস্থা';

  @override
  String get loadingGuardians => 'অভিভাবকদের তথ্য লোড হচ্ছে...';

  @override
  String get failedToLoadGuardians => 'অভিভাবকদের তথ্য লোড করা যায়নি';

  @override
  String get healthSnapshotEmptyDesc =>
      'প্রতিদিনের স্বাস্থ্য ট্র্যাক করতে আপনার সুগার বা রক্তচাপের রিডিং যোগ করুন।';

  @override
  String get openSettings => 'সেটিংস খুলুন';

  @override
  String get medicineActive => 'চলমান';

  @override
  String get medicineInactive => 'বন্ধ';

  @override
  String get endDateShortLabel => 'শেষের তারিখ';

  @override
  String get exactAlarmsDisabledTitle => 'নির্দিষ্ট সময়ের অ্যালার্ম বন্ধ আছে';

  @override
  String get exactAlarmsDisabledDesc =>
      'ব্যাটারি সেভিংয়ের কারণে রিমাইন্ডার দেরিতে আসতে পারে। সঠিক সময়ে রিমাইন্ডার পেতে সেটিংস থেকে অনুমতি দিন।';

  @override
  String get testReminderTooltip => 'টেস্ট রিমাইন্ডার (১০ সেকেন্ড)';

  @override
  String get testReminderScheduled =>
      '১০ সেকেন্ড পর একটি টেস্ট রিমাইন্ডার নির্ধারণ করা হয়েছে';

  @override
  String get viewWeeklyAdherenceSub =>
      'গত ৭ দিনের ওষুধ খাওয়ার হিসাব ও অগ্রগতি দেখুন';

  @override
  String get medicineBasicInfoSection => 'ওষুধের বিবরণ';

  @override
  String get medicineScheduleSection => 'সময়সূচি ও রিমাইন্ডার';

  @override
  String get medicineInstructionsDurationSection => 'নির্দেশনা ও মেয়াদ';

  @override
  String get adherenceLast7DaysSub =>
      'গত ৭ দিনের নির্ধারিত ডোজের ওপর ভিত্তি করে';

  @override
  String adherenceDaysTracked(String count) {
    return '$count দিনের হিসাব';
  }

  @override
  String get adherenceLegendGood => 'নিয়মিত (৮০%+)';

  @override
  String get adherenceLegendModerate => 'মাঝারি (৫০–৭৯%)';

  @override
  String get adherenceLegendPoor => 'মনোযোগ প্রয়োজন (<৫০%)';

  @override
  String get adherenceStatusGood => 'নিয়মিত';

  @override
  String get adherenceStatusModerate => 'মাঝারি';

  @override
  String get adherenceStatusPoor => 'মনোযোগ প্রয়োজন';

  @override
  String get weekdayMonShort => 'সোম';

  @override
  String get weekdayTueShort => 'মঙ্গল';

  @override
  String get weekdayWedShort => 'বুধ';

  @override
  String get weekdayThuShort => 'বৃহঃ';

  @override
  String get weekdayFriShort => 'শুক্র';

  @override
  String get weekdaySatShort => 'শনি';

  @override
  String get weekdaySunShort => 'রবি';

  @override
  String get readingStatusNormal => 'স্বাভাবিক';

  @override
  String get readingStatusHigh => 'বেশি';

  @override
  String get readingStatusLow => 'কম';

  @override
  String get readingLatestLabel => 'সর্বশেষ রিডিং';

  @override
  String get normalRangeLegend => 'স্বাভাবিক পরিসীমা';

  @override
  String get triageYellowTitle => 'ডাক্তার দেখানো উচিত';

  @override
  String get chatSessionSeverityUrgent => 'জরুরি';

  @override
  String get chatSessionSeverityCaution => 'সতর্কতা';

  @override
  String get relativeDateToday => 'আজ';

  @override
  String get relativeDateYesterday => 'গতকাল';

  @override
  String relativeDateDaysAgo(String count) {
    return '$count দিন আগে';
  }

  @override
  String chatSessionMessageCount(String count) {
    return '$countটি বার্তা';
  }

  @override
  String get familyGuardianVisibilityNote =>
      'অভিভাবকরা আপনার ওষুধের তথ্য, স্বাস্থ্য রিডিং ও জরুরি সতর্কতা দেখতে পারবেন।';

  @override
  String get familyPermissionVitals => 'স্বাস্থ্য রিডিং';

  @override
  String get familyPermissionMedicines => 'ওষুধ';

  @override
  String get familyPermissionAlerts => 'জরুরি সতর্কতা';

  @override
  String get inviteStepsTitle => 'কীভাবে যুক্ত করবেন';

  @override
  String get inviteStep1 =>
      'এই ৮ অক্ষরের কোডটি আপনার পরিবারের সদস্য বা অভিভাবককে পাঠান।';

  @override
  String get inviteStep2 =>
      'তাদের সেবা-বন্ধু অ্যাপে পরিবার ট্যাবে গিয়ে কোডটি লিখতে বলুন।';

  @override
  String get inviteStep3 => 'আপনার পরিবার ট্যাবে অনুরোধ এলে সেটি গ্রহণ করুন।';

  @override
  String get connectWithCode => 'কোড দিয়ে যুক্ত হন';

  @override
  String get relativeTimeJustNow => 'এইমাত্র';

  @override
  String relativeTimeMinutesAgo(String count) {
    return '$count মিনিট আগে';
  }

  @override
  String relativeTimeHoursAgo(String count) {
    return '$count ঘণ্টা আগে';
  }

  @override
  String get noAlertsSubtitle =>
      'ওষুধ বাদ পড়লে বা জরুরি স্বাস্থ্য সতর্কতা এখানে দেখা যাবে।';

  @override
  String get accountSection => 'অ্যাকাউন্ট';

  @override
  String get languageSection => 'ভাষা';

  @override
  String get signOutConfirmTitle => 'সাইন আউট করবেন?';

  @override
  String get signOutConfirmMessage =>
      'আপনার স্বাস্থ্য তথ্য দেখতে আবার সাইন ইন করতে হবে।';

  @override
  String get appearanceSection => 'থিম';

  @override
  String get themeModeLabel => 'থিম মোড';

  @override
  String get themeModeSystem => 'সিস্টেম';

  @override
  String get themeModeLight => 'হালকা';

  @override
  String get themeModeDark => 'গাঢ়';

  @override
  String get languageBnShort => 'বাংলা';

  @override
  String get languageUpdateError =>
      'ভাষা পরিবর্তন করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get doseTakenSheetTitle => 'আপনি কখন ওষুধটি খেয়েছেন?';

  @override
  String get doseTakenChoiceJustNow => 'এইমাত্র';

  @override
  String doseTakenChoiceScheduled(String time) {
    return 'নির্ধারিত সময়ে ($time)';
  }

  @override
  String get doseTakenChoiceAnother => 'অন্য সময়ে';

  @override
  String get doseTakenSelectTime => 'সময় নির্বাচন করুন';

  @override
  String doseTakenAllowedRangeHint(String start, String end) {
    return 'অনুমোদিত সময়: $start – $end';
  }

  @override
  String doseTakenTimeBeforeAllowed(String time) {
    return 'সময় $time-এর আগে হতে পারবে না';
  }

  @override
  String get doseTakenTimeInFuture => 'ভবিষ্যতের সময় নির্বাচন করা যাবে না';

  @override
  String doseAvailableFrom(String time) {
    return '$time থেকে নেওয়া যাবে';
  }

  @override
  String get doseErrorTooEarly => 'এখনো এই ডোজটি নেওয়ার সময় হয়নি।';

  @override
  String doseErrorTooEarlyWithTime(String time) {
    return 'এখনো সময় হয়নি। $time থেকে নেওয়া যাবে।';
  }

  @override
  String get doseErrorFutureTime => 'ওষুধ নেওয়ার সময় ভবিষ্যতের হতে পারবে না।';

  @override
  String get doseMarkedTakenSnackbar => 'নেওয়া হয়েছে হিসেবে চিহ্নিত।';

  @override
  String get undoAction => 'পূর্বাবস্থায় ফিরুন';

  @override
  String get doseMarkAsNotTaken => 'নেওয়া হয়নি হিসেবে চিহ্নিত করুন';

  @override
  String get doseUndoConfirmTitle => 'নেওয়া হয়নি হিসেবে চিহ্নিত করবেন?';

  @override
  String doseUndoConfirmMessage(String name) {
    return 'আপনি কি নিশ্চিত যে $name নেওয়া হয়নি হিসেবে চিহ্নিত করতে চান?';
  }

  @override
  String get doseMarkedNotTaken => 'নেওয়া হয়নি হিসেবে চিহ্নিত করা হয়েছে।';

  @override
  String get doseErrorUndoLimit =>
      'এই ডোজের জন্য পূর্বাবস্থায় ফেরার সীমা শেষ হয়েছে।';

  @override
  String get doseUndoFailed => 'পূর্বাবস্থায় ফেরানো যায়নি। আবার চেষ্টা করুন।';

  @override
  String doseChipTakenAt(String time) {
    return 'নেওয়া হয়েছে $time';
  }

  @override
  String doseChipTakenLateAt(String time) {
    return 'দেরিতে নেওয়া হয়েছে $time';
  }

  @override
  String doseChipTakenRecordedLater(String time) {
    return 'নেওয়া হয়েছে $time (পরে নথিভুক্ত)';
  }

  @override
  String doseRecordedAt(String time) {
    return 'নথিভুক্ত: $time';
  }

  @override
  String get doseMoreActionsTooltip => 'আরও অপশন';

  @override
  String get actionConfirmButton => 'নিশ্চিত করুন';

  @override
  String get actionEditButton => 'সম্পাদনা';

  @override
  String get actionCancelButton => 'বাতিল';

  @override
  String get actionConfirmingLabel => 'সংরক্ষণ হচ্ছে...';

  @override
  String get actionCancellingLabel => 'বাতিল হচ্ছে...';

  @override
  String get actionYesNoHint => 'আপনি হ্যাঁ বা না বলেও উত্তর দিতে পারেন';

  @override
  String actionTimeLeftMinutesSeconds(String minutes, String seconds) {
    return 'বাকি $minutes মি $seconds সে';
  }

  @override
  String actionTimeLeftSeconds(String seconds) {
    return 'বাকি $seconds সে';
  }

  @override
  String get actionStatusConfirmed => 'নিশ্চিত হয়েছে';

  @override
  String get actionStatusCancelled => 'বাতিল করা হয়েছে';

  @override
  String get actionStatusExpired =>
      'এই নিশ্চয়তার সময় শেষ হয়ে গেছে। পরিবর্তনটি করতে চাইলে অনুগ্রহ করে আবার বলুন।';

  @override
  String get actionStatusAlreadyDone =>
      'এই কাজটি ইতিমধ্যেই সম্পন্ন বা বাতিল হয়ে গেছে।';

  @override
  String get actionErrorGeneric =>
      'কাজটি সম্পন্ন করা যায়নি। অনুগ্রহ করে আবার চেষ্টা করুন।';

  @override
  String actionCardSemanticLabel(String title) {
    return 'কাজের নিশ্চয়তা: $title';
  }

  @override
  String actionConfirmSemanticLabel(String title) {
    return 'নিশ্চিত করুন: $title';
  }

  @override
  String actionEditSemanticLabel(String title) {
    return 'সম্পাদনা করুন: $title';
  }

  @override
  String actionCancelSemanticLabel(String title) {
    return 'বাতিল করুন: $title';
  }

  @override
  String get actionWarningSemanticLabel => 'গুরুত্বপূর্ণ তথ্য';

  @override
  String get voiceSection => 'ভয়েস';

  @override
  String get voiceAutoSendSettingTitle => 'ভয়েস বার্তা স্বয়ংক্রিয়ভাবে পাঠান';

  @override
  String get voiceAutoSendSettingSubtitle =>
      'কথা বলা শেষ হলে ৩ সেকেন্ড পর স্বয়ংক্রিয়ভাবে পাঠানো হবে। যেকোনো কাজের জন্য আপনার নিশ্চয়তা লাগবেই।';

  @override
  String voiceAutoSendingLabel(String seconds) {
    return 'পাঠানো হচ্ছে… ($seconds সে.)';
  }

  @override
  String get voiceAutoSendCancelSemantic =>
      'স্বয়ংক্রিয়ভাবে পাঠানো বাতিল করুন';

  @override
  String get chatFromMedicineList => 'আপনার ওষুধের তালিকা থেকে';

  @override
  String get chatOpenMedicineTab => 'ওষুধ ট্যাব খুলুন';

  @override
  String get chatInteractionInfoLabel => 'ওষুধ মিলিয়ে দেখার তথ্য';

  @override
  String get chatQuickActionCheckMedicine => 'ওষুধ মিলিয়ে দেখুন';

  @override
  String get chatCheckMedicineDialogTitle => 'ওষুধ মিলিয়ে দেখুন';

  @override
  String get chatCheckMedicineFieldLabel => 'ওষুধের নাম';

  @override
  String get chatCheckMedicineFieldHint => 'যেমন: নাপা, অ্যাসপিরিন';

  @override
  String get chatCheckMedicineSubmitButton => 'যাচাই করুন';

  @override
  String chatCheckMedicineQuery(String name) {
    return 'আমি কি আমার ওষুধের সাথে $name খেতে পারব?';
  }

  @override
  String get navProfile => 'প্রোফাইল';

  @override
  String get doctorHomeAppointmentsComingSoon => 'অ্যাপয়েন্টমেন্ট শীঘ্রই আসছে';

  @override
  String get doctorHomeAppointmentsComingSoonDesc =>
      'রোগীদের অ্যাপয়েন্টমেন্ট অনুরোধ এখানে দেখতে এবং পরিচালনা করতে পারবেন।';

  @override
  String get doctorStatusBannerPending =>
      'আপনার অ্যাকাউন্টটি যাচাইকরণের অপেক্ষায় আছে, রোগীরা এখনো আপনাকে দেখতে পাবেন না।';

  @override
  String get doctorStatusBannerApproved =>
      'আপনার অ্যাকাউন্টটি যাচাই করা হয়েছে। রোগীরা এখন আপনার প্রোফাইল খুঁজে পাবেন।';

  @override
  String get doctorStatusBannerRejected =>
      'আপনার যাচাইকরণ অনুরোধটি অনুমোদিত হয়নি। অনুগ্রহ করে আপনার তথ্য যাচাই করে প্রোফাইল হালনাগাদ করুন।';

  @override
  String get specialtySelectHint => 'বিশেষজ্ঞের ধরন নির্বাচন করুন';

  @override
  String get specialtyOtherLabel => 'অন্যান্য বিশেষত্ব';

  @override
  String get specialtyOtherHint => 'আপনার বিশেষত্ব লিখুন';

  @override
  String get specialtyOtherRequired => 'অনুগ্রহ করে আপনার বিশেষত্ব লিখুন';

  @override
  String get specialtyOtherTooLong =>
      'বিশেষত্ব সর্বোচ্চ ১০০ অক্ষরের মধ্যে হতে হবে';

  @override
  String get citySelectHint => 'শহর নির্বাচন করুন';

  @override
  String get doctorSearchTitle => 'ডাক্তার খুঁজুন';

  @override
  String get doctorSearchNameLabel => 'ডাক্তারের নাম';

  @override
  String get doctorSearchNameHint => 'নাম দিয়ে খুঁজুন';

  @override
  String get doctorSearchAllSpecialties => 'সব বিশেষজ্ঞ';

  @override
  String get doctorSearchAllCities => 'সব শহর';

  @override
  String get doctorSearchAreaOptionalLabel => 'এলাকা (ঐচ্ছিক)';

  @override
  String get doctorSearchButton => 'খুঁজুন';

  @override
  String get doctorSearchClearFilters => 'ফিল্টার মুছুন';

  @override
  String get doctorSearchLoading => 'ডাক্তার খোঁজা হচ্ছে...';

  @override
  String get doctorSearchEmptyTitle => 'কোনো ডাক্তার পাওয়া যায়নি';

  @override
  String get doctorSearchEmptyMessage =>
      'ফিল্টার পরিবর্তন করে অথবা অন্য এলাকায় খুঁজে দেখুন।';

  @override
  String get doctorSearchError =>
      'ডাক্তারদের তালিকা লোড করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get doctorSearchLoadMore => 'আরও দেখুন';

  @override
  String get doctorSearchLoadingMore => 'আরও ডাক্তার লোড হচ্ছে...';

  @override
  String get doctorSearchLoadMoreError => 'আরও ডাক্তার লোড করা যায়নি।';

  @override
  String doctorSearchResultsCount(String count) {
    return '$count জন ডাক্তার পাওয়া গেছে';
  }

  @override
  String get doctorProfileTitle => 'ডাক্তারের প্রোফাইল';

  @override
  String get doctorProfileLoading => 'ডাক্তারের প্রোফাইল লোড হচ্ছে...';

  @override
  String get doctorProfileNotFound =>
      'ডাক্তারের প্রোফাইল পাওয়া যায়নি বা বর্তমানে উপলব্ধ নয়।';

  @override
  String get doctorProfileLoadError => 'ডাক্তারের প্রোফাইল লোড করা যায়নি।';

  @override
  String get doctorViewProfile => 'প্রোফাইল দেখুন';

  @override
  String get requestAppointment => 'অ্যাপয়েন্টমেন্ট অনুরোধ করুন';

  @override
  String get appointmentComingSoonHint => 'শীঘ্রই আসছে';

  @override
  String get doctorChamberSectionTitle => 'চেম্বার ও পরামর্শ তথ্য';

  @override
  String get doctorTabSearch => 'ডাক্তার';

  @override
  String get doctorTabAppointments => 'অ্যাপয়েন্টমেন্ট';

  @override
  String get doctorTabPrescriptions => 'প্রেসক্রিপশন';

  @override
  String get viewAction => 'দেখুন';

  @override
  String get appointmentRequestTitle => 'অ্যাপয়েন্টমেন্ট অনুরোধ';

  @override
  String get appointmentPreferredDateLabel => 'পছন্দের তারিখ';

  @override
  String get appointmentPreferredDateHint =>
      'তারিখ নির্বাচন করুন (আজ থেকে ৬০ দিন পর্যন্ত)';

  @override
  String get appointmentDateRequiredError =>
      'অনুগ্রহ করে একটি তারিখ নির্বাচন করুন।';

  @override
  String get appointmentDateRangeError =>
      'আজ থেকে ৬০ দিনের মধ্যে একটি তারিখ নির্বাচন করুন।';

  @override
  String get appointmentTimePreferenceLabel => 'পছন্দের সময় (ঐচ্ছিক)';

  @override
  String get appointmentTimeMorning => 'সকাল';

  @override
  String get appointmentTimeAfternoon => 'বিকাল';

  @override
  String get appointmentTimeEvening => 'সন্ধ্যা';

  @override
  String get appointmentTimeExact => 'নির্দিষ্ট সময়';

  @override
  String appointmentTimeExactSelected(String time) {
    return 'নির্দিষ্ট: $time';
  }

  @override
  String get appointmentTimeNotSpecified => 'উল্লেখ করা হয়নি';

  @override
  String get appointmentTimeClear => 'সময় মুছুন';

  @override
  String get appointmentReasonLabel => 'অ্যাপয়েন্টমেন্টের কারণ';

  @override
  String get appointmentReasonHint => 'আপনার সমস্যা বা প্রশ্ন সংক্ষেপে লিখুন';

  @override
  String get appointmentReasonRequiredError =>
      'অনুগ্রহ করে অ্যাপয়েন্টমেন্টের কারণ লিখুন।';

  @override
  String appointmentReasonTooLongError(String max) {
    return 'কারণ সর্বোচ্চ $max অক্ষরের মধ্যে হতে হবে।';
  }

  @override
  String appointmentReasonCounter(String count, String max) {
    return '$count/$max';
  }

  @override
  String get appointmentShareSummaryTitle =>
      'ডাক্তারের সাথে আমার স্বাস্থ্য সারসংক্ষেপ শেয়ার করুন';

  @override
  String get appointmentShareSummarySubtitle =>
      'ডাক্তারকে আপনার স্বাস্থ্য সারসংক্ষেপ দেখার অনুমতি দিন। আপনি যেকোনো সময় এটি বন্ধ করতে পারবেন।';

  @override
  String get appointmentSubmitButton => 'অনুরোধ পাঠান';

  @override
  String get appointmentSubmitting => 'অনুরোধ পাঠানো হচ্ছে...';

  @override
  String get appointmentRequestSuccess =>
      'অ্যাপয়েন্টমেন্টের অনুরোধ পাঠানো হয়েছে।';

  @override
  String get appointmentErrorLimitReached =>
      'আপনার ইতিমধ্যেই ৩টি চলমান অ্যাপয়েন্টমেন্ট রয়েছে। নতুন অনুরোধের আগে একটি সম্পন্ন বা বাতিল করুন।';

  @override
  String get appointmentErrorDuplicateOpen =>
      'এই ডাক্তারের সাথে আপনার ইতিমধ্যেই একটি চলমান অ্যাপয়েন্টমেন্ট রয়েছে।';

  @override
  String get appointmentErrorDoctorNotFound =>
      'এই ডাক্তারের সাথে বর্তমানে অ্যাপয়েন্টমেন্ট নেওয়া যাচ্ছে না।';

  @override
  String get appointmentErrorGeneric =>
      'অ্যাপয়েন্টমেন্টের অনুরোধ পাঠানো যায়নি। আবার চেষ্টা করুন।';

  @override
  String get myAppointmentsTitle => 'আমার অ্যাপয়েন্টমেন্ট';

  @override
  String get appointmentsSegmentUpcoming => 'আসন্ন';

  @override
  String get appointmentsSegmentRequests => 'অনুরোধ';

  @override
  String get appointmentsSegmentPast => 'পূর্ববর্তী';

  @override
  String get appointmentsLoading => 'অ্যাপয়েন্টমেন্ট লোড হচ্ছে...';

  @override
  String get appointmentsLoadError =>
      'অ্যাপয়েন্টমেন্ট লোড করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get appointmentsLoadMore => 'আরও দেখুন';

  @override
  String get appointmentsLoadMoreError =>
      'আরও অ্যাপয়েন্টমেন্ট লোড করা যায়নি।';

  @override
  String get appointmentsEmptyUpcomingTitle =>
      'কোনো আসন্ন অ্যাপয়েন্টমেন্ট নেই';

  @override
  String get appointmentsEmptyUpcomingMessage =>
      'নিশ্চিত হওয়া অ্যাপয়েন্টমেন্টগুলো নির্ধারিত সময়সহ এখানে দেখা যাবে।';

  @override
  String get appointmentsEmptyRequestsTitle => 'কোনো অপেক্ষমাণ অনুরোধ নেই';

  @override
  String get appointmentsEmptyRequestsMessage =>
      'অ্যাপয়েন্টমেন্টের অনুরোধ করতে একজন ডাক্তার খুঁজুন।';

  @override
  String get appointmentsEmptyPastTitle =>
      'কোনো পূর্ববর্তী অ্যাপয়েন্টমেন্ট নেই';

  @override
  String get appointmentsEmptyPastMessage =>
      'সম্পন্ন, বাতিল, প্রত্যাখ্যাত বা মেয়াদোত্তীর্ণ অ্যাপয়েন্টমেন্ট এখানে দেখা যাবে।';

  @override
  String get appointmentStatusRequested => 'অনুরোধকৃত';

  @override
  String get appointmentStatusConfirmed => 'নিশ্চিত';

  @override
  String get appointmentStatusCompleted => 'সম্পন্ন';

  @override
  String get appointmentStatusCancelled => 'বাতিল';

  @override
  String get appointmentStatusRejected => 'প্রত্যাখ্যাত';

  @override
  String get appointmentStatusExpired => 'মেয়াদোত্তীর্ণ';

  @override
  String get appointmentDetailTitle => 'অ্যাপয়েন্টমেন্টের বিস্তারিত';

  @override
  String get appointmentDetailLoading => 'অ্যাপয়েন্টমেন্টের তথ্য লোড হচ্ছে...';

  @override
  String get appointmentDetailNotFound => 'অ্যাপয়েন্টমেন্ট পাওয়া যায়নি।';

  @override
  String get appointmentDetailLoadError =>
      'অ্যাপয়েন্টমেন্টের তথ্য লোড করা যায়নি।';

  @override
  String get appointmentScheduledTimeLabel => 'নির্ধারিত সময়';

  @override
  String get appointmentPreferredDateValueLabel => 'পছন্দের তারিখ';

  @override
  String get appointmentPreferredTimeValueLabel => 'পছন্দের সময়';

  @override
  String get appointmentReasonSectionTitle => 'কারণ';

  @override
  String get appointmentStatusNoteLabel => 'মন্তব্য';

  @override
  String get appointmentTimelineTitle => 'অবস্থার ধাপসমূহ';

  @override
  String get appointmentTimelineRequested => 'অনুরোধ পাঠানো হয়েছে';

  @override
  String get appointmentTimelineWaiting => 'ডাক্তারের নিশ্চয়তার অপেক্ষায়';

  @override
  String get appointmentTimelineConfirmed => 'ডাক্তার নিশ্চিত করেছেন';

  @override
  String get appointmentTimelineCompleted => 'অ্যাপয়েন্টমেন্ট সম্পন্ন হয়েছে';

  @override
  String get appointmentTimelineRejected => 'ডাক্তার প্রত্যাখ্যান করেছেন';

  @override
  String get appointmentTimelineCancelledByPatient => 'আপনি বাতিল করেছেন';

  @override
  String get appointmentTimelineCancelledByDoctor => 'ডাক্তার বাতিল করেছেন';

  @override
  String get appointmentTimelineCancelled => 'বাতিল করা হয়েছে';

  @override
  String get appointmentTimelineExpired =>
      'মেয়াদোত্তীর্ণ (নিশ্চয়তা ছাড়াই পছন্দের তারিখ পার হয়েছে)';

  @override
  String get appointmentSummaryPermissionUpdated =>
      'স্বাস্থ্য সারসংক্ষেপ শেয়ার করার অনুমতি হালনাগাদ হয়েছে।';

  @override
  String get appointmentSummaryPermissionError =>
      'স্বাস্থ্য সারসংক্ষেপ শেয়ার করার অনুমতি পরিবর্তন করা যায়নি।';

  @override
  String get appointmentSummaryPermissionLocked =>
      'কেবল অনুরোধকৃত বা নিশ্চিত অবস্থায় শেয়ার করার অনুমতি পরিবর্তন করা যাবে।';

  @override
  String get appointmentCancelButton => 'অ্যাপয়েন্টমেন্ট বাতিল করুন';

  @override
  String get appointmentCancelDialogTitle => 'অ্যাপয়েন্টমেন্ট বাতিল করবেন?';

  @override
  String get appointmentCancelDialogMessage =>
      'আপনি কি নিশ্চিত যে এই অ্যাপয়েন্টমেন্টটি বাতিল করতে চান?';

  @override
  String get appointmentCancelReasonLabel => 'কারণ (ঐচ্ছিক)';

  @override
  String get appointmentCancelReasonHint => 'যেমন: অন্য দিনে সময় নিতে চাই';

  @override
  String get appointmentCancelKeepButton => 'অ্যাপয়েন্টমেন্ট রাখুন';

  @override
  String get appointmentCancelConfirmButton => 'হ্যাঁ, বাতিল করুন';

  @override
  String get appointmentCancelSuccess => 'অ্যাপয়েন্টমেন্ট বাতিল করা হয়েছে।';

  @override
  String get appointmentCancelError =>
      'অ্যাপয়েন্টমেন্ট বাতিল করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get prescriptionsTitle => 'প্রেসক্রিপশন';

  @override
  String get prescriptionsLoading => 'প্রেসক্রিপশন লোড হচ্ছে...';

  @override
  String get prescriptionsLoadError =>
      'প্রেসক্রিপশন লোড করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get prescriptionsLoadMore => 'আরও দেখুন';

  @override
  String get prescriptionsLoadMoreError => 'আরও প্রেসক্রিপশন লোড করা যায়নি।';

  @override
  String get prescriptionsEmptyTitle => 'এখনো কোনো প্রেসক্রিপশন নেই';

  @override
  String get prescriptionsEmptyMessage =>
      'অ্যাপয়েন্টমেন্টের পর আপনার ডাক্তার যে ওষুধের তালিকা শেয়ার করবেন তা এখানে দেখা যাবে।';

  @override
  String prescriptionMedicinesCount(String count) {
    return '$countটি ওষুধ';
  }

  @override
  String get prescriptionStatusSent => 'পর্যালোচনা বাকি';

  @override
  String get prescriptionStatusConfirmed => 'নিশ্চিত';

  @override
  String get prescriptionStatusDeclined => 'প্রত্যাখ্যাত';

  @override
  String get prescriptionReviewTitle => 'প্রেসক্রিপশন পর্যালোচনা';

  @override
  String get prescriptionReviewLoading => 'প্রেসক্রিপশন লোড হচ্ছে...';

  @override
  String get prescriptionReviewNotFound => 'প্রেসক্রিপশন পাওয়া যায়নি।';

  @override
  String get prescriptionReviewLoadError => 'প্রেসক্রিপশন লোড করা যায়নি।';

  @override
  String get prescriptionAppointmentDateLabel => 'তারিখ';

  @override
  String get prescriptionDoctorNoteTitle => 'ডাক্তারের নোট';

  @override
  String get prescriptionMedicinesSectionTitle => 'ওষুধসমূহ';

  @override
  String prescriptionDurationDays(String days) {
    return '$days দিন';
  }

  @override
  String prescriptionEndDateLabel(String date) {
    return '$date পর্যন্ত';
  }

  @override
  String get prescriptionInteractionTitle => 'ওষুধ যাচাই নোট';

  @override
  String prescriptionInteractionPair(String newMed, String activeMed) {
    return '$activeMed-এর সাথে $newMed';
  }

  @override
  String get prescriptionInteractionAdviceFallback =>
      'এই তালিকাটি ছোট এবং সম্পূর্ণ নয়। কোনো সতর্কতা না থাকা মানেই নিরাপদ নয়। অনুগ্রহ করে আপনার ডাক্তার বা ফার্মাসিস্টের পরামর্শ নিন।';

  @override
  String get prescriptionDisclaimerFallback =>
      'এটি সেবাবন্ধুর মাধ্যমে আপনার ডাক্তারের শেয়ার করা ওষুধের তালিকা। এটি কোনো অফিসিয়াল প্রেসক্রিপশন নয়; আপনার মূল প্রেসক্রিপশনটি সংরক্ষণ করুন।';

  @override
  String get prescriptionAddAllButton => 'সব যোগ করুন';

  @override
  String prescriptionAddSelectedButton(String count) {
    return 'নির্বাচিতগুলো যোগ করুন ($count)';
  }

  @override
  String get prescriptionDeclineButton => 'প্রত্যাখ্যান করুন';

  @override
  String get prescriptionDeclineDialogTitle =>
      'এই ওষুধের তালিকা প্রত্যাখ্যান করবেন?';

  @override
  String get prescriptionDeclineDialogMessage =>
      'এই তালিকা থেকে কোনো ওষুধ আপনার তালিকায় যোগ করা হবে না।';

  @override
  String get prescriptionDeclineConfirmButton => 'প্রত্যাখ্যান করুন';

  @override
  String get prescriptionDeclineSuccess =>
      'ওষুধের তালিকা প্রত্যাখ্যান করা হয়েছে।';

  @override
  String get prescriptionActionError =>
      'কাজটি সম্পন্ন করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get prescriptionResultTitle => 'ওষুধের তালিকা হালনাগাদ হয়েছে';

  @override
  String prescriptionResultAddedCount(String count) {
    return '$countটি ওষুধ আপনার তালিকায় যোগ হয়েছে';
  }

  @override
  String prescriptionResultSkippedCount(String count) {
    return '$countটি বাদ দেওয়া হয়েছে (ইতিমধ্যেই সক্রিয় আছে)';
  }

  @override
  String get prescriptionResultRemindersUpdated =>
      'আপনার ওষুধ ট্যাব, হোম ডোজ কার্ড এবং লোকাল রিমাইন্ডার হালনাগাদ হয়েছে।';

  @override
  String doctorPatientAgeYears(String age) {
    return '$age বছর';
  }

  @override
  String get doctorAppointmentsTitle => 'অ্যাপয়েন্টমেন্ট';

  @override
  String get doctorTabRequests => 'অনুরোধ';

  @override
  String get doctorTabUpcoming => 'আসন্ন';

  @override
  String get doctorTabPast => 'পূর্ববর্তী';

  @override
  String get doctorRequestsEmptyTitle => 'কোনো নতুন অনুরোধ নেই';

  @override
  String get doctorRequestsEmptyMessage =>
      'রোগীদের পাঠানো অ্যাপয়েন্টমেন্ট অনুরোধ এখানে দেখা যাবে।';

  @override
  String get doctorUpcomingEmptyTitle => 'কোনো আসন্ন অ্যাপয়েন্টমেন্ট নেই';

  @override
  String get doctorUpcomingEmptyMessage =>
      'নিশ্চিত করা অ্যাপয়েন্টমেন্টগুলো এখানে দেখা যাবে।';

  @override
  String get doctorPastEmptyTitle => 'কোনো পূর্ববর্তী অ্যাপয়েন্টমেন্ট নেই';

  @override
  String get doctorPastEmptyMessage =>
      'সম্পন্ন, বাতিল, প্রত্যাখ্যাত বা মেয়াদোত্তীর্ণ অ্যাপয়েন্টমেন্ট এখানে দেখা যাবে।';

  @override
  String get doctorSummarySharedLabel =>
      'স্বাস্থ্য সারসংক্ষেপ শেয়ার করা হয়েছে';

  @override
  String get doctorSummaryNotSharedLabel =>
      'স্বাস্থ্য সারসংক্ষেপ শেয়ার করা হয়নি';

  @override
  String get doctorConfirmButton => 'নিশ্চিত করুন';

  @override
  String get doctorRejectButton => 'প্রত্যাখ্যান';

  @override
  String get doctorConfirmDialogTitle => 'অ্যাপয়েন্টমেন্ট নিশ্চিত করুন';

  @override
  String get doctorConfirmDialogDateLabel => 'অ্যাপয়েন্টমেন্টের তারিখ';

  @override
  String get doctorConfirmDialogTimeLabel =>
      'অ্যাপয়েন্টমেন্টের সময় (১২ ঘণ্টা)';

  @override
  String get doctorConfirmDialogPastTimeError =>
      'অনুগ্রহ করে ভবিষ্যতের একটি তারিখ ও সময় নির্বাচন করুন।';

  @override
  String get doctorConfirmDialogSubmitButton => 'নিশ্চিত করুন';

  @override
  String get doctorConfirmSuccess => 'অ্যাপয়েন্টমেন্ট নিশ্চিত করা হয়েছে।';

  @override
  String get doctorRejectDialogTitle => 'অনুরোধ প্রত্যাখ্যান করবেন?';

  @override
  String get doctorRejectDialogMessage =>
      'অনুরোধটি গ্রহণ করা হয়নি বলে রোগীকে জানানো হবে।';

  @override
  String get doctorRejectReasonLabel => 'কারণ (ঐচ্ছিক)';

  @override
  String get doctorRejectReasonHint => 'যেমন: এই তারিখে সময় নেই';

  @override
  String get doctorRejectConfirmButton => 'প্রত্যাখ্যান করুন';

  @override
  String get doctorRejectSuccess =>
      'অ্যাপয়েন্টমেন্ট অনুরোধ প্রত্যাখ্যান করা হয়েছে।';

  @override
  String get doctorCompleteButton => 'সম্পন্ন হিসেবে চিহ্নিত করুন';

  @override
  String get doctorCompleteConfirmTitle => 'অ্যাপয়েন্টমেন্ট সম্পন্ন হয়েছে?';

  @override
  String get doctorCompleteConfirmMessage =>
      'এটি পরামর্শ সম্পন্ন হিসেবে চিহ্নিত করবে।';

  @override
  String get doctorCompleteSuccess =>
      'অ্যাপয়েন্টমেন্ট সম্পন্ন হিসেবে চিহ্নিত হয়েছে।';

  @override
  String get doctorCompleteTooEarlyHint =>
      'নির্ধারিত সময়ের পরেই সম্পন্ন হিসেবে চিহ্নিত করা যাবে।';

  @override
  String get doctorCancelDialogTitle =>
      'নিশ্চিত করা অ্যাপয়েন্টমেন্ট বাতিল করবেন?';

  @override
  String get doctorCancelDialogMessage =>
      'এই বাতিলের বিষয়ে রোগীকে জানানো হবে।';

  @override
  String get doctorWritePrescriptionButton => 'প্রেসক্রিপশন লিখুন';

  @override
  String get doctorSentPrescriptionsButton => 'পাঠানো প্রেসক্রিপশন';

  @override
  String get doctorSentPrescriptionsTitle => 'পাঠানো প্রেসক্রিপশন';

  @override
  String get doctorSentPrescriptionsEmptyTitle =>
      'কোনো পাঠানো প্রেসক্রিপশন নেই';

  @override
  String get doctorSentPrescriptionsEmptyMessage =>
      'আপনার পাঠানো প্রেসক্রিপশনগুলো এখানে দেখা যাবে।';

  @override
  String get doctorPatientBasicsTitle => 'রোগীর প্রাথমিক তথ্য';

  @override
  String get doctorPatientNameUnknown => 'রোগী';

  @override
  String get doctorTimelineWaitingDoctor => 'আপনার নিশ্চয়তার অপেক্ষায়';

  @override
  String get doctorTimelineConfirmedByYou => 'আপনি নিশ্চিত করেছেন';

  @override
  String get doctorTimelineRejectedByYou => 'আপনি প্রত্যাখ্যান করেছেন';

  @override
  String get doctorTimelineCancelledByPatient => 'রোগী বাতিল করেছেন';

  @override
  String get doctorTimelineCancelledByYou => 'আপনি বাতিল করেছেন';

  @override
  String get doctorErrorInvalidTransition =>
      'এই অ্যাপয়েন্টমেন্টের অবস্থা ইতিমধ্যে পরিবর্তিত হয়েছে। রিফ্রেশ করে আবার চেষ্টা করুন।';

  @override
  String get doctorErrorScheduledTimePast =>
      'নির্ধারিত অ্যাপয়েন্টমেন্টের সময় অবশ্যই ভবিষ্যতের হতে হবে।';

  @override
  String get doctorErrorNotApproved =>
      'আপনার ডাক্তার অ্যাকাউন্ট এখনো এই কাজের জন্য অনুমোদিত নয়।';

  @override
  String get doctorErrorCompleteBeforeScheduledTime =>
      'নির্ধারিত সময় পার হওয়ার পরেই অ্যাপয়েন্টমেন্ট সম্পন্ন করা যাবে।';

  @override
  String get doctorErrorValidationFailed => 'তথ্য যাচাই করে আবার চেষ্টা করুন।';

  @override
  String get doctorErrorActionFailed =>
      'কাজটি সম্পন্ন করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get doctorPrescriptionFormTitle => 'প্রেসক্রিপশন লিখুন';

  @override
  String get doctorPrescriptionSummaryTitle => 'প্রেসক্রিপশন পর্যালোচনা';

  @override
  String doctorPrescriptionMedicineItemHeader(String number) {
    return 'ওষুধ $number';
  }

  @override
  String get doctorPrescriptionMedicineNameLabel => 'ওষুধের নাম';

  @override
  String get doctorPrescriptionMedicineNameHint => 'যেমন: Amlodipine';

  @override
  String get doctorPrescriptionDoseLabel => 'মাত্রা (ঐচ্ছিক)';

  @override
  String get doctorPrescriptionDoseHint => 'যেমন: 5mg';

  @override
  String get doctorPrescriptionScheduleTimesMode => 'নির্দিষ্ট সময়';

  @override
  String get doctorPrescriptionScheduleFreqMode => 'খাওয়ার নিয়ম';

  @override
  String get doctorPrescriptionAddTimeButton => 'সময় যোগ করুন';

  @override
  String get doctorPrescriptionFreqNoteLabel => 'খাওয়ার নিয়ম';

  @override
  String get doctorPrescriptionFreqNoteHint => 'যেমন: ১+০+১ বা দিনে ২ বার';

  @override
  String get doctorPrescriptionInstructionsLabel => 'নির্দেশনা (ঐচ্ছিক)';

  @override
  String get doctorPrescriptionInstructionsHint => 'যেমন: খাওয়ার পর';

  @override
  String get doctorPrescriptionDurationLabel => 'মেয়াদ (দিন, ঐচ্ছিক)';

  @override
  String get doctorPrescriptionDurationHint => 'যেমন: ৩০';

  @override
  String get doctorPrescriptionAddMedicineButton => 'আরও ওষুধ যোগ করুন';

  @override
  String get doctorPrescriptionMaxItemsNotice =>
      'প্রতি প্রেসক্রিপশনে সর্বোচ্চ ১০টি ওষুধ যোগ করা যাবে।';

  @override
  String get doctorPrescriptionNoteLabel => 'রোগীর জন্য নোট (ঐচ্ছিক)';

  @override
  String get doctorPrescriptionNoteHint => 'পরবর্তী পরামর্শ বা নির্দেশনা';

  @override
  String get doctorPrescriptionReviewButton => 'পর্যালোচনা ও পাঠান';

  @override
  String get doctorPrescriptionEditButton => 'সম্পাদনা';

  @override
  String get doctorPrescriptionSendButton => 'প্রেসক্রিপশন পাঠান';

  @override
  String get doctorPrescriptionSending => 'পাঠানো হচ্ছে...';

  @override
  String get doctorPrescriptionSendSuccess =>
      'রোগীর কাছে প্রেসক্রিপশন পাঠানো হয়েছে।';

  @override
  String get doctorPrescriptionSendError =>
      'প্রেসক্রিপশন পাঠানো যায়নি। আবার চেষ্টা করুন।';

  @override
  String get doctorPrescriptionErrorMedicineRequired =>
      'অনুগ্রহ করে ওষুধের নাম লিখুন।';

  @override
  String get doctorPrescriptionErrorScheduleRequired =>
      'অন্তত একটি সময় যোগ করুন বা খাওয়ার নিয়ম লিখুন।';

  @override
  String get doctorPrescriptionErrorDurationInvalid =>
      '১ থেকে ৩৬৫ দিনের মধ্যে একটি পূর্ণ সংখ্যা লিখুন।';

  @override
  String get doctorPrescriptionErrorMaxItems =>
      'সর্বোচ্চ ১০টি ওষুধ যোগ করা যাবে।';

  @override
  String doctorPrescriptionSummaryForPatient(String name) {
    return 'রোগী: $name';
  }

  @override
  String get doctorPrescriptionDetailTitle => 'প্রেসক্রিপশনের বিস্তারিত';

  @override
  String get doctorPrescriptionStatusLabel => 'রোগীর অবস্থা';

  @override
  String get doctorAppointmentPrescriptionsTitle =>
      'এই অ্যাপয়েন্টমেন্টের প্রেসক্রিপশন';

  @override
  String get doctorSummaryButton => 'ডাক্তারের সারসংক্ষেপ';

  @override
  String get doctorSummarySheetTitle => 'ডাক্তারের জন্য সারসংক্ষেপ পিডিএফ';

  @override
  String get doctorSummaryPeriodLabel => 'সময়কাল';

  @override
  String doctorSummaryPeriodDays(String days) {
    return '$days দিন';
  }

  @override
  String doctorSummaryLanguageLabel(String language) {
    return 'ভাষা: $language';
  }

  @override
  String get doctorSummaryLanguageEn => 'ইংরেজি';

  @override
  String get doctorSummaryLanguageBn => 'বাংলা';

  @override
  String get doctorSummaryNoteLabel => 'ডাক্তারের জন্য নোট (ঐচ্ছিক)';

  @override
  String get doctorSummaryNoteHint =>
      'উপসর্গ, প্রশ্ন বা প্রয়োজনীয় তথ্য লিখুন';

  @override
  String doctorSummaryNoteCounter(String count, String max) {
    return '$count/$max';
  }

  @override
  String doctorSummaryNoteTooLongError(String max) {
    return 'নোট সর্বোচ্চ $max অক্ষরের হতে হবে।';
  }

  @override
  String get doctorSummaryPrivacyNotice =>
      'এই পিডিএফ-এ আপনার স্বাস্থ্য তথ্য রয়েছে। কাকে পাঠাবেন তা আপনিই সিদ্ধান্ত নেবেন।';

  @override
  String get doctorSummaryCreatePdfButton => 'পিডিএফ তৈরি করুন';

  @override
  String get doctorSummaryCreatingPdf => 'পিডিএফ তৈরি হচ্ছে...';

  @override
  String get pdfPreviewTitle => 'ডাক্তারের সারসংক্ষেপ';

  @override
  String get pdfShareButton => 'শেয়ার করুন';

  @override
  String get pdfPrintButton => 'প্রিন্ট করুন';

  @override
  String get pdfActionError =>
      'পিডিএফ কাজটি সম্পন্ন করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get pdfErrorForbidden => 'এই সারসংক্ষেপ দেখার অনুমতি আপনার নেই।';

  @override
  String get pdfErrorSummaryNotAllowed =>
      'রোগী এই অ্যাপয়েন্টমেন্টের জন্য স্বাস্থ্য সারসংক্ষেপ শেয়ার করেননি।';

  @override
  String get pdfErrorDoctorNotVerified =>
      'শুধুমাত্র অনুমোদিত সক্রিয় ডাক্তাররা রোগীর সারসংক্ষেপ দেখতে পারবেন।';

  @override
  String get pdfErrorAppointmentNotConfirmed =>
      'শুধুমাত্র নিশ্চিত করা অ্যাপয়েন্টমেন্টের জন্য রোগীর সারসংক্ষেপ দেখা যায়।';

  @override
  String get pdfErrorRateLimited =>
      'আপনি সম্প্রতি অনেকবার পিডিএফ তৈরি করেছেন। কিছুক্ষণ পর আবার চেষ্টা করুন।';

  @override
  String get pdfErrorBusy =>
      'পিডিএফ সেবাটি এখন ব্যস্ত আছে। একটু পর আবার চেষ্টা করুন।';

  @override
  String get pdfErrorFailed =>
      'এই মুহূর্তে পিডিএফ তৈরি করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get pdfErrorNetwork =>
      'ইন্টারনেট সংযোগ নেই অথবা সময় শেষ হয়ে গেছে। আবার চেষ্টা করুন।';

  @override
  String get pdfErrorGeneric => 'পিডিএফ লোড করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get chatSuggestedDoctorsTitle => 'প্রস্তাবিত ডাক্তার';

  @override
  String appointmentSummaryAccessStatus(String state) {
    return 'ডাক্তার আপনার সারসংক্ষেপ দেখতে পারবেন: $state';
  }

  @override
  String get appointmentSummaryStateOn => 'চালু';

  @override
  String get appointmentSummaryStateOff => 'বন্ধ';

  @override
  String appointmentSummaryLastViewed(String dateTime) {
    return 'ডাক্তার সর্বশেষ দেখেছেন: $dateTime';
  }

  @override
  String get doctorPatientSummaryButton => 'রোগীর সারসংক্ষেপ';

  @override
  String get doctorPatientSummaryLoading => 'রোগীর সারসংক্ষেপ লোড হচ্ছে...';

  @override
  String get doctorSummaryNotSharedByPatient => 'রোগী শেয়ার করেননি';
}
