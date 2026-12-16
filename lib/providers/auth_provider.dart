import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/errors/app_exceptions.dart';
import '../core/errors/ui_state.dart';
import '../models/child_model.dart';
import '../models/user_model.dart';
import '../repositories/user_repository.dart';
import '../services/auth_service.dart';
import '../services/local_storage_service.dart';
import '../services/sample_data_service.dart';

/// State management controller for authentication, user profiles, and linked child sessions.
class AuthProvider extends ChangeNotifier {
  final AuthenticationService _authService;
  final UserRepository _userRepository;
  StreamSubscription<User?>? _authSubscription;
  bool _isDisposed = false;

  AuthProvider({
    AuthenticationService? authService,
    UserRepository? userRepository,
  })  : _authService = authService ?? AuthenticationService(),
        _userRepository = userRepository ?? BaseUserRepository() {
    _initAuthListener();
  }

  UiState<UserModel> _uiState = const UiState.initial();
  UserModel? _currentUser;
  List<ChildModel> _linkedChildren = const [];
  ChildModel? _selectedChild;
  bool _isLocalSession = false;
  bool _isLoadingChildren = false;

  final Map<String, String> _localCredentials = {
    'educator@example.com': 'password123',
    'educator@school.edu': 'password123',
  };
  final Map<String, UserModel> _localRegisteredUsers = {};

  UiState<UserModel> get uiState => _uiState;
  UserModel? get currentUser => _currentUser;
  List<ChildModel> get linkedChildren => _linkedChildren;
  ChildModel? get selectedChild => _selectedChild;
  bool get isLoadingChildren => _isLoadingChildren;

  /// Whether an active authenticated user session is established.
  bool get isAuthenticated => _authService.isAuthenticated || _currentUser != null;

  /// Role verification helpers
  bool get isParent => _currentUser?.isParent ?? false;
  bool get isEducator => _currentUser?.isEducator ?? false;
  bool get isChild => _currentUser?.isChild ?? false;

  void _initAuthListener() {
    final existingFirebaseUser = _authService.currentUser;
    if (existingFirebaseUser != null && _currentUser?.userId != existingFirebaseUser.uid) {
      _loadUserProfile(existingFirebaseUser.uid, existingFirebaseUser.email ?? '');
    }

    _authSubscription = _authService.authStateChanges.listen((User? user) {
      if (_isDisposed) return;
      if (user != null) {
        if (!_isLocalSession && _currentUser?.userId != user.uid) {
          _loadUserProfile(user.uid, user.email ?? '');
        }
      } else if (!_isLocalSession) {
        _currentUser = null;
        _linkedChildren = const [];
        _selectedChild = null;
        _isLoadingChildren = false;
        _uiState = const UiState.initial();
        notifyListeners();
      }
    });
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _authSubscription?.cancel();
    super.dispose();
  }

  /// Restores previous active session from persistent local storage.
  Future<void> restoreLocalSession() async {
    try {
      final lastUid = await LocalStorageService.getLastUserId();
      if (lastUid != null) {
        final savedUser = await LocalStorageService.getUserById(lastUid);
        if (savedUser != null) {
          _isLocalSession = true;
          _currentUser = savedUser;
          _linkedChildren = await _userRepository.getLinkedChildren(savedUser.userId);
          
          final savedActiveChildId = await LocalStorageService.getActiveChildId();
          if (savedActiveChildId != null &&
              _linkedChildren.any((c) => c.childId == savedActiveChildId)) {
            _selectedChild = _linkedChildren.firstWhere((c) => c.childId == savedActiveChildId);
          } else if (_linkedChildren.isNotEmpty) {
            _selectedChild = _linkedChildren.first;
          }

          _uiState = UiState.success(savedUser);
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('AuthProvider session restore error: $e');
    }
  }

  /// Retrieves the authenticated user profile and their linked children.
  Future<void> _loadUserProfile(String uid, String email) async {
    _isLoadingChildren = true;
    notifyListeners();

    try {
      var user = await _userRepository.getUserById(uid);
      if (user == null) {
        // Create initial parent profile if none exists (starts with no linked children)
        user = UserModel(
          userId: uid,
          email: email,
          role: 'parent',
          preferredLanguage: 'en',
          linkedChildIds: const [],
          difficultyLevel: 1,
          createdAt: DateTime.now(),
        );
        await _userRepository.saveUser(user);
      }
      _currentUser = user;
      await LocalStorageService.saveUser(user);

      // Load linked child profiles strictly scoped to this parent/educator
      _linkedChildren = await _userRepository.getLinkedChildren(uid);
      final savedChildId = await LocalStorageService.getActiveChildId();
      if (savedChildId != null && _linkedChildren.any((c) => c.childId == savedChildId)) {
        _selectedChild = _linkedChildren.firstWhere((c) => c.childId == savedChildId);
      } else if (_linkedChildren.isNotEmpty) {
        _selectedChild = _linkedChildren.first;
        await LocalStorageService.saveActiveChildId(_selectedChild!.childId);
      } else {
        _selectedChild = null;
      }

      _uiState = UiState.success(_currentUser!);
    } catch (e) {
      _uiState = UiState.error(
        AppException(message: 'Failed to load user profile: $e'),
      );
    } finally {
      _isLoadingChildren = false;
    }
    notifyListeners();
  }

  /// Initiates email/password sign-in via Firebase Auth (with offline unit-test fallback only when Firebase is uninitialized).
  Future<bool> signIn(String email, String password) async {
    final trimmedEmail = email.trim();
    final trimmedPassword = password.trim();

    if (trimmedEmail.isEmpty || trimmedPassword.isEmpty) {
      _uiState = const UiState.errorMessage('Email and password cannot be empty.');
      notifyListeners();
      return false;
    }

    _uiState = const UiState.loading();
    notifyListeners();

    try {
      final user = await _authService.signInWithEmailAndPassword(
        email: trimmedEmail,
        password: trimmedPassword,
      );
      if (user != null) {
        _isLocalSession = false;
        await _loadUserProfile(user.uid, user.email ?? trimmedEmail);
        return true;
      }
      _uiState = const UiState.errorMessage('Sign in returned no user.');
      notifyListeners();
      return false;
    } on AppException catch (e) {
      // When Firebase is active, ensure real Firebase authentication (no silent fake local sessions)
      if (_authService.isFirebaseAvailable) {
        // Convenience for the Demo Account button: auto-provision in Firebase Auth once if not yet created
        final isDemoCredentials = trimmedEmail == 'educator@example.com' && trimmedPassword == 'password123';
        if (isDemoCredentials && (e.code == 'user-not-found' || e.code == 'invalid-credential')) {
          try {
            final created = await _authService.signUpWithEmailAndPassword(
              email: trimmedEmail,
              password: trimmedPassword,
            );
            if (created != null) {
              _isLocalSession = false;
              final demoProfile = UserModel(
                userId: created.uid,
                email: trimmedEmail,
                displayName: 'Test Educator',
                role: 'educator',
                preferredLanguage: 'en',
                linkedChildIds: const [],
                difficultyLevel: 1,
                createdAt: DateTime.now(),
              );
              await _userRepository.saveUser(demoProfile);
              await _loadUserProfile(created.uid, trimmedEmail);
              return true;
            }
          } catch (_) {
            // Fall through to report original error
          }
        }

        _uiState = UiState.error(e);
        notifyListeners();
        return false;
      }

      // Offline / unit-test fallback when Firebase is NOT initialized (e.g. code == 'no-app')
      final isDemoAccount = trimmedEmail == 'educator@example.com' || trimmedEmail == 'educator@school.edu';
      final persistentUser = await LocalStorageService.getUserByEmail(trimmedEmail);
      final hasLocalUser = _localRegisteredUsers.containsKey(trimmedEmail) || persistentUser != null;

      if (isDemoAccount || hasLocalUser) {
        final savedCreds = await LocalStorageService.getCredentials();
        final expectedPassword = isDemoAccount
            ? (_localCredentials[trimmedEmail] ?? 'password123')
            : (savedCreds[trimmedEmail.toLowerCase()] ?? _localCredentials[trimmedEmail]);

        if (expectedPassword != null && trimmedPassword != expectedPassword && !isDemoAccount) {
          _uiState = const UiState.errorMessage('Incorrect email or password. Please try again.');
          notifyListeners();
          return false;
        }

        _isLocalSession = true;
        if (isDemoAccount) {
          final demoUser = SampleDataService.sampleParentUser;
          await _userRepository.saveUser(demoUser);
          await LocalStorageService.saveUser(demoUser);
          _currentUser = demoUser;
          _linkedChildren = await _userRepository.getLinkedChildren(demoUser.userId);
          if (_linkedChildren.isNotEmpty) {
            _selectedChild = _linkedChildren.first;
          }
          _uiState = UiState.success(demoUser);
        } else {
          final localUser = persistentUser ?? _localRegisteredUsers[trimmedEmail]!;
          await _userRepository.saveUser(localUser);
          _currentUser = localUser;
          _linkedChildren = await _userRepository.getLinkedChildren(localUser.userId);
          if (_linkedChildren.isNotEmpty) {
            final savedChildId = await LocalStorageService.getActiveChildId();
            if (savedChildId != null && _linkedChildren.any((c) => c.childId == savedChildId)) {
              _selectedChild = _linkedChildren.firstWhere((c) => c.childId == savedChildId);
            } else {
              _selectedChild = _linkedChildren.first;
            }
          }
          _uiState = UiState.success(localUser);
        }
        notifyListeners();
        return true;
      }

      if (e.code == 'no-app' ||
          e.code == 'configuration-not-found' ||
          e.message.contains('CONFIGURATION_NOT_FOUND') ||
          e.message.contains('no-app')) {
        final savedCreds = await LocalStorageService.getCredentials();
        final knownPassword = savedCreds[trimmedEmail.toLowerCase()] ?? _localCredentials[trimmedEmail];
        if (knownPassword != null && knownPassword != trimmedPassword) {
          _uiState = const UiState.errorMessage(
            'Incorrect email or password. Please try again.',
          );
          notifyListeners();
          return false;
        }

        _isLocalSession = true;
        final existingUser = await LocalStorageService.getUserByEmail(trimmedEmail);
        final localUid = existingUser?.userId ??
            'user_${trimmedEmail.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}';

        final offlineUser = existingUser ?? UserModel(
          userId: localUid,
          email: trimmedEmail,
          displayName: trimmedEmail.split('@').first,
          role: 'parent',
          preferredLanguage: 'ar',
          linkedChildIds: const [],
          difficultyLevel: 1,
          createdAt: DateTime.now(),
        );

        await _userRepository.saveUser(offlineUser);
        await LocalStorageService.saveUser(offlineUser);
        await LocalStorageService.saveCredentials(trimmedEmail, trimmedPassword);

        _localCredentials[trimmedEmail] = trimmedPassword;
        _localRegisteredUsers[trimmedEmail] = offlineUser;
        _currentUser = offlineUser;

        _linkedChildren = await _userRepository.getLinkedChildren(offlineUser.userId);
        if (_linkedChildren.isNotEmpty) {
          final savedChildId = await LocalStorageService.getActiveChildId();
          if (savedChildId != null && _linkedChildren.any((c) => c.childId == savedChildId)) {
            _selectedChild = _linkedChildren.firstWhere((c) => c.childId == savedChildId);
          } else {
            _selectedChild = _linkedChildren.first;
          }
        }
        _uiState = UiState.success(offlineUser);
        notifyListeners();
        return true;
      }

      _uiState = UiState.error(e);
      notifyListeners();
      return false;
    } catch (e) {
      _uiState = UiState.errorMessage(e.toString());
      notifyListeners();
      return false;
    }
  }

  /// Registers a new parent or educator with email, password, and role.
  Future<bool> signUp(
    String email,
    String password, {
    String role = 'parent',
    String preferredLanguage = 'en',
    String? displayName,
  }) async {
    final trimmedEmail = email.trim();
    final trimmedPassword = password.trim();

    if (trimmedEmail.isEmpty || trimmedPassword.isEmpty) {
      _uiState = const UiState.errorMessage('Email and password cannot be empty.');
      notifyListeners();
      return false;
    }

    _uiState = const UiState.loading();
    notifyListeners();

    try {
      final user = await _authService.signUpWithEmailAndPassword(
        email: trimmedEmail,
        password: trimmedPassword,
      );
      if (user != null) {
        _isLocalSession = false;
        final newUser = UserModel(
          userId: user.uid,
          email: trimmedEmail,
          displayName: displayName,
          role: role,
          preferredLanguage: preferredLanguage,
          linkedChildIds: const [],
          difficultyLevel: 1,
          createdAt: DateTime.now(),
        );
        await _userRepository.saveUser(newUser);
        await LocalStorageService.saveUser(newUser);
        _currentUser = newUser;
        _linkedChildren = await _userRepository.getLinkedChildren(newUser.userId);
        if (_linkedChildren.isNotEmpty) {
          _selectedChild = _linkedChildren.first;
          await LocalStorageService.saveActiveChildId(_selectedChild!.childId);
        } else {
          _selectedChild = null;
        }
        _uiState = UiState.success(newUser);
        notifyListeners();
        return true;
      }
      _uiState = const UiState.errorMessage('Registration returned no user.');
      notifyListeners();
      return false;
    } on AppException catch (e) {
      if (_authService.isFirebaseAvailable) {
        _uiState = UiState.error(e);
        notifyListeners();
        return false;
      }

      // Offline / unit-test fallback when Firebase is uninitialized
      if (e.code == 'no-app' ||
          e.code == 'configuration-not-found' ||
          e.message.contains('CONFIGURATION_NOT_FOUND') ||
          e.message.contains('no-app')) {
        _isLocalSession = true;
        final existingUser = await LocalStorageService.getUserByEmail(trimmedEmail);
        final localUid = existingUser?.userId ??
            'user_${trimmedEmail.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}';

        final newUser = UserModel(
          userId: localUid,
          email: trimmedEmail,
          displayName: displayName ?? trimmedEmail.split('@').first,
          role: role,
          preferredLanguage: preferredLanguage,
          linkedChildIds: existingUser?.linkedChildIds ?? const [],
          difficultyLevel: 1,
          createdAt: existingUser?.createdAt ?? DateTime.now(),
        );

        await _userRepository.saveUser(newUser);
        await LocalStorageService.saveUser(newUser);
        await LocalStorageService.saveCredentials(trimmedEmail, trimmedPassword);

        _localCredentials[trimmedEmail] = trimmedPassword;
        _localRegisteredUsers[trimmedEmail] = newUser;
        _currentUser = newUser;

        _linkedChildren = await _userRepository.getLinkedChildren(newUser.userId);
        if (_linkedChildren.isNotEmpty) {
          _selectedChild = _linkedChildren.first;
          await LocalStorageService.saveActiveChildId(_selectedChild!.childId);
        } else {
          _selectedChild = null;
        }
        _uiState = UiState.success(newUser);
        notifyListeners();
        return true;
      }

      _uiState = UiState.error(e);
      notifyListeners();
      return false;
    } catch (e) {
      _uiState = UiState.errorMessage(e.toString());
      notifyListeners();
      return false;
    }
  }

  /// Signs out the active user and clears profile and child state.
  Future<void> signOut() async {
    try {
      await _authService.signOut();
    } catch (_) {}
    await LocalStorageService.clearActiveSession();
    _isLocalSession = false;
    _currentUser = null;
    _linkedChildren = const [];
    _selectedChild = null;
    _isLoadingChildren = false;
    _uiState = const UiState.initial();
    notifyListeners();
  }

  /// Sets the currently active child for the learning and quiz modules and saves to local storage.
  void selectChild(ChildModel child) {
    _selectedChild = child;
    LocalStorageService.saveActiveChildId(child.childId);
    notifyListeners();
  }

  /// Adds a new child profile to the parent/educator account and sets it as active child.
  Future<ChildModel> addChildProfile({
    required String name,
    required int age,
    int initialDifficulty = 1,
    String? preferredLanguage,
  }) async {
    final parentId = _currentUser?.userId ?? _authService.currentUser?.uid ?? 'parent_test_01';
    if (_authService.isFirebaseAvailable && _currentUser == null && _authService.currentUser == null) {
      throw const AuthException(
        message: 'Please sign in before adding a child profile.',
        code: 'unauthenticated',
      );
    }

    final now = DateTime.now();
    final safeDay = (now.month == 2 && now.day == 29) ? 28 : now.day;
    final childId = 'child_${now.millisecondsSinceEpoch}';
    final newChild = ChildModel(
      childId: childId,
      parentId: parentId,
      name: name,
      birthDate: DateTime(now.year - age, now.month, safeDay),
      currentDifficultyLevel: initialDifficulty,
      preferredLanguage: preferredLanguage ?? _currentUser?.preferredLanguage ?? 'ar',
      createdAt: now,
    );

    await _userRepository.addChildProfile(parentId, newChild);
    await LocalStorageService.saveChild(newChild);
    await LocalStorageService.saveActiveChildId(childId);

    _linkedChildren = [..._linkedChildren, newChild];
    _selectedChild = newChild;

    if (_currentUser != null) {
      final updatedIds = <String>{..._currentUser!.linkedChildIds, childId}.toList();
      _currentUser = _currentUser!.copyWith(linkedChildIds: updatedIds);
      await _userRepository.saveUser(_currentUser!);
      await LocalStorageService.saveUser(_currentUser!);
    }

    notifyListeners();
    return newChild;
  }

  /// Reloads linked children from repository and persistent local storage.
  Future<void> loadLinkedChildren() async {
    if (_currentUser == null) return;
    _isLoadingChildren = true;
    notifyListeners();
    try {
      _linkedChildren = await _userRepository.getLinkedChildren(_currentUser!.userId);
      final savedChildId = await LocalStorageService.getActiveChildId();
      if (savedChildId != null && _linkedChildren.any((c) => c.childId == savedChildId)) {
        _selectedChild = _linkedChildren.firstWhere((c) => c.childId == savedChildId);
      } else if (_linkedChildren.isNotEmpty) {
        _selectedChild = _linkedChildren.first;
      } else {
        _selectedChild = null;
      }
    } catch (e) {
      debugPrint('Error loading linked children: $e');
    } finally {
      _isLoadingChildren = false;
      notifyListeners();
    }
  }

  /// Updates the user's preferred language and synchronizes with Firestore and local storage.
  Future<void> updatePreferredLanguage(String languageCode) async {
    if (_currentUser == null) return;
    final updated = _currentUser!.copyWith(preferredLanguage: languageCode);
    _currentUser = updated;
    await _userRepository.saveUser(updated);
    await LocalStorageService.saveUser(updated);
    notifyListeners();
  }
}

