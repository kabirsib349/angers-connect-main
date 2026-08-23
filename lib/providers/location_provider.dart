import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../constants/app_constants.dart';

/// Type d'erreur de localisation pour personnaliser l'UI
enum LocationErrorType { none, serviceDisabled, permissionDenied, permissionDeniedForever, unknown }

class LocationProvider with ChangeNotifier {
  Position? _currentPosition;
  String? _error;
  bool _isLoading = false;
  LocationErrorType _errorType = LocationErrorType.none;

  // Getters
  Position? get currentPosition => _currentPosition;
  String? get error => _error;
  bool get isLoading => _isLoading;
  LocationErrorType get errorType => _errorType;

  Future<void> determinePosition() async {
    _isLoading = true;
    _error = null;
    _errorType = LocationErrorType.none;
    notifyListeners();

    try {
      if (kIsWeb) {
        // Sur le web (et notamment iOS Safari), on ne passe PAS par
        // checkPermission() / requestPermission() car ils ne déclenchent
        // pas la vraie popup du navigateur et retournent "denied" à tort.
        // On appelle directement getCurrentPosition() : c'est lui qui
        // affiche la popup "ce site veut accéder à votre localisation".
        _currentPosition = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 15),
        );
      } else {
        // Sur mobile natif (Android / iOS app), on suit le flow classique
        // avec vérification explicite des permissions.
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          _error = AppConstants.locationServiceDisabled;
          _errorType = LocationErrorType.serviceDisabled;
          return;
        }

        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
          if (permission == LocationPermission.denied) {
            _error = AppConstants.locationPermissionDenied;
            _errorType = LocationErrorType.permissionDenied;
            return;
          }
        }

        if (permission == LocationPermission.deniedForever) {
          _error = AppConstants.locationPermissionDeniedForever;
          _errorType = LocationErrorType.permissionDeniedForever;
          return;
        }

        _currentPosition = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 10),
        );
      }
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      // Safari iOS et certains navigateurs retournent cette erreur native
      // quand la localisation est bloquée au niveau du navigateur
      if (errStr.contains('user denied') || errStr.contains('permission denied') || errStr.contains('notallowed')) {
        _error = kIsWeb
            ? AppConstants.locationBrowserDenied
            : AppConstants.locationPermissionDeniedForever;
        _errorType = LocationErrorType.permissionDeniedForever;
      } else {
        _error = "${AppConstants.locationErrorPrefix}$e";
        _errorType = LocationErrorType.unknown;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Réinitialise l'erreur (utile pour relancer la demande)
  void clearError() {
    _error = null;
    _errorType = LocationErrorType.none;
    notifyListeners();
  }
}
