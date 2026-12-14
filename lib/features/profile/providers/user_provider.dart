import 'dart:io';

import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/providers/auth_provider.dart';

/// Profile of the signed-in user: display name and profile photo.
///
/// The account itself (email, password, session) lives in [AuthProvider];
/// this provider follows it, so the profile always shows the current user.
class UserProvider extends ChangeNotifier {
  final _logger = Logger();
  final _prefs = SharedPreferences.getInstance();
  AuthProvider? _auth;
  String? _profileImagePath;
  bool _isLoading = false;

  UserProvider() {
    _loadProfileImage();
  }

  /// Connects this provider to the account provider. Safe to call often.
  void attach(AuthProvider auth) {
    if (identical(auth, _auth)) return;
    _auth?.removeListener(_onAuthChanged);
    _auth = auth;
    auth.addListener(_onAuthChanged);
  }

  String? _lastEmail;
  void _onAuthChanged() {
    final email = _auth?.user?['email'] as String?;
    if (email != _lastEmail) {
      _lastEmail = email;
      _loadProfileImage();
    } else {
      notifyListeners();
    }
  }

  Map<String, dynamic>? get user => _auth?.user;
  String? get profileImagePath => _profileImagePath;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _auth?.isAuthenticated ?? false;

  /// Photos are kept per account, so two people on one phone don't mix them.
  String get _imageKey {
    final email = _auth?.user?['email'] as String?;
    return email == null ? 'profile_image_path' : 'profile_image_path_$email';
  }

  Future<void> _loadProfileImage() async {
    final prefs = await _prefs;
    final path = prefs.getString(_imageKey);
    _profileImagePath = path != null && File(path).existsSync() ? path : null;
    notifyListeners();
  }

  Future<void> updateProfileImage(File imageFile) async {
    try {
      _isLoading = true;
      notifyListeners();

      final appDir = await getApplicationDocumentsDirectory();
      final profileDir = Directory('${appDir.path}/profile_images');
      if (!await profileDir.exists()) {
        await profileDir.create(recursive: true);
      }

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final targetPath = '${profileDir.path}/profile_$timestamp.jpg';
      await imageFile.copy(targetPath);

      final prefs = await _prefs;
      final old = prefs.getString(_imageKey);
      await prefs.setString(_imageKey, targetPath);
      if (old != null && old != targetPath) {
        final oldFile = File(old);
        if (await oldFile.exists()) await oldFile.delete();
      }

      _profileImagePath = targetPath;
      _logger.i('Profile image updated successfully');
    } catch (e) {
      _logger.e('Failed to update profile image: $e');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateDisplayName(String name) async {
    final auth = _auth;
    if (auth == null || !auth.isAuthenticated) {
      throw Exception('Please sign in first.');
    }
    try {
      _isLoading = true;
      notifyListeners();
      await auth.updateName(name);
      _logger.i('Display name updated successfully');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Signs the current user out. The profile photo stays for next time.
  Future<void> signOut() async {
    await _auth?.signOut();
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuthChanged);
    super.dispose();
  }
}
