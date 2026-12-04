# UI Context (compact cheat sheet for AI agents)

Read THIS file instead of app_theme.dart, shared/widgets/*, repo-structure.md or the overview. Do not open those unless something here is unclear.

## Rules (UI-only redesign)
- Presentation code only. Never change providers, repositories, models, API calls, routing/redirects, notification/FCM, voice/location logic, reading_utils, or backend.
- Never remove/rename widget Keys (tests use them).
- All visible strings via AppLocalizations; add new keys to BOTH `mobile/lib/core/l10n/app_en.arb` and `app_bn.arb` (natural Bangla), then `flutter gen-l10n`.
- No hard-coded colors / font sizes / magic paddings: use the tokens below. No new packages without asking.
- Only add features that already have data/logic. Restyle, don't invent.
- Read only the files listed in the task. To learn a provider's state shape, grep for the class/field names instead of reading whole files.

## Theme tokens (`package:sheba_bondhu/core/theme/app_theme.dart`)
- `AppSpacing.xs/sm/md/lg/xl/xxl` = 4/8/12/16/24/32
- `AppRadius.chip/button/card` = 8/12/16, plus `AppRadius.chipBorder/buttonBorder/cardBorder` (BorderRadius)
- Semantic colors: `context.appColors` (or `AppColors.of(context)`) -> `success, warning, danger, info`, each with `onX`, `xContainer`, `onXContainer`. Light + dark handled.
- Big number style: `Theme.of(context).textTheme.metric` (sugar, BP, %).
- Everything else: `Theme.of(context).colorScheme` / `textTheme`. Buttons, inputs, cards, chips, snackbars, dialogs are already themed — don't restyle them per screen.

## Shared widgets (`package:sheba_bondhu/shared/widgets/<file>.dart`)
| Widget | Constructor |
|---|---|
| `AppCard` (app_card) | `child`, `padding`, `margin`, `onTap`, `title`, `icon`, `iconColor`, `trailing`, `backgroundColor`, `borderColor` |
| `AppTopBar` (app_top_bar) | `title`, `subtitle`, `actions`, `leading`, `centerTitle=false`, `showProfileButton=true`, `onProfileTap`, `profileButtonKey` |
| `SectionHeader` (section_header) | `title`, `icon`, `actionLabel`, `onAction`, `trailing`, `padding` |
| `PrimaryButton` (primary_button) | `label`, `onPressed`, `isLoading=false`, `icon`, `buttonKey`, `backgroundColor`, `foregroundColor` (full width, 56dp) |
| `LoadingView` (state_views) | `message`, `padding` |
| `EmptyStateView` (state_views) | `icon`, `title`, `message`, `actionLabel`, `onAction`, `actionIcon`, `actionButtonKey` |
| `ErrorStateView` (state_views) | `message`, `onRetry`, `title`, `retryLabel`, `icon`, `retryButtonKey` |
| `StatusChip` (status_chip) | `label`, `variant: StatusChipVariant.success/warning/danger/info/neutral`, `icon` |
| `MetricTile` (metric_tile) | `label`, `value`, `unit`, `statusColor`, `icon`, `subtitle`, `trailing`, `onTap` |

## Design direction
Bangla-first, often elderly users. Calm teal (#006A60), clean, no flashy gradients. Body >= 16sp, touch targets >= 48dp, primary action 56dp. Every data screen: loading / empty (with action) / error (with retry). Both light AND dark mode must work (user picks System/Light/Dark in Profile; never hard-code colors that only suit one mode). Icon-only buttons need `tooltip`. Logout lives only in the Profile screen, not in top bars.

## Verify (keep output short)
Run in `mobile/`:
```
flutter gen-l10n
flutter analyze <changed folders only>
flutter test <related test files only> 2>&1 | Select-Object -Last 25
```
Run the full `flutter test` only once at the very end, piped through `Select-Object -Last 15`.
If a test fails only due to text/visual change, fix the test minimally; if logic, fix the code.

## Final answer format (short)
- Changed files (one line each, no code dumps)
- Test/analyze result (pass/fail counts)
- 3-5 manual checks
- Assumptions (if any)
