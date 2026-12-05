import 'package:flutter/foundation.dart';

import '../models/app_profile.dart';
import '../services/profile_service.dart';

class UsersProvider extends ChangeNotifier {
  final ProfileService profileService;

  UsersProvider(this.profileService);

  List<AppProfile> _profiles = [];
  bool _isLoading = false;
  String? _error;

  List<AppProfile> get profiles => _profiles;

  bool get isLoading => _isLoading;

  String? get error => _error;

  Future<void> loadProfiles() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _profiles = await profileService.listProfiles();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateProfile(
      String id, {
        String? fullName,
        AppRole? role,
        AccountStatus? status,
        String? storeId,
        bool clearStore = false,
      }) async {
    _error = null;

    // Lanza la excepción para que el diálogo muestre el error concreto
    // (antes se guardaba en _error y reemplazaba toda la lista).
    await profileService.updateProfile(
      id: id,
      fullName: fullName,
      role: role,
      status: status,
      storeId: storeId,
      clearStore: clearStore,
    );

    await loadProfiles();
  }

  /// Reemplaza los tags de rol del usuario. Lanza la excepción del servidor
  /// (permisos, reglas de jerarquía) para mostrarla en el diálogo.
  Future<void> setRoles(String id, Set<AppRole> roles) async {
    await profileService.setRoles(userId: id, roles: roles);
    await loadProfiles();
  }
}