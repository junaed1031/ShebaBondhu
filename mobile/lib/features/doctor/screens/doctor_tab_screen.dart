import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_list_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/doctor_search_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/prescription_list_screen.dart';
import 'package:sheba_bondhu/features/pdf/widgets/doctor_summary_sheet.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';

class DoctorTabScreen extends StatefulWidget {
  final int initialTabIndex;

  const DoctorTabScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<DoctorTabScreen> createState() => _DoctorTabScreenState();
}

class _DoctorTabScreenState extends State<DoctorTabScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.doctorSearchTitle,
        showProfileButton: true,
        actions: [
          TextButton.icon(
            key: const Key('doctor_tab_summary_button'),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            ),
            onPressed: () => showDoctorSummarySheet(context),
            icon: const Icon(Icons.description_outlined, size: 20),
            label: Text(
              l10n.doctorSummaryButton,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Material(
            color: colorScheme.surface,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: colorScheme.outlineVariant),
                ),
              ),
              child: TabBar(
                key: const Key('doctor_tab_bar'),
                controller: _tabController,
                tabs: [
                  Tab(
                    key: const Key('doctor_tab_search'),
                    height: 52,
                    text: l10n.doctorTabSearch,
                  ),
                  Tab(
                    key: const Key('doctor_tab_appointments'),
                    height: 52,
                    text: l10n.doctorTabAppointments,
                  ),
                  Tab(
                    key: const Key('doctor_tab_prescriptions'),
                    height: 52,
                    text: l10n.doctorTabPrescriptions,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: switch (_tabController.index) {
              0 => const DoctorSearchScreen(readOnly: false, embedded: true),
              1 => const AppointmentListView(),
              _ => const PrescriptionListView(),
            },
          ),
        ],
      ),
    );
  }
}
