import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/data/guardian_repository.dart';

// --- Patient Guardians List Provider ---

class GuardianListNotifier extends AsyncNotifier<List<GuardianLinkItemModel>> {
  GuardianRepository get _repo => ref.read(guardianRepositoryProvider);

  @override
  FutureOr<List<GuardianLinkItemModel>> build() {
    return _fetchGuardians();
  }

  Future<List<GuardianLinkItemModel>> _fetchGuardians() async {
    return await _repo.getMyGuardians();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetchGuardians());
  }

  Future<void> accept(String linkId) async {
    await _repo.updateLinkStatus(linkId: linkId, action: 'accept');
    await refresh();
  }

  Future<void> decline(String linkId) async {
    await _repo.updateLinkStatus(linkId: linkId, action: 'decline');
    await refresh();
  }

  Future<void> revoke(String linkId) async {
    await _repo.revokeLink(linkId);
    await refresh();
  }
}

final guardianListProvider =
    AsyncNotifierProvider<GuardianListNotifier, List<GuardianLinkItemModel>>(
  () => GuardianListNotifier(),
  retry: (retryCount, error) => null,
);

// --- Guardian Patients List Provider ---

class PatientListNotifier extends AsyncNotifier<List<GuardianLinkItemModel>> {
  GuardianRepository get _repo => ref.read(guardianRepositoryProvider);

  @override
  FutureOr<List<GuardianLinkItemModel>> build() {
    return _fetchPatients();
  }

  Future<List<GuardianLinkItemModel>> _fetchPatients() async {
    return await _repo.getMyPatients();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetchPatients());
  }

  Future<void> revoke(String linkId) async {
    await _repo.revokeLink(linkId);
    await refresh();
  }
}

final patientListProvider =
    AsyncNotifierProvider<PatientListNotifier, List<GuardianLinkItemModel>>(
  () => PatientListNotifier(),
  retry: (retryCount, error) => null,
);

// --- Invite Code Provider (Patient) ---

class InviteCodeState {
  final bool isLoading;
  final InviteCodeModel? inviteCode;
  final String? errorMessage;

  const InviteCodeState({
    this.isLoading = false,
    this.inviteCode,
    this.errorMessage,
  });

  InviteCodeState copyWith({
    bool? isLoading,
    InviteCodeModel? inviteCode,
    String? errorMessage,
  }) {
    return InviteCodeState(
      isLoading: isLoading ?? this.isLoading,
      inviteCode: inviteCode ?? this.inviteCode,
      errorMessage: errorMessage,
    );
  }
}

class InviteCodeNotifier extends Notifier<InviteCodeState> {
  GuardianRepository get _repo => ref.read(guardianRepositoryProvider);

  @override
  InviteCodeState build() {
    return const InviteCodeState();
  }

  Future<InviteCodeModel?> generateCode() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final code = await _repo.generateInviteCode();
      state = InviteCodeState(isLoading: false, inviteCode: code);
      return code;
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      rethrow;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  void clear() {
    state = const InviteCodeState();
  }
}

final inviteCodeProvider =
    NotifierProvider<InviteCodeNotifier, InviteCodeState>(() {
  return InviteCodeNotifier();
});

// --- Connect State Provider (Guardian) ---

enum ConnectStatus { initial, loading, success, error }

class ConnectState {
  final ConnectStatus status;
  final GuardianLinkResponseModel? result;
  final String? errorCode;
  final String? errorMessage;

  const ConnectState({
    this.status = ConnectStatus.initial,
    this.result,
    this.errorCode,
    this.errorMessage,
  });

  bool get isLoading => status == ConnectStatus.loading;
  bool get isSuccess => status == ConnectStatus.success;
  bool get isError => status == ConnectStatus.error;
}

class ConnectNotifier extends Notifier<ConnectState> {
  GuardianRepository get _repo => ref.read(guardianRepositoryProvider);

  @override
  ConnectState build() {
    return const ConnectState();
  }

  void reset() {
    state = const ConnectState();
  }

  Future<GuardianLinkResponseModel?> connect(String code) async {
    state = const ConnectState(status: ConnectStatus.loading);
    try {
      final result = await _repo.connectWithCode(code);
      state = ConnectState(
        status: ConnectStatus.success,
        result: result,
      );
      // Refresh guardian's patients list
      ref.read(patientListProvider.notifier).refresh();
      return result;
    } on ApiException catch (e) {
      state = ConnectState(
        status: ConnectStatus.error,
        errorCode: e.code,
        errorMessage: e.message,
      );
      rethrow;
    } catch (e) {
      state = ConnectState(
        status: ConnectStatus.error,
        errorMessage: e.toString(),
      );
      rethrow;
    }
  }
}

final connectProvider =
    NotifierProvider<ConnectNotifier, ConnectState>(() {
  return ConnectNotifier();
});

