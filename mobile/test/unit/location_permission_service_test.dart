import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';

class FakeGeolocatorClient implements GeolocatorClient {
  LocationPermission permission;
  LocationPermission requestResult;
  LocationCoordinates? lastKnown;
  Duration? lastKnownDelay;
  Completer<LocationCoordinates?>? pendingLastKnownCompleter;

  int checkCalls = 0;
  int requestCalls = 0;
  int lastKnownCalls = 0;

  FakeGeolocatorClient({
    this.permission = LocationPermission.denied,
    this.requestResult = LocationPermission.whileInUse,
    this.lastKnown,
    this.lastKnownDelay,
  });

  @override
  Future<LocationPermission> checkPermission() async {
    checkCalls++;
    return permission;
  }

  @override
  Future<LocationPermission> requestPermission() async {
    requestCalls++;
    permission = requestResult;
    return requestResult;
  }

  @override
  Future<LocationCoordinates?> getLastKnownPosition() async {
    lastKnownCalls++;
    if (pendingLastKnownCompleter != null) {
      return pendingLastKnownCompleter!.future;
    }
    if (lastKnownDelay != null) {
      await Future<void>.delayed(lastKnownDelay!);
    }
    return lastKnown;
  }
}

void main() {
  group('LocationPermissionService Tests', () {
    test(
        'granted flow shows one-time explanation, requests permission once, and returns last known position',
        () async {
      final client = FakeGeolocatorClient(
        permission: LocationPermission.denied,
        requestResult: LocationPermission.whileInUse,
        lastKnown: const LocationCoordinates(lat: 23.8103, lng: 90.4125),
      );
      final service = LocationPermissionService(client: client);
      int explanationCount = 0;

      final first = await service.resolveLocationForRequest(
        onShowExplanation: () async {
          explanationCount++;
          return true;
        },
      );

      expect(explanationCount, equals(1));
      expect(client.requestCalls, equals(1));
      expect(client.lastKnownCalls, equals(1));
      expect(first?.lat, equals(23.8103));
      expect(first?.lng, equals(90.4125));
      expect(service.hasShownExplanation, isTrue);

      // Subsequent request uses already-granted permission without re-showing dialog
      final second = await service.resolveLocationForRequest(
        onShowExplanation: () async {
          explanationCount++;
          return true;
        },
      );

      expect(explanationCount, equals(1));
      expect(client.requestCalls, equals(1));
      expect(client.lastKnownCalls, equals(2));
      expect(second?.lat, equals(23.8103));
      expect(second?.lng, equals(90.4125));
    });

    test(
        'Not now dismisses explanation without requesting OS permission and never re-prompts',
        () async {
      final client = FakeGeolocatorClient(
        permission: LocationPermission.denied,
        requestResult: LocationPermission.whileInUse,
        lastKnown: const LocationCoordinates(lat: 23.8103, lng: 90.4125),
      );
      final service = LocationPermissionService(client: client);
      int explanationCount = 0;

      final first = await service.resolveLocationForRequest(
        onShowExplanation: () async {
          explanationCount++;
          return false; // User tapped "Not now"
        },
      );

      expect(first, isNull);
      expect(explanationCount, equals(1));
      expect(client.requestCalls, equals(0));
      expect(client.lastKnownCalls, equals(0));

      final second = await service.resolveLocationForRequest(
        onShowExplanation: () async {
          explanationCount++;
          return true;
        },
      );

      expect(second, isNull);
      expect(explanationCount, equals(1));
      expect(client.requestCalls, equals(0));
      expect(client.lastKnownCalls, equals(0));
    });

    test('denied permission never sends location or calls getLastKnownPosition',
        () async {
      final client = FakeGeolocatorClient(
        permission: LocationPermission.denied,
        requestResult: LocationPermission.denied,
        lastKnown: const LocationCoordinates(lat: 23.8103, lng: 90.4125),
      );
      final service = LocationPermissionService(client: client);

      final result = await service.resolveLocationForRequest(
        onShowExplanation: () async => true,
      );

      expect(result, isNull);
      expect(client.requestCalls, equals(1));
      expect(client.lastKnownCalls, equals(0));

      // Also verify deniedForever never calls getLastKnownPosition or explanation
      final foreverClient = FakeGeolocatorClient(
        permission: LocationPermission.deniedForever,
        lastKnown: const LocationCoordinates(lat: 23.8103, lng: 90.4125),
      );
      final foreverService = LocationPermissionService(client: foreverClient);
      bool explanationShown = false;

      final foreverRes = await foreverService.resolveLocationForRequest(
        onShowExplanation: () async {
          explanationShown = true;
          return true;
        },
      );

      expect(foreverRes, isNull);
      expect(explanationShown, isFalse);
      expect(foreverClient.requestCalls, equals(0));
      expect(foreverClient.lastKnownCalls, equals(0));
    });

    test('default timeout is 3 seconds and slow getLastKnownPosition times out and returns null',
        () async {
      final defaultService =
          LocationPermissionService(client: FakeGeolocatorClient());
      expect(defaultService.timeout, equals(const Duration(seconds: 3)));

      final client = FakeGeolocatorClient(
        permission: LocationPermission.whileInUse,
        lastKnown: const LocationCoordinates(lat: 23.8103, lng: 90.4125),
        lastKnownDelay: const Duration(milliseconds: 250),
      );
      final service = LocationPermissionService(
        client: client,
        timeout: const Duration(milliseconds: 50),
      );

      final resolved = await service.resolveLocationForRequest();

      expect(resolved, isNull);
      expect(client.lastKnownCalls, equals(1));

      // Also exercise the un-overridden default 3-second timeout directly.
      final realTimeoutClient = FakeGeolocatorClient(
        permission: LocationPermission.whileInUse,
        lastKnown: const LocationCoordinates(lat: 23.8103, lng: 90.4125),
        lastKnownDelay: const Duration(milliseconds: 3200),
      );
      final realTimeoutService =
          LocationPermissionService(client: realTimeoutClient);
      final realTimeoutResolved =
          await realTimeoutService.resolveLocationForRequest();
      expect(realTimeoutResolved, isNull);
      expect(realTimeoutClient.lastKnownCalls, equals(1));
    });
  });
}
