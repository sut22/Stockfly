import 'package:flutter/foundation.dart';

import '../models/app_profile.dart';
import '../services/auth_service.dart';
import '../services/profile_service.dart';

class AuthProvider extends ChangeNotifier {
  //  services
  final AuthService authService;
  final ProfileService profileService;

  //  state variables
  AppProfile? _profile;
  bool _isLoading = false;
  String? _error;

  //  CONSTRUCTOR --------
  AuthProvider ( {
    required this.authService,
    required this.profileService,
  });

  //  getters
  AppProfile? get profile => _profile ;
  bool get isLoading => _isLoading ;
  String? get error => _error ;
  bool get isAuthenticated => _profile != null ;


  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    _setLoading(true);
    _error = null;

    try {
      await authService.signIn(
        email: email,
        password: password,
      );

      final profile = await profileService.getCurrentProfile();

      if (profile == null) {
        await authService.signOut();
        _error = 'No se encontró el perfil del usuario.';
        return false;
      }

      if (profile.status != AccountStatus.active) {
        await authService.signOut();
        _error = 'La cuenta está suspendida o inactiva.';
        return false;
      }

      _profile = profile;
      return true;
    } catch (e) {
      debugPrint('ERROR LOGIN: $e');

      _error = _getErrorMessage(e);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> loadProfile() async {
    _setLoading(true);
    _error = null;

    try {
      final profile = await profileService.getCurrentProfile();

      if (profile == null) {
        _profile = null;
        return;
      }

      if (profile.status != AccountStatus.active) {
        await authService.signOut();
        _profile = null;
        _error = 'La cuenta está suspendida o inactiva.';
        return;
      }

      _profile = profile;
    } catch (e) {
      _error = _getErrorMessage(e);
      _profile = null;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> signOut() async {
    await authService.signOut();
    _profile = null;
    _error = null;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  String _getErrorMessage(Object error) {
    debugPrint('ERROR LOGIN DETALLADO: $error');

    final message = error.toString();

    if (message.contains('Invalid login credentials')) {
      return 'Correo o contraseña incorrectos.';
    }

    if (message.contains('Email not confirmed')) {
      return 'El correo electrónico todavía no está confirmado.';
    }

    return 'Error de Supabase: $message';
  }
}