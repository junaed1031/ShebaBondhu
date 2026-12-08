import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/routing/main_navigation_scaffold.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/auth/screens/consent_screen.dart';
import 'package:sheba_bondhu/features/auth/screens/login_screen.dart';
import 'package:sheba_bondhu/features/auth/screens/register_step1_screen.dart';
import 'package:sheba_bondhu/features/auth/screens/register_step2_screen.dart';
import 'package:sheba_bondhu/features/auth/screens/verify_email_screen.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_screen.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_sessions_screen.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_detail_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_list_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_request_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/doctor_profile_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/doctor_search_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/doctor_tab_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/prescription_list_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/prescription_review_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_appointment_detail_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_prescription_detail_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_prescription_list_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/write_prescription_screen.dart';
import 'package:sheba_bondhu/features/family/screens/connect_screen.dart';
import 'package:sheba_bondhu/features/family/screens/family_screen.dart';
import 'package:sheba_bondhu/features/family/screens/invite_screen.dart';
import 'package:sheba_bondhu/features/guardian_home/screens/guardian_dashboard_screen.dart';
import 'package:sheba_bondhu/features/home/home_screen.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/screens/add_medicine_screen.dart';
import 'package:sheba_bondhu/features/medicine/screens/adherence_screen.dart';
import 'package:sheba_bondhu/features/medicine/screens/medicine_list_screen.dart';
import 'package:sheba_bondhu/features/profile/screens/profile_screen.dart';
import 'package:sheba_bondhu/features/readings/screens/add_reading_screen.dart';
import 'package:sheba_bondhu/features/readings/screens/reading_history_screen.dart';

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;

  RouterNotifier(this._ref) {
    _ref.listen<SessionState>(
      sessionProvider,
      (previous, next) => notifyListeners(),
    );
  }

  String? redirect(BuildContext context, GoRouterState state) {
    final session = _ref.read(sessionProvider);
    final location = state.matchedLocation;

    final isLoggingIn = location == '/login';
    final isRegistering = location == '/register';
    final isConsenting = location == '/consent';
    final isVerifyingEmail = location == '/verify-email';

    switch (session.status) {
      case SessionStatus.initial:
        return null;

      case SessionStatus.unauthenticated:
        return isLoggingIn ? null : '/login';

      case SessionStatus.unregistered:
        if (!session.isEmailVerified) {
          return isVerifyingEmail ? null : '/verify-email';
        }
        return isRegistering ? null : '/register';

      case SessionStatus.consentMissing:
        if (!session.isEmailVerified) {
          return isVerifyingEmail ? null : '/verify-email';
        }
        return isConsenting ? null : '/consent';

      case SessionStatus.authenticated:
        if (!session.isEmailVerified) {
          return isVerifyingEmail ? null : '/verify-email';
        }
        if (isConsenting) {
          return '/register-step2';
        }
        if (isLoggingIn || isRegistering || isVerifyingEmail || location == '/') {
          return '/home';
        }
        if (session.userProfile?.role == 'guardian') {
          if (location.startsWith('/chat') ||
              location.startsWith('/medicines') ||
              location.startsWith('/medicine') ||
              location.startsWith('/readings') ||
              location == '/doctor' ||
              location.startsWith('/doctors') ||
              location.startsWith('/doctor-home') ||
              location.startsWith('/appointments') ||
              location.startsWith('/prescriptions') ||
              location.startsWith('/my-profile')) {
            return '/home';
          }
        } else if (session.userProfile?.role == 'doctor') {
          if (location.startsWith('/guardian/') ||
              location.startsWith('/chat') ||
              location.startsWith('/medicines') ||
              location.startsWith('/medicine') ||
              location.startsWith('/readings') ||
              location.startsWith('/family') ||
              location == '/doctor' ||
              location.startsWith('/doctors') ||
              location.startsWith('/appointments') ||
              location.startsWith('/prescriptions')) {
            return '/home';
          }
        } else {
          if (location.startsWith('/guardian/') ||
              location.startsWith('/doctor-home') ||
              location.startsWith('/my-profile')) {
            return '/home';
          }
        }
        return null;

      case SessionStatus.loading:
        return null;

      case SessionStatus.serverError:
        // Always redirect to /login where the full-screen retry view is displayed
        return isLoggingIn ? null : '/login';
    }
  }
}

final routerNotifierProvider = Provider<RouterNotifier>((ref) {
  return RouterNotifier(ref);
});

final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(routerNotifierProvider);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/login',
    refreshListenable: notifier,
    redirect: notifier.redirect,
    routes: [
      GoRoute(
        path: '/',
        name: 'root',
        redirect: (context, state) => '/home',
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainNavigationScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                name: 'home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/chat',
                name: 'chat',
                builder: (context, state) => const ChatScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/medicines',
                name: 'medicines',
                builder: (context, state) => MedicineListScreen(
                  initialTakenDoseId:
                      state.uri.queryParameters['openTakenDoseId'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/doctor',
                name: 'doctor',
                builder: (context, state) => const DoctorTabScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/family',
                name: 'family',
                builder: (context, state) => const FamilyScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/my-profile',
                name: 'doctor-profile-tab',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/doctors/:doctorId',
        name: 'doctor-profile',
        builder: (context, state) => DoctorProfileScreen(
          doctorId: state.pathParameters['doctorId']!,
          readOnly: false,
          initialDoctor: state.extra is PublicDoctorModel
              ? state.extra as PublicDoctorModel
              : null,
        ),
      ),
      GoRoute(
        path: '/doctors/:doctorId/request',
        name: 'appointment-request',
        builder: (context, state) => AppointmentRequestScreen(
          doctorId: state.pathParameters['doctorId']!,
          initialDoctor: state.extra is PublicDoctorModel
              ? state.extra as PublicDoctorModel
              : null,
        ),
      ),
      GoRoute(
        path: '/appointments',
        name: 'appointments',
        builder: (context, state) => const AppointmentListScreen(),
      ),
      GoRoute(
        path: '/appointments/:appointmentId',
        name: 'appointment-detail',
        builder: (context, state) => AppointmentDetailScreen(
          appointmentId: state.pathParameters['appointmentId']!,
        ),
      ),
      GoRoute(
        path: '/prescriptions',
        name: 'prescriptions',
        builder: (context, state) => const PrescriptionListScreen(),
      ),
      GoRoute(
        path: '/prescriptions/:prescriptionId',
        name: 'prescription-review',
        builder: (context, state) => PrescriptionReviewScreen(
          prescriptionId: state.pathParameters['prescriptionId']!,
        ),
      ),
      GoRoute(
        path: '/doctor-home/appointments/:appointmentId',
        name: 'doctor-appointment-detail',
        builder: (context, state) => DoctorAppointmentDetailScreen(
          appointmentId: state.pathParameters['appointmentId']!,
        ),
      ),
      GoRoute(
        path: '/doctor-home/appointments/:appointmentId/prescribe',
        name: 'doctor-write-prescription',
        builder: (context, state) => WritePrescriptionScreen(
          appointmentId: state.pathParameters['appointmentId']!,
          initialAppointment: state.extra is AppointmentModel
              ? state.extra as AppointmentModel
              : null,
        ),
      ),
      GoRoute(
        path: '/doctor-home/prescriptions',
        name: 'doctor-prescriptions',
        builder: (context, state) => const DoctorPrescriptionListScreen(),
      ),
      GoRoute(
        path: '/doctor-home/prescriptions/:prescriptionId',
        name: 'doctor-prescription-detail',
        builder: (context, state) => DoctorPrescriptionDetailScreen(
          prescriptionId: state.pathParameters['prescriptionId']!,
        ),
      ),
      GoRoute(
        path: '/chat/sessions',
        name: 'chat-sessions',
        builder: (context, state) => const ChatSessionsScreen(),
      ),
      GoRoute(
        path: '/family/invite',
        name: 'family-invite',
        builder: (context, state) => const InviteScreen(),
      ),
      GoRoute(
        path: '/family/connect',
        name: 'family-connect',
        builder: (context, state) => const ConnectScreen(),
      ),
      GoRoute(
        path: '/guardian/patients/:patientId',
        name: 'guardian-patient-dashboard',
        builder: (context, state) => GuardianDashboardScreen(
          patientId: state.pathParameters['patientId']!,
          initialPatientName: state.uri.queryParameters['name'],
        ),
      ),
      GoRoute(
        path: '/guardian/doctors',
        name: 'guardian-doctors',
        builder: (context, state) => const DoctorSearchScreen(readOnly: true),
      ),
      GoRoute(
        path: '/guardian/doctors/:doctorId',
        name: 'guardian-doctor-profile',
        builder: (context, state) => DoctorProfileScreen(
          doctorId: state.pathParameters['doctorId']!,
          readOnly: true,
          initialDoctor: state.extra is PublicDoctorModel
              ? state.extra as PublicDoctorModel
              : null,
        ),
      ),
      GoRoute(
        path: '/medicine',
        redirect: (context, state) => '/medicines',
      ),
      GoRoute(
        path: '/medicine/add',
        name: 'add-medicine',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is AddMedicineRouteArgs) {
            return AddMedicineScreen(
              medicineToEdit: extra.medicineToEdit,
              prefill: extra.prefill,
              onSaved: extra.onSaved,
            );
          }
          return const AddMedicineScreen();
        },
      ),
      GoRoute(
        path: '/medicines/add',
        redirect: (context, state) => '/medicine/add',
      ),
      GoRoute(
        path: '/medicine/edit',
        name: 'edit-medicine',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is AddMedicineRouteArgs) {
            return AddMedicineScreen(
              medicineToEdit: extra.medicineToEdit,
              prefill: extra.prefill,
              onSaved: extra.onSaved,
            );
          }
          final medicine = extra as MedicineModel?;
          return AddMedicineScreen(medicineToEdit: medicine);
        },
      ),
      GoRoute(
        path: '/medicines/edit',
        redirect: (context, state) => '/medicine/edit',
      ),
      GoRoute(
        path: '/medicines/adherence',
        name: 'adherence',
        builder: (context, state) => const AdherenceScreen(),
      ),
      GoRoute(
        path: '/readings',
        name: 'readings',
        builder: (context, state) => const ReadingHistoryScreen(),
      ),
      GoRoute(
        path: '/readings/add',
        name: 'add-reading',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is AddReadingRouteArgs) {
            return AddReadingScreen(
              initialType:
                  extra.initialType ?? state.uri.queryParameters['type'],
              prefill: extra.prefill,
              onSaved: extra.onSaved,
            );
          }
          return AddReadingScreen(
            initialType: state.uri.queryParameters['type'],
          );
        },
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        name: 'register',
        builder: (context, state) => const RegisterStep1Screen(),
      ),
      GoRoute(
        path: '/register-step2',
        name: 'register-step2',
        builder: (context, state) => const RegisterStep2Screen(),
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/consent',
        name: 'consent',
        builder: (context, state) => const ConsentScreen(),
      ),
      GoRoute(
        path: '/verify-email',
        name: 'verify-email',
        builder: (context, state) => const VerifyEmailScreen(),
      ),
    ],
  );
});


// Backward compatibility accessor
GoRouter get appRouter => GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          name: 'home',
          builder: (context, state) => const HomeScreen(),
        ),
      ],
    );
