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
      }) async {
    _error = null;

    try {
      await profileService.updateProfile(
        id: id,
        fullName: fullName,
        role: role,
        status: status,
      );

      await loadProfiles();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }
}