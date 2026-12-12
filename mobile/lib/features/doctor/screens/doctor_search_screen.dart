import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/providers/doctor_provider.dart';
import 'package:sheba_bondhu/features/doctor/screens/doctor_profile_screen.dart';
import 'package:sheba_bondhu/features/doctor/widgets/doctor_card.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class DoctorSearchScreen extends ConsumerStatefulWidget {
  final bool readOnly;
  final bool embedded;

  const DoctorSearchScreen({
    super.key,
    this.readOnly = false,
    this.embedded = false,
  });

  @override
  ConsumerState<DoctorSearchScreen> createState() => _DoctorSearchScreenState();
}

class _DoctorSearchScreenState extends ConsumerState<DoctorSearchScreen> {
  final _nameController = TextEditingController();
  final _areaController = TextEditingController();

  String? _selectedSpecialty;
  String? _selectedCity;
  int _dropdownResetToken = 0;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onTextChanged);
    _areaController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _nameController.removeListener(_onTextChanged);
    _areaController.removeListener(_onTextChanged);
    _nameController.dispose();
    _areaController.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  bool get _hasAnyInput =>
      _nameController.text.trim().isNotEmpty ||
      _areaController.text.trim().isNotEmpty ||
      _selectedSpecialty != null ||
      _selectedCity != null;

  DoctorSearchFilters _buildFilters() {
    final name = _nameController.text.trim();
    final area = _areaController.text.trim();
    return DoctorSearchFilters(
      name: name.isEmpty ? null : name,
      specialty: _selectedSpecialty,
      city: _selectedCity,
      area: area.isEmpty ? null : area,
    );
  }

  Future<void> _submitSearch() async {
    FocusScope.of(context).unfocus();
    await ref
        .read(doctorSearchProvider(widget.readOnly).notifier)
        .applyFilters(_buildFilters());
  }

  Future<void> _clearFilters() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _nameController.clear();
      _areaController.clear();
      _selectedSpecialty = null;
      _selectedCity = null;
      _dropdownResetToken++;
    });
    await ref
        .read(doctorSearchProvider(widget.readOnly).notifier)
        .clearFilters();
  }

  void _openDoctorProfile(PublicDoctorModel doctor) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      final path = widget.readOnly
          ? '/guardian/doctors/${doctor.id}'
          : '/doctors/${doctor.id}';
      router.push(path, extra: doctor);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DoctorProfileScreen(
            doctorId: doctor.id,
            readOnly: widget.readOnly,
            initialDoctor: doctor,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final specialties =
        ref.watch(specialtiesProvider).value ?? kFallbackSpecialties;
    final divisions =
        ref.watch(bdDivisionsProvider).value ?? kFallbackBdDivisions;
    final cities = flattenBdCities(divisions);

    final searchAsync = ref.watch(doctorSearchProvider(widget.readOnly));

    final bodyContent = SafeArea(
      child: RefreshIndicator(
        key: const Key('doctor_search_refresh_indicator'),
        onRefresh: () => ref
            .read(doctorSearchProvider(widget.readOnly).notifier)
            .refresh(),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
              // Search Filter Card
              AppCard(
                key: const Key('doctor_search_form_card'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const Key('doctor_search_name_field'),
                      controller: _nameController,
                      textInputAction: TextInputAction.search,
                      style: theme.textTheme.bodyLarge,
                      onSubmitted: (_) => unawaited(_submitSearch()),
                      decoration: InputDecoration(
                        labelText: l10n.doctorSearchNameLabel,
                        hintText: l10n.doctorSearchNameHint,
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _nameController.text.isNotEmpty
                            ? IconButton(
                                key: const Key('doctor_search_name_clear'),
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                icon: const Icon(Icons.close_rounded),
                                tooltip: l10n.clearDate,
                                onPressed: () {
                                  _nameController.clear();
                                  unawaited(_submitSearch());
                                },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    KeyedSubtree(
                      key: ValueKey('specialty_dropdown_$_dropdownResetToken'),
                      child: DropdownButtonFormField<String?>(
                        key: const Key('doctor_search_specialty_dropdown'),
                        initialValue: _selectedSpecialty,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: l10n.specialtyLabel,
                          prefixIcon:
                              const Icon(Icons.medical_services_outlined),
                        ),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              l10n.doctorSearchAllSpecialties,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...specialties.map((item) {
                            return DropdownMenuItem<String?>(
                              value: item.id,
                              child: Text(
                                item.displayName(locale),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _selectedSpecialty = value;
                          });
                          unawaited(_submitSearch());
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    KeyedSubtree(
                      key: ValueKey('city_dropdown_$_dropdownResetToken'),
                      child: DropdownButtonFormField<String?>(
                        key: const Key('doctor_search_city_dropdown'),
                        initialValue: _selectedCity,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: l10n.cityLabel,
                          prefixIcon: const Icon(Icons.location_city_outlined),
                        ),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              l10n.doctorSearchAllCities,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...cities.map((city) {
                            final cityLabel = city.displayName(locale);
                            final divLabel = city.divisionDisplayName(locale);
                            final fullLabel = cityLabel == divLabel
                                ? cityLabel
                                : '$cityLabel ($divLabel)';
                            return DropdownMenuItem<String?>(
                              value: city.value,
                              child: Text(
                                fullLabel,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _selectedCity = value;
                          });
                          unawaited(_submitSearch());
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    TextField(
                      key: const Key('doctor_search_area_field'),
                      controller: _areaController,
                      textInputAction: TextInputAction.search,
                      style: theme.textTheme.bodyLarge,
                      onSubmitted: (_) => unawaited(_submitSearch()),
                      decoration: InputDecoration(
                        labelText: l10n.doctorSearchAreaOptionalLabel,
                        hintText: l10n.areaHint,
                        prefixIcon: const Icon(Icons.place_outlined),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    PrimaryButton(
                      buttonKey: const Key('doctor_search_submit_button'),
                      label: l10n.doctorSearchButton,
                      icon: Icons.search_rounded,
                      onPressed: () => unawaited(_submitSearch()),
                    ),
                    if (_hasAnyInput) ...[
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        height: 48,
                        child: TextButton.icon(
                          key: const Key('doctor_search_clear_button'),
                          onPressed: () => unawaited(_clearFilters()),
                          icon: const Icon(Icons.filter_alt_off_outlined),
                          label: Text(l10n.doctorSearchClearFilters),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Results Section
              searchAsync.when(
                loading: () => AppCard(
                  child: LoadingView(
                    key: const Key('doctor_search_loading'),
                    message: l10n.doctorSearchLoading,
                  ),
                ),
                error: (_, _) => AppCard(
                  child: ErrorStateView(
                    key: const Key('doctor_search_error'),
                    message: l10n.doctorSearchError,
                    retryLabel: l10n.retry,
                    retryButtonKey: const Key('doctor_search_retry_button'),
                    onRetry: () => ref
                        .read(doctorSearchProvider(widget.readOnly).notifier)
                        .refresh(),
                  ),
                ),
                data: (data) {
                  if (data.doctors.isEmpty) {
                    return AppCard(
                      child: EmptyStateView(
                        key: const Key('doctor_search_empty'),
                        icon: Icons.person_search_outlined,
                        title: l10n.doctorSearchEmptyTitle,
                        message: l10n.doctorSearchEmptyMessage,
                        actionLabel: data.filters.hasActiveFilters
                            ? l10n.doctorSearchClearFilters
                            : null,
                        actionIcon: data.filters.hasActiveFilters
                            ? Icons.filter_alt_off_outlined
                            : null,
                        actionButtonKey:
                            const Key('doctor_search_empty_clear_button'),
                        onAction: data.filters.hasActiveFilters
                            ? () => unawaited(_clearFilters())
                            : null,
                      ),
                    );
                  }

                  final countText = localizeDigits(
                    data.doctors.length.toString(),
                    locale,
                  );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.md,
                          left: AppSpacing.xs,
                        ),
                        child: Text(
                          l10n.doctorSearchResultsCount(countText),
                          key: const Key('doctor_search_results_count'),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      ...data.doctors.map(
                        (doctor) => DoctorCard(
                          doctor: doctor,
                          locale: locale,
                          specialties: specialties,
                          divisions: divisions,
                          onTap: () => _openDoctorProfile(doctor),
                        ),
                      ),
                      if (data.isLoadingMore)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                          child: Center(
                            child: CircularProgressIndicator(
                              key: Key('doctor_search_loading_more'),
                            ),
                          ),
                        )
                      else if (data.loadMoreError != null)
                        AppCard(
                          child: ErrorStateView(
                            key: const Key('doctor_search_load_more_error'),
                            message: l10n.doctorSearchLoadMoreError,
                            retryLabel: l10n.retry,
                            retryButtonKey: const Key(
                              'doctor_search_load_more_retry_button',
                            ),
                            onRetry: () => ref
                                .read(doctorSearchProvider(widget.readOnly)
                                    .notifier)
                                .loadMore(),
                          ),
                        )
                      else if (data.hasMore)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.sm),
                          child: SizedBox(
                            height: 52,
                            child: OutlinedButton.icon(
                              key: const Key('doctor_search_load_more_button'),
                              onPressed: () => ref
                                  .read(doctorSearchProvider(widget.readOnly)
                                      .notifier)
                                  .loadMore(),
                              icon: const Icon(Icons.expand_more_rounded),
                              label: Text(l10n.doctorSearchLoadMore),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      );

    if (widget.embedded) {
      return bodyContent;
    }

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.doctorSearchTitle,
        showProfileButton: !widget.readOnly,
      ),
      body: bodyContent,
    );
  }
}
