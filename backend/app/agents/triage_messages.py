"""Fixed, safe bilingual messages returned by the Triage Agent without LLM generation."""

EMERGENCY_MESSAGE_BILINGUAL = (
    "জরুরি সতর্কতা: আপনার লক্ষণ বা পাঠ অনুযায়ী এটি গুরুতর জরুরি অবস্থা হতে পারে। "
    "অনুগ্রহ করে দেরি না করে এখনই নিকটস্থ হাসপাতালের জরুরি বিভাগে যান অথবা 999-এ কল করুন "
    "এবং পাশে থাকা কাউকে জানান। (এটি প্রাথমিক সতর্কতা, ডাক্তারি রোগ নির্ণয় নয়।)\n\n"
    "Emergency warning: Based on what you shared, this may be an urgent medical emergency. "
    "Please go to the nearest hospital emergency department immediately or call 999, "
    "and let someone nearby know right away. (This is urgent guidance, not a medical diagnosis.)"
)

# IMPORTANT: Keep zero phone numbers / digits here until a verified helpline replaces HELPLINE_TODO.
SELF_HARM_MESSAGE_BILINGUAL = (
    "আপনি এখন খুব কঠিন সময়ের মধ্য দিয়ে যাচ্ছেন জেনে আমরা গভীরভাবে চিন্তিত। আপনি একা নন। "
    "অনুগ্রহ করে এখনই আপনার বিশ্বাসযোগ্য কোনো পরিবারের সদস্য, বন্ধু বা অভিভাবকের সাথে কথা বলুন "
    "এবং দ্রুত একজন ডাক্তার বা নিকটস্থ জরুরি সেবার সাথে যোগাযোগ করুন। "
    "সহায়তা হেল্পলাইন: HELPLINE_TODO।\n\n"
    "I am really sorry you are going through such a difficult moment, and you do not have to face it alone. "
    "Please reach out right now to someone you trust, such as a family member or close friend, "
    "and contact a doctor or your nearest emergency services immediately. "
    "Support helpline: HELPLINE_TODO."
)

LLM_FALLBACK_MESSAGE_EN = (
    "I couldn't process that right now. If you feel unwell, please contact a doctor or call 999."
)

LLM_FALLBACK_MESSAGE_BN = (
    "আমি এই মুহূর্তে এটি প্রক্রিয়া করতে পারিনি। আপনার শরীর খারাপ লাগলে অনুগ্রহ করে ডাক্তারের সাথে যোগাযোগ করুন অথবা 999-এ কল করুন।\n\n"
    "I couldn't process that right now. If you feel unwell, please contact a doctor or call 999."
)


def get_llm_fallback_message(language: str | None) -> str:
    """Return the docs/architecture.md section 9.4 fallback message in the user's language."""
    if isinstance(language, str) and language.strip().lower() == "en":
        return LLM_FALLBACK_MESSAGE_EN
    return LLM_FALLBACK_MESSAGE_BN
