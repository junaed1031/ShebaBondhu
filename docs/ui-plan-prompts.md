# ShebaBondhu: UI Redesign Plan + Copy-Paste Prompts

Ei file e mobile app (`mobile/`) er **sudhu UI** improve korar plan ache. Backend, API, provider logic, Firestore — kichui change hobe na. Pura UI ekbare na kore **part by part**, protita part er jonno **alada branch**.

Protita prompt **self-contained**: code block ta pura copy kore notun Antigravity chat e paste korlei hobe (Standard UI Header prompt er vitorei deya ache).

---

## 0. Kivabe use korbo

1. Protita part er jonno **notun chat** khulo (context clean thake).
2. Niche deya **git routine** diye notun branch banao.
3. Oi part er prompt block ta pura copy kore paste koro.
4. Prompt er upore lekha **thinking level** set koro.
5. Prompt er niche deya **manual check** gulo phone/emulator e dekho.
6. Sob thik thakle PR → `main` e merge → tarpor porer part.

> Order maintain koro. **UI-0 (Design System) shobar age**, karon baki sob part oi shared theme + widget use korbe.

### Git routine (protita part)

```
git checkout main
git pull
git checkout -b ui-X-name
# ... AI kaj korbe ...
cd mobile
flutter analyze
flutter test
cd ..
git add .
git commit -m "ui: part X - short description"
git push -u origin ui-X-name
# GitHub e PR open -> merge -> branch delete
```

---

## 1. Part list (overview)

| # | Branch | Ki hobe | Thinking |
|---|---|---|---|
| UI-0 | `ui-0-design-system` | Theme tokens (color, text, spacing, radius), dark mode, shared widgets | High |
| UI-1 | `ui-1-app-shell` | Bottom nav, common AppBar, profile entry, page transitions | Medium |
| UI-2 | `ui-2-auth-onboarding` | Login, verify email, register step 1 & 2, consent | Medium |
| UI-3 | `ui-3-home-dashboard` | Patient home: greeting, medicine card, health snapshot, family status | Medium |
| UI-4 | `ui-4-medicine` | Medicine list, add/edit form, dose tile, adherence screen + chart | Medium |
| UI-5 | `ui-5-readings` | Add reading, reading history, trend chart | Medium |
| UI-6 | `ui-6-chat` | Sheba AI chat, message bubble, severity banner, emergency card, voice button, sessions | High |
| UI-7 | `ui-7-family` | Family screen, invite, connect, guardian card | Medium |
| UI-8 | `ui-8-guardian-dashboard` | Guardian home + patient dashboard, alert history | Medium |
| UI-9 | `ui-9-profile-misc` | Profile screen, coming soon screen, snackbars/dialogs | Low |
| UI-10 | `ui-10-polish` | Consistency pass, accessibility, dark mode audit, Bangla text overflow | Medium |

```mermaid
flowchart LR
  A["UI-0 Design System"] --> B["UI-1 App Shell"]
  B --> C["UI-2 Auth"]
  B --> D["UI-3 Home"]
  D --> E["UI-4 Medicine"]
  D --> F["UI-5 Readings"]
  B --> G["UI-6 Chat"]
  B --> H["UI-7 Family"]
  H --> I["UI-8 Guardian"]
  B --> J["UI-9 Profile"]
  C & E & F & G & I & J --> K["UI-10 Polish"]
```

> UI-1 er por UI-2 … UI-9 er order flexible, kintu ekbare ekta branch e kaj koro, merge koro, tarpor porer ta.

---

## 2. Design direction (shob prompt e eta follow hobe)

Tumi chaile ei section edit korte paro — prompt gulo ei rules er upor depend kore.

- **Target user:** Bangladeshi patient (onek somoy boyosko), ar tader family guardian. Bangla-first.
- **Feel:** calm, trustworthy, clean, medical but warm. Kono flashy gradient/glassmorphism na.
- **Primary color:** teal `#006A60` (already ache). Material 3 `ColorScheme.fromSeed`.
- **Semantic colors:** success = green (taken / normal), warning = amber (late / borderline), danger = red (missed / high / emergency), info = blue.
- **Text:** Noto Sans Bengali. Body minimum 16sp, important number (sugar, BP, time) boro + bold.
- **Touch target:** minimum 48dp, primary action button 56dp height, full width on forms.
- **Spacing scale:** 4, 8, 12, 16, 24, 32. Card radius 16, button radius 12.
- **States:** protita data screen e loading (skeleton/shimmer-like placeholder ba spinner), empty (icon + message + action), error (message + retry) — shared widget diye.
- **Dark mode** support thakbe (system follow).
- **Accessibility:** contrast thik rakhbe, icon-only button e `tooltip`/`Semantics` label.

---

## 3. Prompts

### UI-0: Design System (thinking: HIGH)

Branch: `ui-0-design-system`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are now doing a UI-ONLY redesign, part by part. This is part UI-0: Design System.

Read first: docs/ui-plan-prompts.md (section 2 "Design direction"), docs/ShebaBondhu_Project_Overview.md (section 4), mobile/lib/core/theme/app_theme.dart, mobile/lib/main.dart, and skim mobile/lib/features/ to see which widgets are repeated.

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, theme, layout, styling). Do NOT change providers, repositories, models, API calls, routing logic, redirects, notification logic, or backend.
- Do NOT remove or rename any widget Key (e.g. Key('nav_destination_home')). Tests in mobile/test depend on them.
- Every user-visible string must come from AppLocalizations. If you add a string, add it to BOTH mobile/lib/core/l10n/app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- No new packages unless you ask me first and explain why.
- Keep it simple: no over-engineered abstractions.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. If a test fails only because of visual/text changes, fix the test minimally and tell me why; if it fails because of logic, fix your code instead.
- End with: files created/changed, what I should check manually on the emulator, and any assumptions.

TASK (UI-0):
1. Rewrite mobile/lib/core/theme/app_theme.dart into a proper design system:
   - Keep primary seed color #006A60 and font NotoSansBengali.
   - Add design tokens: AppSpacing (4, 8, 12, 16, 24, 32), AppRadius (card 16, button 12, chip 8), and semantic colors via a ThemeExtension `AppColors` (success, warning, danger, info + their "container"/"on" variants) with proper light AND dark values.
   - Full TextTheme tuned for Bangla readability (body min 16sp, titles bold, a large "metric" style for numbers like sugar/BP).
   - Component themes for light and dark: AppBar, Card, ElevatedButton, FilledButton, OutlinedButton, TextButton (min height 48, primary 56), InputDecoration (filled, rounded, clear error style), Chip, NavigationBar, SnackBar (floating), Dialog, BottomSheet, ListTile, Divider, FloatingActionButton.
   - Avoid duplicating light/dark code: build both from one private builder function.
2. Make sure main.dart uses lightTheme, darkTheme and ThemeMode.system.
3. Create shared widgets in mobile/lib/shared/widgets/ (one file each):
   - app_card.dart: AppCard (padding, optional onTap, optional title row with icon + trailing action).
   - section_header.dart: SectionHeader (title + optional "see all" action).
   - primary_button.dart: PrimaryButton (full width, loading state that shows spinner and disables tap, optional icon).
   - state_views.dart: LoadingView, EmptyStateView (icon, title, message, optional action button), ErrorStateView (message + retry button).
   - status_chip.dart: StatusChip with variants success/warning/danger/info/neutral using AppColors.
   - metric_tile.dart: MetricTile (label, big value, unit, optional status color) for readings.
4. Do NOT refactor the feature screens yet (later parts will use these widgets). Only update a screen if it breaks because of the theme change.
5. Add a short "Design system" section at the end of docs/repo-structure.md listing the tokens and shared widgets and how to use them.
```

**Manual check:**
- App light ar dark mode dui tai open hoy, kono screen e crash nai.
- Button, text field, card er look ek rokom (rounded, boro touch target).
- `flutter test` pass.

---

### UI-1: App Shell + Navigation (thinking: MEDIUM)

Branch: `ui-1-app-shell`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are doing a UI-ONLY redesign, part by part. UI-0 (design system: AppTheme tokens, AppColors ThemeExtension, shared widgets in mobile/lib/shared/widgets/) is already merged. This is part UI-1: App Shell + Navigation.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, mobile/lib/core/theme/app_theme.dart, mobile/lib/shared/widgets/, mobile/lib/core/routing/main_navigation_scaffold.dart, mobile/lib/core/routing/app_router.dart.

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, theme, layout, styling). Do NOT change providers, repositories, models, API calls, routing logic, redirects, notification/FCM logic, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test depend on them.
- Every user-visible string must come from AppLocalizations. New strings go into BOTH app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- Use the design tokens and shared widgets from UI-0. No hard-coded colors, font sizes or magic paddings.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. Fix tests minimally only if they fail because of visual/text changes, and explain.
- End with: files changed, what I should check manually, and any assumptions.

TASK (UI-1):
1. main_navigation_scaffold.dart: restyle ONLY the build() UI part. Keep all initState/FCM/lifecycle code exactly as it is. Keep the patient 5-tab and guardian 2-tab logic and all nav Keys.
   - NavigationBar: clear selected indicator, labels always shown, icons consistent (outlined/filled pairs), works well in Bangla (no label overflow).
2. Create mobile/lib/shared/widgets/app_top_bar.dart: a reusable AppBar widget (title, optional subtitle, optional actions, profile avatar button that navigates to '/profile' using the existing route). Use it in the tab root screens (Home, Chat, Medicine, Family, guardian home) ONLY for replacing their current AppBar; do not redesign the screen bodies yet.
3. Add a consistent page transition for pushed routes via the theme's pageTransitionsTheme (simple fade/slide, nothing fancy). Do not touch route definitions.
4. Make sure the shell looks right in light and dark mode and with Bangla locale.
```

**Manual check:**
- Patient login → 5 tab, guardian login → 2 tab, tab switch thik moto kaj kore.
- Notification tap kore age je screen e jeto, ekhono sekhane jay.
- Top right e profile avatar → Profile screen.

---

### UI-2: Auth + Onboarding (thinking: MEDIUM)

Branch: `ui-2-auth-onboarding`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are doing a UI-ONLY redesign, part by part. UI-0 (design system) and UI-1 (app shell) are merged. This is part UI-2: Auth + Onboarding screens.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, docs/ShebaBondhu_Project_Overview.md section 4.1, mobile/lib/shared/widgets/, and all files in mobile/lib/features/auth/screens/.

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, layout, styling). Do NOT change providers, repositories, models, API calls, validation logic, routing/redirects, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test depend on them.
- Every user-visible string must come from AppLocalizations. New strings go into BOTH app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- Use the design tokens and shared widgets from UI-0. No hard-coded colors, font sizes or magic paddings.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. Fix tests minimally only if they fail because of visual/text changes, and explain.
- End with: files changed, what I should check manually, and any assumptions.

TASK (UI-2): redesign these screens:
1. login_screen.dart: app logo/name area (use an Icon + app name text, no new image assets), short Bangla tagline, Google sign-in button and email/password form clearly separated with an "or" divider, PrimaryButton with loading state, friendly error display. Keep the existing full-screen server-error/retry view but restyle it with ErrorStateView.
2. verify_email_screen.dart: illustration-like icon, clear instructions, resend button with its current cooldown/behavior, "I have verified" action.
3. register_step1_screen.dart: language choice and role choice as large selectable cards (icon + title + one-line description) instead of small radios/dropdowns, grouped form fields, step indicator "Step 1 of 2".
4. register_step2_screen.dart: step indicator "Step 2 of 2", group fields into sections (conditions, allergies, body info, emergency contact) with SectionHeader, conditions as FilterChips, clear "Skip for now" vs "Save" actions.
5. consent_screen.dart: readable sections with icons (data usage, AI is not a doctor, family sharing), checkbox(es) and PrimaryButton at the bottom (sticky), disabled until consent is given (keep current logic).
6. All screens: scrollable, keyboard-safe (no overflow when keyboard opens), SafeArea, max content width ~480 on large screens.
```

**Manual check:**
- Notun account: login → verify → step1 → consent → step2 → home, kono overflow/yellow-black stripe nai.
- Keyboard open korle field dhaka pore na.
- Bangla ar English dui language e check.

---

### UI-3: Patient Home Dashboard (thinking: MEDIUM)

Branch: `ui-3-home-dashboard`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are doing a UI-ONLY redesign, part by part. UI-0 (design system) and UI-1 (app shell) are merged. This is part UI-3: Patient Home Dashboard.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, docs/ShebaBondhu_Project_Overview.md section 4.2, mobile/lib/shared/widgets/, mobile/lib/features/home/ (home_screen.dart and widgets/), and the providers these widgets watch (read only, do not change them).

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, layout, styling). Do NOT change providers, repositories, models, API calls, routing logic, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test depend on them.
- Every user-visible string must come from AppLocalizations. New strings go into BOTH app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- Use the design tokens and shared widgets from UI-0. No hard-coded colors, font sizes or magic paddings.
- Do NOT add features that have no backend yet (no SOS logic, no tips API, no appointments). Only restyle what exists.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. Fix tests minimally only if they fail because of visual/text changes, and explain.
- End with: files changed, what I should check manually, and any assumptions.

TASK (UI-3):
1. home_screen.dart: greeting header (time-based greeting + user name + today's date in the current locale), pull-to-refresh kept, sections spaced with SectionHeader, consistent vertical rhythm.
2. widgets/medicine_card.dart (Today's medicines): each dose as a clear row (time big, medicine name + dose, StatusChip for taken/pending/late/missed using AppColors), large "Taken" button (min 48dp) with loading feedback, progress summary at the top (e.g. "3 of 5 taken" with a LinearProgressIndicator), empty state with action to add medicine.
3. widgets/health_snapshot.dart: use MetricTile for latest sugar and BP, status color based on existing reading_utils logic (do not change that logic), small trend if already present, empty state with "Add reading" action.
4. Family status section (whatever currently exists on home): restyle as an AppCard with guardian avatars/names or a "Connect a guardian" call to action.
5. Use LoadingView/ErrorStateView consistently for each section (a section error must not break the whole page).
```

**Manual check:**
- Home e dose "Taken" chaple status update hoy (age moto).
- Kono medicine/reading na thakle empty state + action button dekhay.
- Pull to refresh kaj kore.

---

### UI-4: Medicine (thinking: MEDIUM)

Branch: `ui-4-medicine`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are doing a UI-ONLY redesign, part by part. UI-0 (design system) and UI-1 (app shell) are merged. This is part UI-4: Medicine screens.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, docs/ShebaBondhu_Project_Overview.md section 4.3, mobile/lib/shared/widgets/, and mobile/lib/features/medicine/ (screens/ and widgets/). Read providers/models only to understand data; do not change them.

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, layout, styling). Do NOT change providers, repositories, models, API calls, notification/reminder scheduling, routing logic, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test depend on them.
- Every user-visible string must come from AppLocalizations. New strings go into BOTH app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- Use the design tokens and shared widgets from UI-0. No hard-coded colors, font sizes or magic paddings.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. Fix tests minimally only if they fail because of visual/text changes, and explain.
- End with: files changed, what I should check manually, and any assumptions.

TASK (UI-4):
1. medicine_list_screen.dart: clean list of medicine cards (name bold, dose, schedule times as small chips, active/inactive state), clear FAB or button to add, edit/delete accessible (keep existing actions and confirmation logic; restyle the confirm dialog), link/card to the adherence screen, empty state.
2. widgets/dose_tile.dart: consistent with the home medicine card (time, name, StatusChip, Taken action).
3. add_medicine_screen.dart (add + edit mode): group fields into sections, time pickers shown as removable chips with an "Add time" button, frequency/selection controls as SegmentedButton or chips where it fits the existing options, sticky bottom PrimaryButton with loading state, inline validation errors styled from the theme. Keep all existing validation and submit logic.
4. adherence_screen.dart + widgets/adherence_chart.dart: summary card on top (weekly percentage, big number), restyled chart using AppColors (success/warning/danger) with readable Bangla day labels, legend, dark mode friendly.
```

**Manual check:**
- Medicine add, edit, delete sob kaj kore; reminder age moto ase.
- Adherence chart light/dark dui mode e porajay.

---

### UI-5: Health Readings (thinking: MEDIUM)

Branch: `ui-5-readings`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are doing a UI-ONLY redesign, part by part. UI-0 (design system) and UI-1 (app shell) are merged. This is part UI-5: Health Readings screens.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, mobile/lib/shared/widgets/, and mobile/lib/features/readings/ (screens/, widgets/, data/reading_utils.dart). Read providers/models only to understand data; do not change them.

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, layout, styling). Do NOT change providers, repositories, models, reading_utils logic, API calls, routing logic, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test depend on them.
- Every user-visible string must come from AppLocalizations. New strings go into BOTH app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- Use the design tokens and shared widgets from UI-0. No hard-coded colors, font sizes or magic paddings.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. Fix tests minimally only if they fail because of visual/text changes, and explain.
- End with: files changed, what I should check manually, and any assumptions.

TASK (UI-5):
1. add_reading_screen.dart: reading type selector as a SegmentedButton/large chips (sugar / BP / whatever types exist), big numeric input fields with unit suffix, context options (e.g. fasting/after meal if they exist) as chips, live status hint under the value using existing reading_utils (normal/high/low with AppColors), sticky PrimaryButton with loading state. Keep the `initialType` query param behavior.
2. reading_history_screen.dart: type filter on top, latest value summary using MetricTile, list grouped by date with readable time, each row with a StatusChip, empty and error states.
3. widgets/trend_chart.dart: restyle with theme colors, readable axis labels in Bangla, normal-range band if the data supports it (purely visual, use existing thresholds), dark mode friendly.
```

**Manual check:**
- Sugar ar BP reading add hoy, history te dekhay, home snapshot update hoy.
- Chart light/dark e thik.

---

### UI-6: Sheba AI Chat (thinking: HIGH)

Branch: `ui-6-chat`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are doing a UI-ONLY redesign, part by part. UI-0 (design system) and UI-1 (app shell) are merged. This is part UI-6: Sheba AI Chat.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, docs/ShebaBondhu_Project_Overview.md sections 4.3 and 5, mobile/lib/shared/widgets/, and mobile/lib/features/chat/ (screens/, widgets/). Read providers (chat_provider, voice_input_provider) only to understand state; do not change them.

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, layout, styling). Do NOT change providers, repositories, models, API calls, voice/speech logic, location logic, triage/severity mapping logic, routing logic, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test (chat_screen_test, voice_input_chat_test, severity_* tests) depend on them.
- Every user-visible string must come from AppLocalizations. New strings go into BOTH app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- Use the design tokens and shared widgets from UI-0. No hard-coded colors, font sizes or magic paddings.
- Safety: the emergency card and severity banner must stay highly visible and must never be hidden, collapsed by default, or made less prominent. The "guidance, not diagnosis" disclaimer must stay visible.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. Fix tests minimally only if they fail because of visual/text changes, and explain.
- End with: files changed, what I should check manually, and any assumptions.

TASK (UI-6):
1. chat_screen.dart: modern chat layout: messages list auto-scrolls to bottom, date separators if timestamps exist, welcome/empty state with 3-4 tappable example prompts in Bangla (tapping fills the input, no new logic), typing/"Sheba is thinking" indicator while waiting for a reply (use the existing loading state), small persistent disclaimer line.
2. Input bar: rounded text field that grows to max ~4 lines, send button (disabled when empty/sending), voice_input_button.dart restyled with a clear listening state (pulsing/colored, label "listening..."), safe with keyboard.
3. widgets/message_bubble.dart: user vs assistant bubbles clearly different (alignment, color from colorScheme, radius), readable line height for Bangla, timestamp small, selectable text.
4. widgets/severity_banner.dart: color by severity using AppColors (info/warning/danger), icon + short title + message.
5. widgets/emergency_card.dart: very prominent danger card with large call action(s) and location info as currently implemented; keep all existing button behavior.
6. chat_sessions_screen.dart: list of sessions with title/preview, relative date, empty state, restyled delete/confirm if present.
```

**Manual check:**
- Message pathale reply ase, scroll niche jay, thinking indicator dekhay.
- Emergency type message ("buke onek betha, nisshash nite parchi na") dile emergency card boro kore dekhay, call button kaj kore.
- Voice input (Bangla) kaj kore, listening state bojha jay.

---

### UI-7: Family (patient side) (thinking: MEDIUM)

Branch: `ui-7-family`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are doing a UI-ONLY redesign, part by part. UI-0 (design system) and UI-1 (app shell) are merged. This is part UI-7: Family screens.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, docs/ShebaBondhu_Project_Overview.md sections 4.3 and 7, mobile/lib/shared/widgets/, and mobile/lib/features/family/ (screens/, widgets/). Read providers/models only to understand data; do not change them.

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, layout, styling). Do NOT change providers, repositories, models, API calls, permission logic, routing logic, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test depend on them.
- Every user-visible string must come from AppLocalizations. New strings go into BOTH app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- Use the design tokens and shared widgets from UI-0. No hard-coded colors, font sizes or magic paddings.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. Fix tests minimally only if they fail because of visual/text changes, and explain.
- End with: files changed, what I should check manually, and any assumptions.

TASK (UI-7):
1. family_screen.dart: role-aware as it is now. Patient: list of connected guardians using guardian_card, clear "Invite a guardian" call to action, short explanation of what guardians can see. Guardian: list of patients and "Connect with code" action. Empty states for both.
2. widgets/guardian_card.dart: avatar with initials, name, relation/phone if available, permission summary as small chips, revoke action with a clear (danger styled) confirmation dialog. Keep existing revoke logic.
3. invite_screen.dart: invite code shown big and monospace-like with letter spacing, copy and share buttons (existing share_plus logic), expiry info if available, simple 1-2-3 steps explaining how the guardian uses the code.
4. connect_screen.dart: code input as a large, centered field (auto uppercase if the current logic allows), PrimaryButton with loading, clear success/error feedback.
```

**Manual check:**
- Patient invite code banay, copy/share kaj kore.
- Guardian code diye connect hoy, list e dekhay; revoke korle chole jay.

---

### UI-8: Guardian Dashboard (thinking: MEDIUM)

Branch: `ui-8-guardian-dashboard`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are doing a UI-ONLY redesign, part by part. UI-0 (design system), UI-1 (app shell) and UI-7 (family) are merged. This is part UI-8: Guardian home + patient dashboard.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, docs/ShebaBondhu_Project_Overview.md section 4.4, mobile/lib/shared/widgets/, mobile/lib/features/guardian_home/ (screens/, widgets/), and the guardian part of mobile/lib/features/home/home_screen.dart. Read providers/models only to understand data; do not change them.

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, layout, styling). Do NOT change providers, repositories, models, API calls, push refresh logic, routing logic, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test (guardian_dashboard_test, guardian_status_chip_test, push_routing tests) depend on them.
- Every user-visible string must come from AppLocalizations. New strings go into BOTH app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- Use the design tokens and shared widgets from UI-0. No hard-coded colors, font sizes or magic paddings.
- Do NOT add features without backend (no doctor list, no report sharing). Only restyle what exists.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. Fix tests minimally only if they fail because of visual/text changes, and explain.
- End with: files changed, what I should check manually, and any assumptions.

TASK (UI-8):
1. Guardian home (patient list): each patient as an AppCard with avatar/initials, name, today's overall medicine status as a StatusChip (green all taken / amber late / red missed, using AppColors and the existing status logic), last update time, tap to open dashboard. Empty state with "Connect with code".
2. guardian_dashboard_screen.dart: header card with patient name, overall status and the existing Call (WhatsApp) action as a prominent button; then sections with SectionHeader.
3. widgets/patient_medicine_status.dart: dose timeline/list with time + StatusChip, summary on top.
4. widgets/patient_readings.dart: MetricTile for latest sugar/BP, trend as currently implemented, restyled.
5. widgets/alert_history.dart: timeline-style list, icon and color by alert type/severity, relative time, empty state.
6. Pull-to-refresh kept; per-section loading/error states.
```

**Manual check:**
- Guardian login → patient list status color thik.
- Dashboard e medicine, reading, alert sob dekhay; Call button WhatsApp khole.
- Push notification tap → ei dashboard e ase.

---

### UI-9: Profile + Misc (thinking: LOW)

Branch: `ui-9-profile-misc`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. We are doing a UI-ONLY redesign, part by part. UI-0 (design system) and UI-1 (app shell) are merged. This is part UI-9: Profile + misc screens.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, mobile/lib/shared/widgets/, mobile/lib/features/profile/screens/profile_screen.dart, mobile/lib/shared/widgets/coming_soon_screen.dart. Read providers only to understand data; do not change them.

UI-ONLY RULES (must follow):
- Change only presentation code (widgets, layout, styling). Do NOT change providers, repositories, models, API calls, logout/language logic, routing logic, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test depend on them.
- Every user-visible string must come from AppLocalizations. New strings go into BOTH app_en.arb and app_bn.arb (proper Bangla), then run `flutter gen-l10n`.
- Use the design tokens and shared widgets from UI-0. No hard-coded colors, font sizes or magic paddings.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results. Fix tests minimally only if they fail because of visual/text changes, and explain.
- End with: files changed, what I should check manually, and any assumptions.

TASK (UI-9):
1. profile_screen.dart: header with large avatar (initials), name, role badge, email; grouped settings-style sections (Health profile, Language, Account) using ListTile groups inside cards; health profile fields shown read-only-friendly with the existing edit flow restyled; logout as a danger-styled button with confirmation dialog (keep logic).
2. coming_soon_screen.dart: friendly icon, title, short description per feature (Doctor etc.), consistent with EmptyStateView.
3. Search the app for raw SnackBar/AlertDialog usage that ignores the theme and make them consistent (floating snackbar, themed dialogs). Do not change when/why they are shown.
```

**Manual check:**
- Profile edit save hoy, language change kaj kore, logout confirmation ase.
- Doctor tab e coming soon screen sundor dekhay.

---

### UI-10: Final Polish + Audit (thinking: MEDIUM)

Branch: `ui-10-polish`

```
Project: ShebaBondhu (Flutter app in mobile/, FastAPI backend in backend/). I am a solo developer. UI parts UI-0 to UI-9 of the UI-only redesign are merged. This is part UI-10: final consistency, accessibility and dark-mode audit.

Read first: docs/ui-plan-prompts.md (section 2), the "Design system" section of docs/repo-structure.md, mobile/lib/core/theme/, mobile/lib/shared/widgets/, then go through every screen under mobile/lib/features/.

UI-ONLY RULES (must follow):
- Change only presentation code. Do NOT change providers, repositories, models, API calls, routing logic, notification logic, or backend.
- Do NOT remove or rename any widget Key. Tests in mobile/test depend on them.
- Every user-visible string must come from AppLocalizations (BOTH app_en.arb and app_bn.arb), then run `flutter gen-l10n`.
- No new packages unless you ask me first.
- After coding run in mobile/: `flutter gen-l10n`, `flutter analyze`, `flutter test`. Show the exact results.
- End with: files changed, a short audit report, and what I should check manually.

TASK (UI-10):
1. Find and replace leftover hard-coded Colors.*, Color(0x...), TextStyle(fontSize: ...) and magic EdgeInsets in feature code with theme/tokens (keep intentional ones and list them).
2. Find hard-coded user-visible strings not coming from AppLocalizations; move them to both .arb files with proper Bangla.
3. Accessibility: icon-only buttons get tooltip/Semantics labels; touch targets >= 48dp; check text contrast in light and dark.
4. Bangla/large text: make sure no screen overflows with Bangla locale and with system text scale 1.3 (use Flexible/Expanded/ellipsis/wrap where needed).
5. Make loading/empty/error states consistent everywhere (shared state_views).
6. Remove unused widgets/imports created during the redesign; flutter analyze must have zero warnings in changed files.
7. Write a short audit report at the end of your answer: what was fixed, what is still inconsistent, suggestions for later.
```

**Manual check:**
- Phone settings e font size boro kore sob screen dekho — overflow nai.
- Dark mode e sob screen porajay.
- Bangla + English dui tai full flow.

---

## 4. Jodi AI vul kore (fix prompt)

Kono part e AI rule break korle (logic change korlo, Key muche dilo, test fail) ei prompt ta same chat e paste koro:

```
Stop. Review your changes with `git diff main` and check against the UI-ONLY RULES:
1. List every change that touches providers, repositories, models, API calls, routing/redirect logic, notification logic, or backend. Revert those.
2. List any widget Key that was removed or renamed. Restore it.
3. List any hard-coded user-visible string. Move it to app_en.arb and app_bn.arb.
4. Run `flutter gen-l10n`, `flutter analyze`, `flutter test` in mobile/ and show results.
Only presentation changes are allowed in this branch.
```

## 5. Review prompt (merge er age, notun chat e)

```
Project: ShebaBondhu (Flutter app in mobile/). I am on branch [BRANCH NAME] which should contain a UI-ONLY change for part [UI-X] described in docs/ui-plan-prompts.md.
Act as a strict reviewer. Run `git diff main --stat` and `git diff main`, then check:
- Only presentation code changed (no provider/repository/model/API/routing/notification/backend logic changes).
- No widget Key removed or renamed.
- All strings localized in both app_en.arb and app_bn.arb, Bangla text natural.
- Theme tokens and shared widgets used; no hard-coded colors/sizes.
- Light and dark mode both handled; no obvious overflow risk with Bangla text.
- Emergency/severity UI still prominent (if chat touched).
Run `flutter analyze` and `flutter test` in mobile/. Give me a list of problems (file + line + fix) and a final verdict: MERGE or FIX FIRST. Do not edit files.
```
