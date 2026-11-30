import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';

class LocationCoordinates {
  final double lat;
  final double lng;

  const LocationCoordinates({
    required this.lat,
    required this.lng,
  });

  bool get isValid =>
      lat.isFinite &&
      lng.isFinite &&
      lat >= -90.0 &&
      lat <= 90.0 &&
      lng >= -180.0 &&
      lng <= 180.0;

  Map<String, double> toJson() => {
        'lat': lat,
        'lng': lng,
      };
}

abstract class GeolocatorClient {
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<LocationCoordinates?> getLastKnownPosition();
}

class DeviceGeolocatorClient implements GeolocatorClient {
  bool get _isWidgetTestBinding {
    try {
      return WidgetsBinding.instance.runtimeType
          .toString()
          .contains('TestWidgetsFlutterBinding');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<LocationPermission> checkPermission() async {
    if (_isWidgetTestBinding) {
      return LocationPermission.unableToDetermine;
    }
    try {
      return await Geolocator.checkPermission().timeout(
        const Duration(seconds: 3),
        onTimeout: () => LocationPermission.unableToDetermine,
      );
    } on MissingPluginException {
      return LocationPermission.unableToDetermine;
    } on UnimplementedError {
      return LocationPermission.unableToDetermine;
    } catch (_) {
      return LocationPermission.unableToDetermine;
    }
  }

  @override
  Future<LocationPermission> requestPermission() async {
    if (_isWidgetTestBinding) {
      return LocationPermission.unableToDetermine;
    }
    try {
      return await Geolocator.requestPermission();
    } on MissingPluginException {
      return LocationPermission.unableToDetermine;
    } on UnimplementedError {
      return LocationPermission.unableToDetermine;
    } catch (_) {
      return LocationPermission.denied;
    }
  }

  @override
  Future<LocationCoordinates?> getLastKnownPosition() async {
    if (_isWidgetTestBinding) {
      return null;
    }
    try {
      final pos = await Geolocator.getLastKnownPosition();
      if (pos == null) return null;
      final coords = LocationCoordinates(
        lat: pos.latitude,
        lng: pos.longitude,
      );
      return coords.isValid ? coords : null;
    } on MissingPluginException {
      return null;
    } on UnimplementedError {
      return null;
    } catch (_) {
      return null;
    }
  }
}

class LocationPermissionService {
  final GeolocatorClient client;
  final Duration timeout;

  bool _hasShownExplanation = false;
  LocationCoordinates? _lastKnownCoordinates;

  LocationPermissionService({
    required this.client,
    this.timeout = const Duration(seconds: 3),
  });

  bool get hasShownExplanation => _hasShownExplanation;

  bool _isGranted(LocationPermission permission) {
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  Future<LocationCoordinates?> _getLastKnownWithTimeout() async {
    try {
      final coords = await client.getLastKnownPosition().timeout(
            timeout,
            onTimeout: () => null,
          );
      if (coords != null && coords.isValid) {
        _lastKnownCoordinates = coords;
        return coords;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Resolves the last known location for an outgoing chat/reading request.
  ///
  /// Shows [onShowExplanation] at most once when permission is [LocationPermission.denied].
  /// Returns `null` without blocking when permission is denied, dismissed, or times out.
  Future<LocationCoordinates?> resolveLocationForRequest({
    Future<bool> Function()? onShowExplanation,
  }) async {
    LocationPermission permission;
    try {
      permission = await client.checkPermission();
    } catch (_) {
      return null;
    }

    if (_isGranted(permission)) {
      return _getLastKnownWithTimeout();
    }

    if (permission == LocationPermission.deniedForever ||
        permission == LocationPermission.unableToDetermine) {
      _lastKnownCoordinates = null;
      return null;
    }

    // LocationPermission.denied
    if (_hasShownExplanation || onShowExplanation == null) {
      _lastKnownCoordinates = null;
      return null;
    }

    _hasShownExplanation = true;
    bool proceed = false;
    try {
      proceed = await onShowExplanation();
    } catch (_) {
      proceed = false;
    }

    if (!proceed) {
      _lastKnownCoordinates = null;
      return null;
    }

    LocationPermission requested;
    try {
      requested = await client.requestPermission();
    } catch (_) {
      requested = LocationPermission.denied;
    }

    if (_isGranted(requested)) {
      return _getLastKnownWithTimeout();
    }

    _lastKnownCoordinates = null;
    return null;
  }

  /// Returns last known coordinates only if location permission is already granted.
  /// Never triggers a dialog or permission prompt.
  Future<LocationCoordinates?> resolveIfAlreadyGranted() async {
    LocationPermission permission;
    try {
      permission = await client.checkPermission();
    } catch (_) {
      return null;
    }

    if (!_isGranted(permission)) {
      return null;
    }

    final coords = await _getLastKnownWithTimeout();
    return coords ?? _lastKnownCoordinates;
  }
}

final geolocatorClientProvider = Provider<GeolocatorClient>((ref) {
  return DeviceGeolocatorClient();
});

final locationPermissionServiceProvider =
    Provider<LocationPermissionService>((ref) {
  final client = ref.watch(geolocatorClientProvider);
  return LocationPermissionService(client: client);
});

Future<bool> showLocationExplanationDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final theme = Theme.of(context);

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) {
      return AlertDialog(
        key: const Key('location_explanation_dialog'),
        icon: Icon(
          Icons.location_on_outlined,
          size: 34,
          color: theme.colorScheme.primary,
        ),
        title: Text(
          l10n?.locationExplanationTitle ?? 'Location for Emergencies',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          l10n?.locationExplanationBody ??
              'ShebaBondhu requests location access to share your location with your guardian in an emergency.',
          style: const TextStyle(
            fontSize: 17,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            key: const Key('location_not_now_button'),
            style: TextButton.styleFrom(
              minimumSize: const Size(88, 48),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n?.notNow ?? 'Not now'),
          ),
          FilledButton(
            key: const Key('location_allow_button'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(104, 48),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n?.allowLocation ?? 'Continue'),
          ),
        ],
      );
    },
  );

  return result ?? false;
}
