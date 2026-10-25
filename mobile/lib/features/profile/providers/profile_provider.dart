import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/profile/data/profile_repository.dart';

class ProfileNotifier extends AsyncNotifier<UserModel?> {
  @override
  FutureOr<UserModel?> build() {
    return ref.watch(sessionProvider).userProfile;
  }

  Future<UserModel> updateProfile(Map<String, dynamic> data) async {
    state = const AsyncValue.loading();
    try {
      final repo = ref.read(profileRepositoryProvider);
      final updated = await repo.updateProfile(data);
      ref.read(sessionProvider.notifier).updateUserProfile(updated);
      state = AsyncValue.data(updated);
      return updated;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }
}

final profileNotifierProvider =
    AsyncNotifierProvider<ProfileNotifier, UserModel?>(() {
  return ProfileNotifier();
});
