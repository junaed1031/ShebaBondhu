# ShebaBondhu: UI Redesign Plan + Copy-Paste Prompts

Ei file e mobile app (`mobile/`) er **sudhu UI** improve korar plan ache. Backend, API, provider logic kichui change hobe na. Part by part, protita part er jonno alada branch.

> **v2 (token-saving):** UI-5 theke prompt gulo choto kora hoyeche. Common rules, theme token ar shared widget er API ekhon ache [ui-context.md](ui-context.md) te (~70 line). Agent ekhon pura theme file, shob shared widget, overview ar ei boro doc pora bad diye sudhu oi ekta choto file pore.

---

## 0. Kivabe use korbo

1. Protita prompt er jonno **notun chat** khulo. Purono chat e continue korle shob history abar token khay.
2. Git routine diye branch banao, prompt paste koro, thinking level set koro.
3. Manual check koro, PR → `main` e merge.

### Git routine

```
git checkout main
git pull
git checkout -b ui-X-name
# ... AI kaj korbe ...
git add .
git commit -m "ui: part X - short description"
git push -u origin ui-X-name
```

### Token bachanor tips

| Tip | Keno |
|---|---|
| Ek chat = ek prompt. Kaj shesh hole chat bondho koro | Chat lomba hole protita reply te purono context abar pathano hoy |
| Thinking level **Low/Medium** rakho, High sudhu dorkar hole | High thinking onek beshi token khay |
| AI vul korle **same chat e** choto fix prompt dao (section 4); notun kore pura task diyo na | Context reuse hoy |
| Boro part (Chat, Polish) **a/b te bhag** kora ache, dui ta alada chat e chalao | Ekta chat e kom file khola hoy |
| Prompt e lekha file er bahire kichu kholte bolle na koro | Agent nijer moto sob file pore token noshto kore |
| Pura `flutter test` sudhu shesh e ekbar; majhe sudhu related test | Test output onek lomba |
| Agent pura file dump korle thamao: "Don't print code, just edit" | Output token o kharach hoy |

---

## 1. Part list

| # | Branch | Status | Thinking |
|---|---|---|---|
| UI-0 | `ui-0-design-system` | ✅ Done | |
| UI-1 | `ui-1-app-shell` | ✅ Done | |
| UI-2 | `ui-2-auth-onboarding` | ✅ Done | |
| UI-3 | `ui-3-home-dashboard` | ✅ Done | |
| UI-4 | `ui-4-medicine` | ✅ Done | |
| UI-5 | `ui-5-readings` | Next | Medium |
| UI-6a | `ui-6-chat` | | Medium |
| UI-6b | `ui-6-chat` (same branch, notun chat) | | Medium |
| UI-7 | `ui-7-family` | | Low |
| UI-8 | `ui-8-guardian-dashboard` | | Medium |
| UI-9 | `ui-9-profile-misc` | | Low |
| UI-10a | `ui-10-polish` | | Low |
| UI-10b | `ui-10-polish` (same branch, notun chat) | | Medium |
| UI-11a | `ui-11-settings` | Theme + language switch, top bar logout remove | Medium |
| UI-11b | `ui-11-settings` (same branch, notun chat) | Light mode visual fix | Medium |

> UI-0 theke UI-4 er purono lomba prompt gulo git history te ache (commit `36d13c1`).

---

## 2. Design direction

Eta ekhon [ui-context.md](ui-context.md) er "Design direction" section e ache. Change korte chaile oikhane edit koro.

---

## 3. Prompts

### UI-5: Health Readings (Medium)

```
ShebaBondhu Flutter app, UI-only redesign, part UI-5 (Readings).
First read docs/ui-context.md and follow it strictly. Open only these files:
- mobile/lib/features/readings/screens/add_reading_screen.dart
- mobile/lib/features/readings/screens/reading_history_screen.dart
- mobile/lib/features/readings/widgets/trend_chart.dart
- mobile/lib/features/readings/data/reading_utils.dart (read only, for status thresholds)

Task:
1. add_reading_screen: type selector as SegmentedButton/large chips, big numeric inputs with unit suffix, context options (if they exist) as chips, live normal/high/low hint under the value via reading_utils + appColors, sticky PrimaryButton with loading. Keep initialType behavior.
2. reading_history_screen: type filter on top, latest value as MetricTile, list grouped by date, StatusChip per row, empty/error states.
3. trend_chart: theme colors, readable Bangla axis labels, light normal-range band using existing thresholds, dark mode friendly.

Related tests: test/widget/add_reading_screen_test.dart test/widget/reading_history_screen_test.dart test/widget/health_snapshot_card_test.dart test/unit/reading_utils_test.dart
```

**Manual check:** sugar/BP add hoy, history te ase, home snapshot update hoy, chart dark mode e thik.

---

### UI-6a: Chat screen + bubble + input (Medium)

```
ShebaBondhu Flutter app, UI-only redesign, part UI-6a (Chat screen).
First read docs/ui-context.md and follow it strictly. Open only these files:
- mobile/lib/features/chat/screens/chat_screen.dart
- mobile/lib/features/chat/widgets/message_bubble.dart
- mobile/lib/features/chat/widgets/voice_input_button.dart
Do not open providers; grep for state field names if needed. Do not touch severity_banner, emergency_card or chat_sessions (next part).

Task:
1. chat_screen: auto-scroll to bottom, welcome/empty state with 3-4 tappable Bangla example prompts (tap only fills the input), "thinking" indicator using the existing loading state, small persistent "guidance, not diagnosis" disclaimer. Keep the emergency card/severity banner placement and prominence exactly as is.
2. Input bar: rounded field growing to ~4 lines, send button disabled when empty/sending, keyboard safe.
3. voice_input_button: clear listening state (color + "listening..." label), keep all logic.
4. message_bubble: user vs assistant clearly different (alignment, colorScheme colors, radius), good Bangla line height, small timestamp, selectable text.

Related tests: test/widget/chat_screen_test.dart test/widget/voice_input_chat_test.dart
```

**Manual check:** message → reply ase, auto-scroll, thinking indicator, Bangla voice input kaj kore.

---

### UI-6b: Severity, emergency, sessions (Medium)

```
ShebaBondhu Flutter app, UI-only redesign, part UI-6b (Chat safety widgets + sessions). UI-6a is already done on this branch.
First read docs/ui-context.md and follow it strictly. Open only these files:
- mobile/lib/features/chat/widgets/severity_banner.dart
- mobile/lib/features/chat/widgets/emergency_card.dart
- mobile/lib/features/chat/screens/chat_sessions_screen.dart

Safety: emergency card and severity banner must stay highly visible, never collapsed or hidden. Keep all call/location button behavior.

Task:
1. severity_banner: color by severity via appColors (info/warning/danger), icon + short title + message.
2. emergency_card: very prominent danger-container card, large call buttons, location info as now.
3. chat_sessions_screen: session cards with title/preview + relative date, empty state, themed delete confirm if it exists.

Related tests: test/widget/severity_and_location_widget_test.dart test/unit/severity_card_mapping_test.dart test/widget/chat_screen_test.dart
```

**Manual check:** emergency type message ("buke onek betha, nisshash nite parchi na") → boro emergency card, call button kaj kore; sessions list thik.

---

### UI-7: Family (Low)

```
ShebaBondhu Flutter app, UI-only redesign, part UI-7 (Family).
First read docs/ui-context.md and follow it strictly. Open only these files:
- mobile/lib/features/family/screens/family_screen.dart
- mobile/lib/features/family/screens/invite_screen.dart
- mobile/lib/features/family/screens/connect_screen.dart
- mobile/lib/features/family/widgets/guardian_card.dart

Task:
1. family_screen (keep role-aware logic): patient sees guardian cards + "Invite a guardian" CTA + one-line note on what guardians can see; guardian sees patients + "Connect with code". Empty states for both.
2. guardian_card: initials avatar, name, phone/relation if present, permission chips, danger-styled revoke with confirm dialog (keep logic).
3. invite_screen: big letter-spaced code, copy + share buttons (existing logic), expiry if present, 1-2-3 steps.
4. connect_screen: large centered code field, PrimaryButton with loading, clear success/error feedback.

Related tests: test/widget/connect_screen_test.dart test/widget/family_invite_card_test.dart test/widget/family_status_card_test.dart
```

**Manual check:** invite code copy/share, guardian connect, revoke kaj kore.

---

### UI-8: Guardian Dashboard (Medium)

```
ShebaBondhu Flutter app, UI-only redesign, part UI-8 (Guardian dashboard).
First read docs/ui-context.md and follow it strictly. Open only these files:
- mobile/lib/features/guardian_home/screens/guardian_dashboard_screen.dart
- mobile/lib/features/guardian_home/widgets/patient_medicine_status.dart
- mobile/lib/features/guardian_home/widgets/patient_readings.dart
- mobile/lib/features/guardian_home/widgets/alert_history.dart
- mobile/lib/features/home/home_screen.dart (ONLY the guardian patient-list part; grep for 'guardian' to find it)
Do not add doctor list or report sharing.

Task:
1. Guardian patient list: AppCard per patient with initials, name, overall medicine StatusChip (green/amber/red from existing status logic), last update, tap opens dashboard. Empty state with "Connect with code".
2. Dashboard header card: name, overall status, prominent existing WhatsApp Call button. Sections with SectionHeader.
3. patient_medicine_status: summary + dose list with time + StatusChip.
4. patient_readings: MetricTile for sugar/BP, existing trend restyled.
5. alert_history: timeline list, icon/color by severity, relative time, empty state.
Keep pull-to-refresh and push refresh; per-section loading/error.

Related tests: test/widget/guardian_dashboard_test.dart test/unit/guardian_status_chip_test.dart test/widget/push_routing_widget_test.dart
```

**Manual check:** guardian list status color, dashboard data, Call → WhatsApp, push tap → dashboard.

---

### UI-9: Profile + Misc (Low)

```
ShebaBondhu Flutter app, UI-only redesign, part UI-9 (Profile + misc).
First read docs/ui-context.md and follow it strictly. Open only these files:
- mobile/lib/features/profile/screens/profile_screen.dart
- mobile/lib/shared/widgets/coming_soon_screen.dart

Task:
1. profile_screen: header (large initials avatar, name, role badge, email); settings-style grouped sections in cards (Health profile, Language, Account); existing edit flow restyled; danger-styled logout with confirm dialog (keep logic).
2. coming_soon_screen: match EmptyStateView style (icon, title, short description), use tokens instead of hard-coded sizes.

Related tests: test/widget/profile_screen_test.dart
```

**Manual check:** profile edit save, language change, logout confirm, Doctor tab coming soon.

---

### UI-10a: Hard-coded values scan (Low)

```
ShebaBondhu Flutter app, UI-only redesign, part UI-10a (cleanup). All screens are already redesigned.
First read docs/ui-context.md and follow it strictly. Do NOT read whole folders. Use search first, then open only flagged files:
In mobile/lib/features and mobile/lib/shared run (PowerShell):
  Select-String -Path (Get-ChildItem -Recurse -Filter *.dart).FullName -Pattern "Colors\.|Color\(0x|fontSize:|EdgeInsets\.(all|symmetric|only)\(\d" | Select-Object Path, LineNumber, Line
  Select-String -Path (Get-ChildItem -Recurse -Filter *.dart).FullName -Pattern "Text\(\s*'" | Select-Object Path, LineNumber, Line

Task:
1. Replace hard-coded colors/font sizes/paddings with tokens (Colors.transparent/white on colored backgrounds can stay if intentional; list them).
2. Move hard-coded user-visible strings to both .arb files.
3. Remove unused imports/widgets in changed files.

Verify: flutter gen-l10n, flutter analyze lib, then full flutter test once (pipe through Select-Object -Last 15).
```

---

### UI-10b: Accessibility + overflow + dark mode (Medium)

```
ShebaBondhu Flutter app, UI-only redesign, part UI-10b (accessibility audit). UI-10a is done on this branch.
First read docs/ui-context.md and follow it strictly. Use search first, open only flagged files:
- IconButton without tooltip:  Select-String ... -Pattern "IconButton\(" then check for tooltip
- Rows with Text that may overflow in Bangla: Select-String ... -Pattern "Row\(" in screens/widgets, check Text children lack Expanded/Flexible/overflow

Task:
1. Add tooltip/Semantics to icon-only buttons.
2. Fix Bangla / text-scale 1.3 overflow risks (Expanded/Flexible/ellipsis/Wrap).
3. Check touch targets >= 48dp on custom tappables (InkWell/GestureDetector).
4. Make loading/empty/error states use shared state_views where a screen still uses its own.
5. End with a short audit report (fixed / still inconsistent / later), max 10 lines.

Verify: flutter analyze lib, then full flutter test once (pipe through Select-Object -Last 15).
```

**Manual check:** phone font size boro kore + dark mode e shob screen, Bangla + English full flow.

---

### UI-11a: Theme + Language settings, logout remove (Medium)

> Keno light mode dekhay na: `main.dart` e `themeMode: ThemeMode.system`, tai phone dark mode e thakle app o dark. Light theme already ache, sudhu user er choice deyar option nai.
> Language ekhon profile er `language` field theke ase (backend e save hoy), kintu change korte hole pura edit form khulte hoy.
> Theme choice save korte `shared_preferences` package lagbe (ei prompt e allow kora ache).

```
ShebaBondhu Flutter app, part UI-11a (Settings: theme mode + quick language switch + remove top-bar logout).
First read docs/ui-context.md and follow it, with these EXCEPTIONS for this part only:
- You MAY add the package `shared_preferences` and create a small theme-mode provider.
- You MAY remove the logout IconButton (Key 'home_appbar_sign_out_button') from the home top bar.
Open only these files:
- mobile/lib/main.dart
- mobile/lib/features/home/home_screen.dart (only the AppTopBar actions around the signOut IconButton)
- mobile/lib/features/profile/screens/profile_screen.dart
- mobile/lib/features/profile/providers/profile_provider.dart (read only)

Task:
1. Theme mode:
   - Create mobile/lib/core/theme/theme_mode_provider.dart: a Riverpod Notifier holding ThemeMode (system/light/dark), loaded from shared_preferences key 'theme_mode' at startup (default system), with setThemeMode() that saves it.
   - main.dart: use themeMode from this provider instead of ThemeMode.system. Load the saved value before runApp (or handle async init so there is no dark/light flash).
2. Profile screen: add an "Appearance" section (view mode, not inside the edit form) with a SegmentedButton: System / Light / Dark. Changes apply instantly. Keys: 'profile_theme_system', 'profile_theme_light', 'profile_theme_dark'.
3. Quick language switch: in the Language section of the profile view mode, replace the read-only text with a SegmentedButton বাংলা / English (Keys 'profile_lang_bn', 'profile_lang_en'). On change, call the SAME update path the edit form already uses (profileProvider updateProfile with {'language': code}) and refresh the session exactly like the edit form does, so main.dart locale updates instantly and the choice is saved to the backend. Show a small loading state while saving and a snackbar on error (revert selection on error). Keep the edit form's language dropdown working.
4. Home top bar: remove the logout IconButton (both patient and guardian views if both have it). Logout stays only in the Profile screen (existing danger button with confirm). Do not touch logout buttons on login/verify/consent/register screens.
5. New strings (Appearance, System, Light, Dark, etc.) in both .arb files.

Related tests: test/widget/profile_screen_test.dart test/widget/app_shell_test.dart test/widget/bottom_navigation_test.dart
Add one small widget test in test/widget/profile_screen_test.dart that tapping 'profile_theme_dark' changes the provider value.
```

**Manual check:**
- Profile → Appearance → Light: shob screen light hoy; app bondho kore abar khulle Light e thake.
- Profile → Language → English/বাংলা: shathe shathe pura app er language bodlay, app restart er poro thake.
- Home top bar e logout icon nai; Profile e logout kaj kore.

---

### UI-11b: Light mode visual fix (Medium)

> Shob screen ekhon porjonto sudhu dark mode e test kora hoyeche, tai light mode e kichu jaygay text/color bhalo nao dekhate pare. Ei part e segulo thik kora hobe.

```
ShebaBondhu Flutter app, part UI-11b (light mode audit). UI-11a (theme switch) is done on this branch. Until now the UI was only checked in dark mode.
First read docs/ui-context.md and follow it strictly. Do NOT read whole folders. Search first, open only flagged files:
In mobile/lib run (PowerShell):
  Select-String -Path (Get-ChildItem -Recurse -Filter *.dart).FullName -Pattern "Colors\.(white|black|grey)|Color\(0x|withOpacity|withValues\(alpha|Brightness\.dark|isDark" | Select-Object Path, LineNumber, Line
Also open mobile/lib/core/theme/app_theme.dart ONLY the AppColors.light values and the light branch of _buildTheme.

Task:
1. Fix colors that only work on dark backgrounds (white text/icons on surface, dark-only overlays, low-contrast greys) by using colorScheme / appColors tokens so they work in both modes.
2. Check AppColors.light: success/warning/danger/info and their containers must have good contrast (text on container readable, amber warning not washed out).
3. Light theme polish: scaffold/surface vs card should be distinguishable (use surfaceContainerLow/Lowest or a subtle border), NavigationBar and AppTopBar readable, charts (adherence_chart, trend_chart) grid/labels visible on light background.
4. Do not change dark mode appearance except where a shared token fix is needed.
5. End with a list of fixed spots (file:line, one line each), max 15 lines.

Verify: flutter analyze lib, then full flutter test once (pipe through Select-Object -Last 15).
```

**Manual check:** Light mode e Home, Medicine, Readings (chart), Chat (emergency card), Family, Guardian dashboard, Profile ekbar kore dekho; kothao shada-te-shada ba ojhapsha lekha nai.

---

## 4. Fix prompt (same chat e, AI rule bhangle)

```
Stop. Check `git diff main --stat` and fix against docs/ui-context.md rules: revert any logic/provider/routing/backend change, restore removed Keys, move hard-coded strings to both .arb files. Then run only the related tests. Don't print code.
```

## 5. Review prompt (merge er age, notun chat, Low thinking)

```
ShebaBondhu Flutter app. Branch [BRANCH] should be a UI-only change per docs/ui-context.md.
Run `git diff main --stat`, then `git diff main -- mobile/lib` (skip .arb and generated l10n files). Check: only presentation changes, no Key removed, no hard-coded strings/colors, emergency UI still prominent (if chat). Don't run tests, don't edit. Reply with max 10 bullet problems (file:line + fix) and verdict MERGE or FIX FIRST.
```
