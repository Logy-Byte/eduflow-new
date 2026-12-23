import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_service.dart';
import '../core/constants.dart';

class UserProfile {
  final int id;
  final String email;
  final String fullName;
  final String? phone;
  final String userType;
  final String roleKey;
  final String roleName;
  final int? campusId;
  final List<String> permissions;

  UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    this.phone,
    required this.userType,
    required this.roleKey,
    required this.roleName,
    this.campusId,
    required this.permissions,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] ?? 0,
      email: json['email'] ?? '',
      fullName: json['full_name'] ?? '',
      phone: json['phone'],
      userType: json['user_type'] ?? 'staff',
      roleKey: json['role_key'] ?? 'teacher',
      roleName: json['role_name'] ?? 'Faculty',
      campusId: json['campus_id'],
      permissions: (json['permissions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
    );
  }
}

class OrgProfile {
  final int id;
  final String name;
  final String slug;
  final String? customDomain;
  final bool dnsVerified;
  final String? dnsVerificationToken;
  final String institutionType;
  final String? boardAffiliation;
  final String currency;
  final String timezone;
  final String subscriptionStatus;
  final String planName;

  OrgProfile({
    required this.id,
    required this.name,
    required this.slug,
    this.customDomain,
    this.dnsVerified = false,
    this.dnsVerificationToken,
    required this.institutionType,
    this.boardAffiliation,
    required this.currency,
    required this.timezone,
    required this.subscriptionStatus,
    required this.planName,
  });

  factory OrgProfile.fromJson(Map<String, dynamic> json) {
    return OrgProfile(
      id: json['id'] ?? 0,
      name: json['name'] ?? '',
      slug: json['slug'] ?? '',
      customDomain: json['custom_domain'],
      dnsVerified: json['dns_verified'] == true,
      dnsVerificationToken: json['dns_verification_token'],
      institutionType: json['institution_type'] ?? 'k12_school',
      boardAffiliation: json['board_affiliation'],
      currency: json['currency'] ?? 'INR',
      timezone: json['timezone'] ?? 'Asia/Kolkata',
      subscriptionStatus: json['subscription_status'] ?? 'trial',
      planName: json['plan_name'] ?? 'Academy',
    );
  }
}

class CampusItem {
  final int id;
  final String name;
  final String? code;
  final bool isMain;

  CampusItem({
    required this.id,
    required this.name,
    this.code,
    required this.isMain,
  });

  factory CampusItem.fromJson(Map<String, dynamic> json) {
    return CampusItem(
      id: json['id'] ?? 0,
      name: json['name'] ?? '',
      code: json['code'],
      isMain: json['is_main'] ?? false,
    );
  }
}

class AuthProvider extends ChangeNotifier {
  UserProfile? _user;
  OrgProfile? _org;
  List<CampusItem> _campuses = [];
  int? _activeCampusId;
  String _slug = '';
  bool _isLoading = false;
  bool _isDarkMode = false;
  Color _accent = AppConstants.primaryIndigo;
  String? _errorMessage;
  String? _sessionNotice;
  Map<String, dynamic>? _tenantContext;

  AuthProvider() {
    ApiService().onSessionExpired = _onSessionExpired;
  }

  /// Shown on the sign-in screen after the server ended this session.
  String? get sessionNotice => _sessionNotice;
  Map<String, dynamic>? get tenantContext => _tenantContext;
  bool get isTenantScopedDomain => AppConstants.isTenantScopedDomain;
  String? get detectedTenantHost =>
      AppConstants.detectedCustomDomainFromHost ??
      (AppConstants.detectedSubdomainFromHost != null
          ? '${AppConstants.detectedSubdomainFromHost}.${AppConstants.baseDomain}'
          : null);

  void _onSessionExpired() {
    if (_sessionNotice != null) return;
    _sessionNotice = ApiService.sessionEndedMessage;
    logout();
  }

  UserProfile? get user => _user;
  OrgProfile? get org => _org;
  List<CampusItem> get campuses => _campuses;
  int? get activeCampusId => _activeCampusId;
  String get slug => _slug;
  bool get isLoading => _isLoading;
  bool get isDarkMode => _isDarkMode;
  Color get accent => _accent;
  bool get isAuthenticated => _user != null;
  String? get errorMessage => _errorMessage;

  CampusItem? get currentCampus {
    if (_campuses.isEmpty) return null;
    return _campuses.firstWhere(
      (c) => c.id == _activeCampusId,
      orElse: () => _campuses.first,
    );
  }

  /// Reloads the campus list, for example after adding a campus.
  Future<void> refreshCampuses() async {
    final campRes = await ApiService().get('/campuses');
    if (campRes is List) {
      _campuses = campRes.map((c) => CampusItem.fromJson(c)).toList();
      notifyListeners();
    }
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool('eduflow_dark_mode') ?? false;
    final savedAccent = prefs.getInt('eduflow_accent');
    if (savedAccent != null &&
        savedAccent >= 0 &&
        savedAccent <= 0xffffffff &&
        AppConstants.isValidAccent(Color(savedAccent))) {
      _accent = Color(savedAccent);
    }
    if (AppConstants.detectedCustomDomainFromHost != null) {
      _slug = '';
    } else if (AppConstants.detectedSubdomainFromHost != null) {
      _slug = AppConstants.detectedSubdomainFromHost!;
    } else {
      _slug = prefs.getString('eduflow_slug') ?? '';
    }
    final token = prefs.getString('eduflow_token');

    if (AppConstants.isTenantScopedDomain) {
      await loadTenantContext();
    }

    if (token != null && token.isNotEmpty) {
      try {
        await ApiService().init();
        if (AppConstants.detectedCustomDomainFromHost != null) {
          ApiService().setSession(slug: '');
        } else if (AppConstants.detectedSubdomainFromHost != null) {
          ApiService().setSession(slug: AppConstants.detectedSubdomainFromHost);
        }
        final res = await ApiService().get('/auth/me');
        if (res != null) {
          _user = UserProfile.fromJson(res);
          if (res['organization'] != null) {
            _org = OrgProfile.fromJson(res['organization']);
          }
          final campRes = await ApiService().get('/campuses');
          if (campRes is List) {
            _campuses = campRes.map((c) => CampusItem.fromJson(c)).toList();
            _activeCampusId = _user?.campusId ??
                (_campuses.isNotEmpty ? _campuses.first.id : null);
          }
        }
      } catch (e) {
        await logout();
      }
    }
    notifyListeners();
  }

  Future<void> loadTenantContext() async {
    try {
      final res = await ApiService().get('/auth/tenant-context');
      if (res is Map) {
        _tenantContext = Map<String, dynamic>.from(res);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> findSchools(String query) async {
    final res = await ApiService().get(
      '/auth/find-school',
      queryParams: {'q': query.trim()},
    );
    if (res is Map && res['institutions'] is List) {
      return (res['institutions'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<bool> login(String email, String password, [String? slug]) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      if (AppConstants.detectedCustomDomainFromHost != null) {
        _slug = '';
      } else if (AppConstants.detectedSubdomainFromHost != null) {
        _slug = AppConstants.detectedSubdomainFromHost!;
      } else if (slug != null && slug.isNotEmpty) {
        _slug = slug.trim().toLowerCase();
      } else {
        _slug = '';
      }

      ApiService().setSession(slug: _slug);

      final res = await ApiService().post('/auth/login', {
        'email': email,
        'password': password,
      });

      final token = res['access_token'];
      _user = UserProfile.fromJson(res['user']);
      _org = OrgProfile.fromJson(res['organization']);

      if (res['campuses'] is List) {
        _campuses = (res['campuses'] as List)
            .map((c) => CampusItem.fromJson(c))
            .toList();
      }

      _activeCampusId =
          _user?.campusId ?? (_campuses.isNotEmpty ? _campuses.first.id : null);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('eduflow_token', token);
      if (AppConstants.detectedCustomDomainFromHost == null && _org != null) {
        _slug = _org!.slug;
        await prefs.setString('eduflow_slug', _slug);
      } else {
        await prefs.remove('eduflow_slug');
      }
      if (_activeCampusId != null) {
        await prefs.setString('eduflow_campus_id', _activeCampusId.toString());
      }

      ApiService().setSession(
        token: token,
        slug: AppConstants.detectedCustomDomainFromHost != null ? '' : _slug,
        campusId: _activeCampusId?.toString(),
      );

      _sessionNotice = null;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<Map<String, dynamic>> checkSubdomain(String subdomain) async {
    final res = await ApiService().get(
      '/auth/check-subdomain',
      queryParams: {'subdomain': subdomain.trim().toLowerCase()},
    );
    return res is Map<String, dynamic>
        ? res
        : Map<String, dynamic>.from(res as Map);
  }

  Future<bool> registerSchool({
    required String schoolName,
    required String adminName,
    required String email,
    required String password,
    String? desiredSubdomain,
    String? customDomain,
    String? institutionType,
    String? phone,
    String? boardAffiliation,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final regRes = await ApiService().post('/auth/register-school', {
        'school_name': schoolName,
        'desired_subdomain': desiredSubdomain,
        if (customDomain != null && customDomain.trim().isNotEmpty)
          'custom_domain': customDomain.trim(),
        'admin_name': adminName,
        'admin_email': email,
        'admin_password': password,
        'institution_type': institutionType ?? 'k12_school',
        'phone': phone,
        if (boardAffiliation != null) 'board_affiliation': boardAffiliation,
      });

      final slug = regRes['slug'];
      return await login(email, password, slug);
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// Reloads the current organization profile (e.g. after DNS or board updates).
  Future<void> refreshOrgProfile() async {
    final res = await ApiService().get('/auth/me');
    if (res != null && res['organization'] != null) {
      _org = OrgProfile.fromJson(res['organization']);
      notifyListeners();
    }
  }

  /// Saves the institution's board / affiliation, then reloads the profile.
  Future<void> updateBoard(String board) async {
    await ApiService().put('/organization', {'board_affiliation': board});
    await refreshOrgProfile();
  }

  Future<void> switchCampus(int campusId) async {
    try {
      final res = await ApiService().post('/auth/switch-campus', {
        'campus_id': campusId,
      });
      if (res != null) {
        _activeCampusId = campusId;
        final token = res['access_token'];
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('eduflow_campus_id', campusId.toString());
        if (token != null) {
          await prefs.setString('eduflow_token', token);
          ApiService().setSession(token: token, campusId: campusId.toString());
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error switching campus: $e');
    }
  }

  Future<void> logout() async {
    _user = null;
    _org = null;
    _campuses = [];
    _activeCampusId = null;
    _slug = '';

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('eduflow_token');
    await prefs.remove('eduflow_campus_id');
    await prefs.remove('eduflow_slug');

    ApiService().clearSession();
    notifyListeners();
  }

  // Serialize device preference writes so rapid taps do not persist an old
  // value after a newer one. Apply to the live UI synchronously, before IO.
  Future<void> _appearanceWrites = Future<void>.value();

  Future<void> _persistAppearance(
      Future<bool> Function(SharedPreferences) write) {
    final next = _appearanceWrites.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await write(prefs);
    });
    // A temporary storage failure should not block the next user choice.
    _appearanceWrites = next.catchError((Object error) {
      debugPrint('Could not save local appearance preference.');
    });
    return _appearanceWrites;
  }

  void toggleDarkMode() {
    _isDarkMode = !_isDarkMode;
    final selected = _isDarkMode;
    notifyListeners();
    _persistAppearance((prefs) => prefs.setBool('eduflow_dark_mode', selected));
  }

  /// Saves any valid opaque custom or preset accent on this device only.
  Future<void> setAccent(Color color) {
    if (!AppConstants.isValidAccent(color)) return Future<void>.value();
    final selected = color.toARGB32();
    if (selected == _accent.toARGB32()) return _appearanceWrites;
    _accent = color;
    notifyListeners();
    return _persistAppearance(
        (prefs) => prefs.setInt('eduflow_accent', selected));
  }

  bool hasPermission(String perm) {
    if (_user == null) return false;
    if (_user!.roleKey == 'owner') return true;
    return _user!.permissions.contains(perm);
  }
}
