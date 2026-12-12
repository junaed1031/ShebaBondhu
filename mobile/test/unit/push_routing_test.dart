import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:sheba_bondhu/features/medicine/notifications/push_notification_handler.dart';

class FakeLocalNotificationsPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  final List<Map<String, dynamic>> shownNotifications = [];

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
    String? payload,
  }) async {
    shownNotifications.add({
      'id': id,
      'title': title,
      'body': body,
      'details': notificationDetails,
      'payload': payload,
    });
  }
}

class FakeNotificationService extends NotificationService {
  final List<Map<String, String?>> alertNotifications = [];
  final List<Map<String, String?>> familyNotifications = [];
  final List<Map<String, String?>> medicinePrealertNotifications = [];

  @override
  Future<void> showAlertNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    alertNotifications.add({
      'title': title,
      'body': body,
      'payload': payload,
    });
  }

  @override
  Future<void> showFamilyNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    familyNotifications.add({
      'title': title,
      'body': body,
      'payload': payload,
    });
  }

  @override
  Future<void> showMedicinePrealertNotification({
    required String title,
    required String body,
    String? payload,
    String? languageCode,
    int? notificationId,
  }) async {
    medicinePrealertNotifications.add({
      'title': title,
      'body': body,
      'payload': payload,
      'languageCode': languageCode,
    });
  }
}

void main() {
  group('PushNotificationHandler Routing & Role Enforcement Tests', () {
    test('missed_dose routes to /home for guardian', () {
      final route = PushNotificationHandler.getRouteForPush(
        data: {'type': 'missed_dose', 'patient_id': 'p1'},
        userRole: 'guardian',
      );
      expect(route, equals('/home'));
    });

    test('missed_dose is ignored (returns null) for non-guardian roles', () {
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'missed_dose', 'patient_id': 'p1'},
          userRole: 'patient',
        ),
        isNull,
      );

      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'missed_dose', 'patient_id': 'p1'},
          userRole: 'doctor',
        ),
        isNull,
      );

      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'missed_dose', 'patient_id': 'p1'},
          userRole: null,
        ),
        isNull,
      );
    });

    test('dose_taken_late and dose_confirmed route to patient dashboard for guardian', () {
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_taken_late', 'patient_id': 'p1', 'dose_log_id': 'd1'},
          userRole: 'guardian',
        ),
        equals('/guardian/patients/p1'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_confirmed', 'patient_id': 'p1', 'dose_log_id': 'd1'},
          userRole: 'guardian',
        ),
        equals('/guardian/patients/p1'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_confirmed'},
          userRole: 'guardian',
        ),
        equals('/home'),
      );
    });

    test('dose_taken_late and dose_confirmed are ignored (return null) for non-guardian roles', () {
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_taken_late', 'patient_id': 'p1'},
          userRole: 'patient',
        ),
        isNull,
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_confirmed', 'patient_id': 'p1'},
          userRole: 'patient',
        ),
        isNull,
      );

      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_taken_late', 'patient_id': 'p1'},
          userRole: 'doctor',
        ),
        isNull,
      );

      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_taken_late', 'patient_id': 'p1'},
          userRole: null,
        ),
        isNull,
      );
    });

    test('dose_prealert routes to Medicine tab with dose_log_id for patient only', () {
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_prealert', 'dose_log_id': 'dose-123'},
          userRole: 'patient',
        ),
        equals('/medicines?openTakenDoseId=dose-123'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_prealert'},
          userRole: 'patient',
        ),
        equals('/medicines'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'dose_prealert', 'dose_log_id': 'dose-123'},
          userRole: 'guardian',
        ),
        isNull,
      );
    });

    test('family push types route to /family regardless of role', () {
      final routeGuardian = PushNotificationHandler.getRouteForPush(
        data: {'type': 'guardian_accepted'},
        userRole: 'guardian',
      );
      expect(routeGuardian, equals('/family'));

      final routePatient = PushNotificationHandler.getRouteForPush(
        data: {'type': 'guardian_request'},
        userRole: 'patient',
      );
      expect(routePatient, equals('/family'));
    });

    test('emergency and triage_yellow route to patient dashboard for guardian', () {
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'emergency', 'patient_id': 'p-123'},
          userRole: 'guardian',
        ),
        equals('/guardian/patients/p-123'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'triage_yellow', 'patient_id': 'p-456'},
          userRole: 'guardian',
        ),
        equals('/guardian/patients/p-456'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'emergency', 'patient_id': 'p-123'},
          userRole: 'patient',
        ),
        isNull,
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'triage_yellow', 'patient_id': 'p-456'},
          userRole: null,
        ),
        isNull,
      );
    });

    test('appointment and prescription route to right screen for patient and doctor', () {
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'appointment', 'appointment_id': 'appt-1'},
          userRole: 'patient',
        ),
        equals('/appointments/appt-1'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'appointment'},
          userRole: 'patient',
        ),
        equals('/appointments'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'prescription', 'prescription_id': 'rx-1'},
          userRole: 'patient',
        ),
        equals('/prescriptions/rx-1'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'prescription'},
          userRole: 'patient',
        ),
        equals('/prescriptions'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'appointment', 'appointment_id': 'appt-1'},
          userRole: 'doctor',
        ),
        equals('/doctor-home/appointments/appt-1'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'appointment'},
          userRole: 'doctor',
        ),
        equals('/home'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'prescription', 'prescription_id': 'rx-1'},
          userRole: 'doctor',
        ),
        equals('/doctor-home/prescriptions/rx-1'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'prescription'},
          userRole: 'doctor',
        ),
        equals('/doctor-home/prescriptions'),
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'appointment', 'appointment_id': 'appt-1'},
          userRole: 'guardian',
        ),
        isNull,
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'prescription', 'prescription_id': 'rx-1'},
          userRole: 'guardian',
        ),
        isNull,
      );
      expect(
        PushNotificationHandler.getRouteForPush(
          data: {'type': 'prescription', 'prescription_id': 'rx-1'},
          userRole: null,
        ),
        isNull,
      );
    });
  });

  group('Foreground Push Handling Tests', () {
    late FakeNotificationService fakeNotificationService;
    late PushNotificationHandler handler;

    setUp(() {
      fakeNotificationService = FakeNotificationService();
      handler = PushNotificationHandler(notificationService: fakeNotificationService);
    });

    test(
        'foreground missed_dose for guardian shows alert notification on alerts channel and triggers callbacks',
        () async {
      const message = RemoteMessage(
        data: {'type': 'missed_dose', 'patient_id': 'p1'},
        notification: RemoteNotification(
          title: 'Rahela Begum missed a dose',
          body: 'Open ShebaBondhu to see details',
        ),
      );

      String? bannerRoute;
      String? bannerTitle;
      String? bannerBody;
      bool refreshCalled = false;

      final handled = await handler.handleForegroundMessage(
        message: message,
        userRole: 'guardian',
        onShowBanner: (route, title, body) {
          bannerRoute = route;
          bannerTitle = title;
          bannerBody = body;
        },
        onRefresh: () {
          refreshCalled = true;
        },
      );

      expect(handled, isTrue);
      expect(fakeNotificationService.alertNotifications.length, equals(1));
      expect(fakeNotificationService.familyNotifications, isEmpty);

      final alert = fakeNotificationService.alertNotifications.first;
      expect(alert['title'], equals('Rahela Begum missed a dose'));
      expect(alert['body'], equals('Open ShebaBondhu to see details'));
      expect(alert['payload'], equals('missed_dose'));

      expect(bannerRoute, equals('/home'));
      expect(bannerTitle, equals('Rahela Begum missed a dose'));
      expect(bannerBody, equals('Open ShebaBondhu to see details'));
      expect(refreshCalled, isTrue);
    });

    test('foreground missed_dose for patient is ignored', () async {
      const message = RemoteMessage(
        data: {'type': 'missed_dose', 'patient_id': 'p1'},
        notification: RemoteNotification(
          title: 'Rahela Begum missed a dose',
          body: 'Open ShebaBondhu to see details',
        ),
      );

      bool bannerCalled = false;
      bool refreshCalled = false;

      final handled = await handler.handleForegroundMessage(
        message: message,
        userRole: 'patient',
        onShowBanner: (_, _, _) => bannerCalled = true,
        onRefresh: () => refreshCalled = true,
      );

      expect(handled, isFalse);
      expect(fakeNotificationService.alertNotifications, isEmpty);
      expect(fakeNotificationService.familyNotifications, isEmpty);
      expect(bannerCalled, isFalse);
      expect(refreshCalled, isFalse);
    });

    test(
        'foreground dose_taken_late and dose_confirmed for guardian show alert notification on alerts channel with patient dashboard payload',
        () async {
      const lateMessage = RemoteMessage(
        data: {'type': 'dose_taken_late', 'patient_id': 'p1'},
        notification: RemoteNotification(
          title: 'Rahela Begum took the dose late',
          body: 'Open ShebaBondhu to see details',
        ),
      );

      final handledLate = await handler.handleForegroundMessage(
        message: lateMessage,
        userRole: 'guardian',
      );

      expect(handledLate, isTrue);
      expect(fakeNotificationService.alertNotifications.length, equals(1));
      expect(fakeNotificationService.alertNotifications.first['title'],
          equals('Rahela Begum took the dose late'));
      expect(fakeNotificationService.alertNotifications.first['payload'],
          equals('/guardian/patients/p1'));

      const confirmedMessage = RemoteMessage(
        data: {'type': 'dose_confirmed', 'patient_id': 'p1'},
        notification: RemoteNotification(
          title: 'Rahela Begum had taken the dose (recorded late)',
          body: 'Open ShebaBondhu to see details',
        ),
      );

      final handledConfirmed = await handler.handleForegroundMessage(
        message: confirmedMessage,
        userRole: 'guardian',
      );

      expect(handledConfirmed, isTrue);
      expect(fakeNotificationService.alertNotifications.length, equals(2));
      expect(fakeNotificationService.alertNotifications.last['payload'],
          equals('/guardian/patients/p1'));
    });

    test('foreground dose_prealert for patient shows local notification and is ignored for guardian', () async {
      const prealertMsg = RemoteMessage(
        data: {'type': 'dose_prealert', 'dose_log_id': 'dose-99'},
        notification: RemoteNotification(
          title: 'Medicine Reminder',
          body: 'Did you take your medicine?',
        ),
      );

      String? bannerRoute;
      final handledPatient = await handler.handleForegroundMessage(
        message: prealertMsg,
        userRole: 'patient',
        onShowBanner: (route, _, _) => bannerRoute = route,
      );

      expect(handledPatient, isTrue);
      expect(fakeNotificationService.medicinePrealertNotifications.length, equals(1));
      expect(
        fakeNotificationService.medicinePrealertNotifications.first['payload'],
        equals('/medicines?openTakenDoseId=dose-99'),
      );
      expect(bannerRoute, equals('/medicines?openTakenDoseId=dose-99'));

      final handledGuardian = await handler.handleForegroundMessage(
        message: prealertMsg,
        userRole: 'guardian',
      );
      expect(handledGuardian, isFalse);
      expect(fakeNotificationService.medicinePrealertNotifications.length, equals(1));
    });

    test('foreground dose_taken_late for non-guardian is ignored', () async {
      const message = RemoteMessage(
        data: {'type': 'dose_taken_late', 'patient_id': 'p1'},
        notification: RemoteNotification(
          title: 'Rahela Begum took the dose',
          body: 'Open ShebaBondhu to see details',
        ),
      );

      final handled = await handler.handleForegroundMessage(
        message: message,
        userRole: 'doctor',
      );

      expect(handled, isFalse);
      expect(fakeNotificationService.alertNotifications, isEmpty);
    });

    test('foreground family push shows family notification', () async {
      const message = RemoteMessage(
        data: {'type': 'guardian_accepted'},
        notification: RemoteNotification(
          title: 'Family Update',
          body: 'Guardian accepted your request',
        ),
      );

      final handled = await handler.handleForegroundMessage(
        message: message,
        userRole: 'patient',
      );

      expect(handled, isTrue);
      expect(fakeNotificationService.familyNotifications.length, equals(1));
      expect(fakeNotificationService.alertNotifications, isEmpty);
      expect(fakeNotificationService.familyNotifications.first['title'],
          equals('Family Update'));
      expect(fakeNotificationService.familyNotifications.first['payload'],
          equals('family'));
    });

    test(
        'foreground emergency and triage_yellow for guardian show alert notifications on alerts channel with patient dashboard payload',
        () async {
      const emergencyMsg = RemoteMessage(
        data: {'type': 'emergency', 'patient_id': 'p-123', 'alert_id': 'a-1'},
        notification: RemoteNotification(
          title: 'Rahela Begum may need urgent help',
          body: 'Open ShebaBondhu for details',
        ),
      );

      String? bannerRoute;
      bool refreshed = false;
      final handledEmergency = await handler.handleForegroundMessage(
        message: emergencyMsg,
        userRole: 'guardian',
        onShowBanner: (route, _, _) => bannerRoute = route,
        onRefresh: () => refreshed = true,
      );

      expect(handledEmergency, isTrue);
      expect(bannerRoute, equals('/guardian/patients/p-123'));
      expect(refreshed, isTrue);
      expect(fakeNotificationService.alertNotifications.length, equals(1));
      expect(
        fakeNotificationService.alertNotifications.first['payload'],
        equals('/guardian/patients/p-123'),
      );

      const yellowMsg = RemoteMessage(
        data: {
          'type': 'triage_yellow',
          'patient_id': 'p-456',
          'alert_id': 'a-2',
        },
        notification: RemoteNotification(
          title: 'Karim Mia may need to see a doctor soon',
          body: 'Open ShebaBondhu for details',
        ),
      );

      final handledYellow = await handler.handleForegroundMessage(
        message: yellowMsg,
        userRole: 'guardian',
      );
      expect(handledYellow, isTrue);
      expect(fakeNotificationService.alertNotifications.length, equals(2));
      expect(
        fakeNotificationService.alertNotifications.last['payload'],
        equals('/guardian/patients/p-456'),
      );
    });

    test(
        'foreground appointment and prescription pushes show local notification for patient and ignore non-patient',
        () async {
      const apptMsg = RemoteMessage(
        data: {'type': 'appointment', 'appointment_id': 'appt-77'},
        notification: RemoteNotification(
          title: 'Appointment Confirmed',
          body: 'Your appointment request was confirmed.',
        ),
      );

      String? apptBannerRoute;
      bool apptRefreshed = false;
      final handledAppt = await handler.handleForegroundMessage(
        message: apptMsg,
        userRole: 'patient',
        onShowBanner: (route, _, _) => apptBannerRoute = route,
        onRefresh: () => apptRefreshed = true,
      );
      expect(handledAppt, isTrue);
      expect(apptBannerRoute, equals('/appointments/appt-77'));
      expect(apptRefreshed, isTrue);
      expect(fakeNotificationService.alertNotifications.length, equals(1));
      expect(
        fakeNotificationService.alertNotifications.first['payload'],
        equals('/appointments/appt-77'),
      );

      const rxMsg = RemoteMessage(
        data: {
          'type': 'prescription',
          'prescription_id': 'rx-88',
          'appointment_id': 'appt-77',
        },
        notification: RemoteNotification(
          title: 'New Medicine List Shared',
          body: 'Open ShebaBondhu to review and confirm.',
        ),
      );

      String? rxBannerRoute;
      final handledRx = await handler.handleForegroundMessage(
        message: rxMsg,
        userRole: 'patient',
        onShowBanner: (route, _, _) => rxBannerRoute = route,
      );
      expect(handledRx, isTrue);
      expect(rxBannerRoute, equals('/prescriptions/rx-88'));
      expect(fakeNotificationService.alertNotifications.length, equals(2));
      expect(
        fakeNotificationService.alertNotifications.last['payload'],
        equals('/prescriptions/rx-88'),
      );

      final ignoredGuardian = await handler.handleForegroundMessage(
        message: rxMsg,
        userRole: 'guardian',
      );
      expect(ignoredGuardian, isFalse);
      expect(fakeNotificationService.alertNotifications.length, equals(2));

      String? docApptRoute;
      final handledDocAppt = await handler.handleForegroundMessage(
        message: apptMsg,
        userRole: 'doctor',
        onShowBanner: (route, _, _) => docApptRoute = route,
      );
      expect(handledDocAppt, isTrue);
      expect(docApptRoute, equals('/doctor-home/appointments/appt-77'));
      expect(fakeNotificationService.alertNotifications.length, equals(3));
      expect(
        fakeNotificationService.alertNotifications.last['payload'],
        equals('/doctor-home/appointments/appt-77'),
      );

      String? docRxRoute;
      final handledDocRx = await handler.handleForegroundMessage(
        message: rxMsg,
        userRole: 'doctor',
        onShowBanner: (route, _, _) => docRxRoute = route,
      );
      expect(handledDocRx, isTrue);
      expect(docRxRoute, equals('/doctor-home/prescriptions/rx-88'));
      expect(fakeNotificationService.alertNotifications.length, equals(4));
      expect(
        fakeNotificationService.alertNotifications.last['payload'],
        equals('/doctor-home/prescriptions/rx-88'),
      );
    });
  });

  group('Background & Terminated Tap Handling Tests', () {
    late FakeNotificationService fakeNotificationService;
    late PushNotificationHandler handler;

    setUp(() {
      fakeNotificationService = FakeNotificationService();
      handler = PushNotificationHandler(notificationService: fakeNotificationService);
    });

    test('tapping missed_dose opens /home for guardian', () {
      const message = RemoteMessage(
        data: {'type': 'missed_dose', 'patient_id': 'p1'},
      );

      String? navigatedRoute;
      bool refreshed = false;

      final handled = handler.handleNotificationTap(
        message: message,
        userRole: 'guardian',
        navigate: (route) => navigatedRoute = route,
        onRefresh: () => refreshed = true,
      );

      expect(handled, isTrue);
      expect(navigatedRoute, equals('/home'));
      expect(refreshed, isTrue);
    });

    test('tapping missed_dose is ignored when not a guardian', () {
      const message = RemoteMessage(
        data: {'type': 'missed_dose', 'patient_id': 'p1'},
      );

      String? navigatedRoute;
      bool refreshed = false;

      final handled = handler.handleNotificationTap(
        message: message,
        userRole: 'patient',
        navigate: (route) => navigatedRoute = route,
        onRefresh: () => refreshed = true,
      );

      expect(handled, isFalse);
      expect(navigatedRoute, isNull);
      expect(refreshed, isFalse);
    });

    test('tapping dose_taken_late and dose_confirmed open patient dashboard for guardian', () {
      const lateMessage = RemoteMessage(
        data: {'type': 'dose_taken_late', 'patient_id': 'p1'},
      );

      String? navigatedRoute;

      final handled = handler.handleNotificationTap(
        message: lateMessage,
        userRole: 'guardian',
        navigate: (route) => navigatedRoute = route,
      );

      expect(handled, isTrue);
      expect(navigatedRoute, equals('/guardian/patients/p1'));

      const confirmedMessage = RemoteMessage(
        data: {'type': 'dose_confirmed', 'patient_id': 'p2'},
      );
      final handledConfirmed = handler.handleNotificationTap(
        message: confirmedMessage,
        userRole: 'guardian',
        navigate: (route) => navigatedRoute = route,
      );
      expect(handledConfirmed, isTrue);
      expect(navigatedRoute, equals('/guardian/patients/p2'));
    });

    test('tapping dose_taken_late is ignored when user is doctor or null', () {
      const message = RemoteMessage(
        data: {'type': 'dose_taken_late', 'patient_id': 'p1'},
      );

      String? navigatedRoute;

      final handled = handler.handleNotificationTap(
        message: message,
        userRole: null,
        navigate: (route) => navigatedRoute = route,
      );

      expect(handled, isFalse);
      expect(navigatedRoute, isNull);
    });

    test('tapping family push opens /family', () {
      const message = RemoteMessage(
        data: {'type': 'guardian_request'},
      );

      String? navigatedRoute;

      final handled = handler.handleNotificationTap(
        message: message,
        userRole: 'patient',
        navigate: (route) => navigatedRoute = route,
      );

      expect(handled, isTrue);
      expect(navigatedRoute, equals('/family'));
    });

    test('tapping appointment and prescription push opens right screen for patient', () {
      const apptMsg = RemoteMessage(
        data: {'type': 'appointment', 'appointment_id': 'appt-42'},
      );
      String? route;
      final handledAppt = handler.handleNotificationTap(
        message: apptMsg,
        userRole: 'patient',
        navigate: (r) => route = r,
      );
      expect(handledAppt, isTrue);
      expect(route, equals('/appointments/appt-42'));

      const rxMsg = RemoteMessage(
        data: {'type': 'prescription', 'prescription_id': 'rx-99'},
      );
      final handledRx = handler.handleNotificationTap(
        message: rxMsg,
        userRole: 'patient',
        navigate: (r) => route = r,
      );
      expect(handledRx, isTrue);
      expect(route, equals('/prescriptions/rx-99'));

      final handledDocAppt = handler.handleNotificationTap(
        message: apptMsg,
        userRole: 'doctor',
        navigate: (r) => route = r,
      );
      expect(handledDocAppt, isTrue);
      expect(route, equals('/doctor-home/appointments/appt-42'));

      final handledDocRx = handler.handleNotificationTap(
        message: rxMsg,
        userRole: 'doctor',
        navigate: (r) => route = r,
      );
      expect(handledDocRx, isTrue);
      expect(route, equals('/doctor-home/prescriptions/rx-99'));
    });
  });

  group('NotificationService Alerts Channel Verification Tests', () {
    test('NotificationService defines alerts channel with high importance details', () {
      expect(NotificationService.alertsChannelId, equals('alerts'));
      expect(NotificationService.alertsChannelName, equals('Alerts'));
      expect(NotificationService.alertsChannelDescription, isNotEmpty);
    });

    test('showAlertNotification shows notification with alerts channel and payload', () async {
      final fakePlugin = FakeLocalNotificationsPlugin();
      final service = NotificationService(plugin: fakePlugin);

      await service.showAlertNotification(
        title: 'Missed Dose',
        body: 'Rahela Begum missed a dose',
        payload: 'missed_dose',
      );

      expect(fakePlugin.shownNotifications.length, equals(1));
      final notif = fakePlugin.shownNotifications.first;
      expect(notif['title'], equals('Missed Dose'));
      expect(notif['body'], equals('Rahela Begum missed a dose'));
      expect(notif['payload'], equals('missed_dose'));

      final details = notif['details'] as NotificationDetails;
      expect(details.android?.channelId, equals('alerts'));
      expect(details.android?.channelName, equals('Alerts'));
      expect(details.android?.importance, equals(Importance.max));
      expect(details.android?.priority, equals(Priority.high));
    });

    test('showMedicinePrealertNotification attaches background Taken action when dose_log_id is present', () async {
      final fakePlugin = FakeLocalNotificationsPlugin();
      final service = NotificationService(plugin: fakePlugin);

      await service.showMedicinePrealertNotification(
        title: 'Medicine Reminder',
        body: 'Did you take your medicine?',
        payload: '/medicines?openTakenDoseId=20261022_0800_med-1',
        languageCode: 'en',
      );

      expect(fakePlugin.shownNotifications.length, equals(1));
      final notif = fakePlugin.shownNotifications.first;
      expect(notif['id'], equals(generatePrealertNotificationId('20261022_0800_med-1')));
      final details = notif['details'] as NotificationDetails;
      final actions = details.android?.actions;
      expect(actions, hasLength(1));
      expect(actions!.first.id, equals(NotificationService.takenActionId));
      expect(actions.first.title, equals('Taken'));
      expect(actions.first.showsUserInterface, isFalse);
      expect(actions.first.cancelNotification, isFalse);
    });

    test('showMedicinePrealertNotification attaches open-app action when dose_log_id is absent', () async {
      final fakePlugin = FakeLocalNotificationsPlugin();
      final service = NotificationService(plugin: fakePlugin);

      await service.showMedicinePrealertNotification(
        title: 'Medicine Reminder',
        body: 'Did you take your medicine?',
        payload: '/medicines',
        languageCode: 'bn',
      );

      expect(fakePlugin.shownNotifications.length, equals(1));
      final details = fakePlugin.shownNotifications.first['details'] as NotificationDetails;
      final actions = details.android?.actions;
      expect(actions, hasLength(1));
      expect(actions!.first.id, equals(NotificationService.openAppActionId));
      expect(actions.first.title, equals('খেয়েছি'));
      expect(actions.first.showsUserInterface, isTrue);
    });

    test('handleBackgroundDosePrealert displays notification only for dose_prealert', () async {
      final fakeService = FakeNotificationService();

      final ignored = await handleBackgroundDosePrealert(
        const RemoteMessage(data: {'type': 'missed_dose'}),
        notificationService: fakeService,
      );
      expect(ignored, isFalse);
      expect(fakeService.medicinePrealertNotifications, isEmpty);

      final handled = await handleBackgroundDosePrealert(
        const RemoteMessage(
          data: {'type': 'dose_prealert', 'dose_log_id': '20261022_0800_med-1'},
          notification: RemoteNotification(
            title: 'Did you take your medicine?',
            body: 'If it is not marked soon, your guardian will be told.',
          ),
        ),
        notificationService: fakeService,
      );
      expect(handled, isTrue);
      expect(fakeService.medicinePrealertNotifications.length, equals(1));
      expect(
        fakeService.medicinePrealertNotifications.first['payload'],
        equals('/medicines?openTakenDoseId=20261022_0800_med-1'),
      );
    });
  });
}
