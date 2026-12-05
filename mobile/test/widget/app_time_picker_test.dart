import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';

void main() {
  testWidgets(
      'showAppTimePicker shows AM/PM selector even when alwaysUse24HourFormat is true (en)',
      (WidgetTester tester) async {
    TimeOfDay? pickedResult;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        builder: (context, child) {
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          );
        },
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () async {
                  pickedResult = await showAppTimePicker(
                    context: context,
                    initialTime: const TimeOfDay(hour: 13, minute: 5),
                  );
                },
                child: const Text('Pick time'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pick time'));
    await tester.pumpAndSettle();

    // 12-hour picker displays AM and PM toggle buttons and 12-hour hour "1" (not "13").
    expect(find.text('AM'), findsOneWidget);
    expect(find.text('PM'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    expect(find.text('05'), findsOneWidget);
    expect(find.text('13'), findsNothing);

    // Switch period to AM and confirm -> returns 1:05 AM (hour: 1, minute: 5)
    await tester.tap(find.text('AM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(pickedResult, const TimeOfDay(hour: 1, minute: 5));
  });

  testWidgets(
      'showAppTimePicker forces 12-hour mode with AM/PM selector in Bangla when alwaysUse24HourFormat is true (bn)',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('bn'),
        builder: (context, child) {
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          );
        },
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () async {
                  await showAppTimePicker(
                    context: context,
                    initialTime: const TimeOfDay(hour: 13, minute: 5),
                  );
                },
                child: const Text('Pick time'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pick time'));
    await tester.pumpAndSettle();

    final l10nBn = MaterialLocalizations.of(
      tester.element(find.byType(TimePickerDialog)),
    );
    expect(find.text(l10nBn.anteMeridiemAbbreviation), findsOneWidget);
    expect(find.text(l10nBn.postMeridiemAbbreviation), findsOneWidget);
    // Should display 12-hour value (১), not 24-hour (১৩ or 13).
    expect(find.text('১৩'), findsNothing);
    expect(find.text('13'), findsNothing);
  });
}
