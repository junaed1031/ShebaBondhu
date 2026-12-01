import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/screens/login_screen.dart';
import 'package:sheba_bondhu/features/home/home_screen.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/metric_tile.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

void main() {
  Widget wrapWithTheme({
    required Widget child,
    ThemeData? theme,
    Locale locale = const Locale('bn'),
  }) {
    return ProviderScope(
      child: MaterialApp(
        theme: theme ?? AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: Scaffold(body: child),
      ),
    );
  }

  group('AppTheme Design Tokens & Component Themes', () {
    test('provides light and dark themes with NotoSansBengali and AppColors', () {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        expect(theme.useMaterial3, isTrue);
        expect(theme.textTheme.bodyLarge?.fontFamily, AppTheme.fontFamily);
        expect(theme.textTheme.bodyMedium?.fontSize, greaterThanOrEqualTo(16));
        expect(theme.textTheme.bodySmall?.fontSize, greaterThanOrEqualTo(16));
        expect(theme.textTheme.titleMedium?.fontWeight, FontWeight.w700);
        expect(theme.textTheme.metric.fontSize, 32);
        expect(theme.textTheme.metric.fontWeight, FontWeight.w700);
        expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
        expect(theme.extension<AppColors>(), isNotNull);

        final filledMinSize = theme.filledButtonTheme.style?.minimumSize
            ?.resolve(<WidgetState>{});
        expect(filledMinSize?.height, 56);

        final outlinedMinSize = theme.outlinedButtonTheme.style?.minimumSize
            ?.resolve(<WidgetState>{});
        expect(outlinedMinSize?.height, 48);

        final elevatedMinSize = theme.elevatedButtonTheme.style?.minimumSize
            ?.resolve(<WidgetState>{});
        expect(elevatedMinSize?.height, 48);

        final textMinSize = theme.textButtonTheme.style?.minimumSize
            ?.resolve(<WidgetState>{});
        expect(textMinSize?.height, 48);
      }
    });

    test('AppColors copyWith and lerp behave predictably', () {
      final copied = AppColors.light.copyWith(success: Colors.teal);
      expect(copied.success, Colors.teal);
      expect(copied.danger, AppColors.light.danger);

      final lerped = AppColors.light.lerp(AppColors.dark, 0.5);
      expect(lerped.success, isNot(AppColors.light.success));
      expect(lerped.success, isNot(AppColors.dark.success));
    });

    testWidgets('AppColors.of falls back safely when extension is omitted', (
      WidgetTester tester,
    ) async {
      late AppColors lightResolved;
      late AppColors darkResolved;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Builder(
            builder: (context) {
              lightResolved = context.appColors;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(lightResolved.success, AppColors.light.success);

      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('dark_fallback_app'),
          theme: ThemeData.dark(),
          home: Builder(
            builder: (context) {
              darkResolved = context.appColors;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(darkResolved.success, AppColors.dark.success);
    });
  });

  group('Shared Widgets', () {
    testWidgets('AppCard renders title, icon, trailing, and handles onTap', (
      WidgetTester tester,
    ) async {
      var tapped = false;

      await tester.pumpWidget(
        wrapWithTheme(
          child: AppCard(
            title: 'আজকের ওষুধ',
            icon: Icons.medication_outlined,
            trailing: const Text('৩/৫'),
            onTap: () => tapped = true,
            child: const Text('নাপা ৫০০ মিগ্রা'),
          ),
        ),
      );

      expect(find.text('আজকের ওষুধ'), findsOneWidget);
      expect(find.text('৩/৫'), findsOneWidget);
      expect(find.text('নাপা ৫০০ মিগ্রা'), findsOneWidget);

      await tester.tap(find.byType(AppCard));
      expect(tapped, isTrue);
    });

    testWidgets('SectionHeader displays localized default seeAll and triggers onAction', (
      WidgetTester tester,
    ) async {
      var actionPressed = false;

      await tester.pumpWidget(
        wrapWithTheme(
          locale: const Locale('bn'),
          child: SectionHeader(
            title: 'স্বাস্থ্য সংক্ষেপ',
            icon: Icons.monitor_heart_outlined,
            onAction: () => actionPressed = true,
          ),
        ),
      );

      expect(find.text('স্বাস্থ্য সংক্ষেপ'), findsOneWidget);
      expect(find.text('সব দেখুন'), findsOneWidget);

      await tester.tap(find.text('সব দেখুন'));
      expect(actionPressed, isTrue);

      await tester.pumpWidget(
        wrapWithTheme(
          locale: const Locale('en'),
          child: SectionHeader(
            title: 'Health Snapshot',
            onAction: () {},
          ),
        ),
      );
      expect(find.text('See all'), findsOneWidget);
    });

    testWidgets('PrimaryButton handles enabled, icon, and loading states', (
      WidgetTester tester,
    ) async {
      var tapCount = 0;

      await tester.pumpWidget(
        wrapWithTheme(
          child: PrimaryButton(
            buttonKey: const Key('test_primary_btn'),
            label: 'সংরক্ষণ করুন',
            icon: Icons.check_rounded,
            onPressed: () => tapCount++,
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('test_primary_btn')));
      expect(tapCount, 1);

      await tester.pumpWidget(
        wrapWithTheme(
          theme: AppTheme.darkTheme,
          child: PrimaryButton(
            buttonKey: const Key('test_primary_btn'),
            label: 'সংরক্ষণ করুন',
            isLoading: true,
            onPressed: () => tapCount++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byKey(const Key('test_primary_btn')));
      expect(tapCount, 1);
    });

    testWidgets('State views render LoadingView, EmptyStateView, and ErrorStateView', (
      WidgetTester tester,
    ) async {
      var emptyActionCalled = false;
      var retryCalled = false;

      await tester.pumpWidget(
        wrapWithTheme(
          child: SingleChildScrollView(
            child: Column(
              children: [
                const LoadingView(message: 'তথ্য লোড হচ্ছে...'),
                EmptyStateView(
                  icon: Icons.inbox_outlined,
                  title: 'কোনো তথ্য নেই',
                  message: 'নতুন রিডিং যোগ করুন',
                  actionLabel: 'যোগ করুন',
                  actionButtonKey: const Key('empty_action_btn'),
                  onAction: () => emptyActionCalled = true,
                ),
                ErrorStateView(
                  message: 'লোড করা যায়নি',
                  retryButtonKey: const Key('error_retry_btn'),
                  onRetry: () => retryCalled = true,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('তথ্য লোড হচ্ছে...'), findsOneWidget);
      expect(find.text('কোনো তথ্য নেই'), findsOneWidget);
      expect(find.text('লোড করা যায়নি'), findsOneWidget);
      expect(find.text('আবার চেষ্টা করুন'), findsOneWidget);

      await tester.tap(find.byKey(const Key('empty_action_btn')));
      await tester.tap(find.byKey(const Key('error_retry_btn')));
      expect(emptyActionCalled, isTrue);
      expect(retryCalled, isTrue);
    });

    testWidgets('StatusChip renders all 5 variants in light and dark mode', (
      WidgetTester tester,
    ) async {
      const widget = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusChip(
            label: 'নেওয়া হয়েছে',
            variant: StatusChipVariant.success,
            icon: Icons.check_circle_outline,
          ),
          StatusChip(
            label: 'দেরিতে',
            variant: StatusChipVariant.warning,
          ),
          StatusChip(
            label: 'বাদ পড়েছে',
            variant: StatusChipVariant.danger,
          ),
          StatusChip(
            label: 'তথ্য',
            variant: StatusChipVariant.info,
          ),
          StatusChip(
            label: 'অপেক্ষমাণ',
            variant: StatusChipVariant.neutral,
          ),
        ],
      );

      await tester.pumpWidget(wrapWithTheme(child: widget));
      expect(find.text('নেওয়া হয়েছে'), findsOneWidget);
      expect(find.text('অপেক্ষমাণ'), findsOneWidget);

      await tester.pumpWidget(
        wrapWithTheme(theme: AppTheme.darkTheme, child: widget),
      );
      expect(find.text('বাদ পড়েছে'), findsOneWidget);
      expect(find.text('তথ্য'), findsOneWidget);
    });

    testWidgets('MetricTile displays label, big value, unit, and optional tap', (
      WidgetTester tester,
    ) async {
      var tapped = false;

      await tester.pumpWidget(
        wrapWithTheme(
          theme: AppTheme.darkTheme,
          child: MetricTile(
            label: 'রক্তের সুগার',
            value: '৭.৪',
            unit: 'mmol/L',
            subtitle: 'খালি পেটে',
            statusColor: AppColors.dark.warning,
            icon: Icons.water_drop_outlined,
            onTap: () => tapped = true,
          ),
        ),
      );

      expect(find.text('রক্তের সুগার'), findsOneWidget);
      expect(find.text('৭.৪'), findsOneWidget);
      expect(find.text('mmol/L'), findsOneWidget);
      expect(find.text('খালি পেটে'), findsOneWidget);

      await tester.tap(find.byType(MetricTile));
      expect(tapped, isTrue);
    });
  });

  group('Theme Smoke Tests on Existing Screens', () {
    testWidgets('LoginScreen renders cleanly with lightTheme and darkTheme in Bangla', (
      WidgetTester tester,
    ) async {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: theme,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('bn'),
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
      }
    });

    testWidgets('HomeScreen renders cleanly with lightTheme and darkTheme in Bangla', (
      WidgetTester tester,
    ) async {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: theme,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('bn'),
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('সেবাবন্ধু'), findsOneWidget);
      }
    });
  });
}
