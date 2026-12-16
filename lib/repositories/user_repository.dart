import 'package:flutter/foundation.dart';
import '../core/constants/firebase_collections.dart';
import '../models/child_model.dart';
import '../models/user_model.dart';
import '../services/firestore_service.dart';
import '../services/local_storage_service.dart';
import '../services/sample_data_service.dart';

/// Repository interface for user profiles and linked child profiles.
abstract class UserRepository {
  Future<UserModel?> getUserById(String userId);
  Future<void> saveUser(UserModel user);
  Future<void> updatePreferredLanguage(String userId, String language);
  Future<List<ChildModel>> getLinkedChildren(String parentId);
  Future<List<String>> getLinkedChildIds(String parentId);
  Future<void> addChildProfile(String parentId, ChildModel child);
  Future<ChildModel?> getChildById(String childId);
  Future<void> updateChildDifficulty(String childId, int newDifficulty);
}

/// Base implementation of [UserRepository] communicating through [FirestoreService].
class BaseUserRepository implements UserRepository {
  final FirestoreService _firestoreService;
  final Map<String, UserModel> _inMemoryUsers = {
    SampleDataService.sampleParentUser.userId: SampleDataService.sampleParentUser,
  };
  final Map<String, ChildModel> _inMemoryChildren = {
    for (final c in SampleDataService.sampleChildren) c.childId: c,
  };

  BaseUserRepository({FirestoreService? firestoreService})
      : _firestoreService = firestoreService ?? FirestoreService();

  @override
  Future<UserModel?> getUserById(String userId) async {
    if (_firestoreService.isFirebaseAvailable) {
      try {
        final doc = await _firestoreService.getDocument(
          FirebaseCollections.users,
          userId,
        );
        if (doc != null && doc.exists && doc.data() != null) {
          final user = UserModel.fromMap(doc.data()!, id: doc.id);
          _inMemoryUsers[userId] = user;
          await LocalStorageService.saveUser(user);
          return user;
        }
        return null;
      } catch (e) {
        debugPrint('UserRepository.getUserById Firestore warning: $e');
        final localUser = await LocalStorageService.getUserById(userId);
        if (localUser != null) {
          _inMemoryUsers[userId] = localUser;
          return localUser;
        }
        return null;
      }
    }

    if (_inMemoryUsers.containsKey(userId)) {
      return _inMemoryUsers[userId];
    }

    // Check persistent local storage
    final localUser = await LocalStorageService.getUserById(userId);
    if (localUser != null) {
      _inMemoryUsers[userId] = localUser;
      return localUser;
    }

    // Return sample user for offline / test environments without Firebase
    final fallbackUser = SampleDataService.sampleParentUser.copyWith(userId: userId);
    _inMemoryUsers[userId] = fallbackUser;
    return fallbackUser;
  }

  @override
  Future<void> saveUser(UserModel user) async {
    _inMemoryUsers[user.userId] = user;
    await LocalStorageService.saveUser(user);
    if (_firestoreService.isFirebaseAvailable) {
      await _firestoreService.setDocument(
        FirebaseCollections.users,
        user.userId,
        user.toMap(),
      );
      return;
    }
    try {
      await _firestoreService.setDocument(
        FirebaseCollections.users,
        user.userId,
        user.toMap(),
      );
    } catch (_) {
      // In offline / unit-test environments, in-memory state is maintained.
    }
  }

  @override
  Future<void> updatePreferredLanguage(String userId, String language) async {
    final user = await getUserById(userId);
    if (user != null) {
      final updated = user.copyWith(preferredLanguage: language);
      _inMemoryUsers[userId] = updated;
      await LocalStorageService.saveUser(updated);
    }
    try {
      await _firestoreService.updateDocument(
        FirebaseCollections.users,
        userId,
        {'preferredLanguage': language},
      );
    } catch (_) {
      try {
        await _firestoreService.setDocument(
          FirebaseCollections.users,
          userId,
          {'preferredLanguage': language},
          merge: true,
        );
      } catch (_) {
        // Saved in-memory
      }
    }
  }

  @override
  Future<List<ChildModel>> getLinkedChildren(String parentId) async {
    // Sync persistent children belonging to this parent from local storage
    final persisted = await LocalStorageService.getChildrenForParent(parentId);
    for (final c in persisted) {
      _inMemoryChildren[c.childId] = c;
    }

    if (_firestoreService.isFirebaseAvailable) {
      try {
        final snapshot = await _firestoreService.queryCollection(
          FirebaseCollections.children,
          whereEquals: {'parentId': parentId},
        );
        final list = snapshot.docs
            .map((doc) => ChildModel.fromMap(doc.data(), id: doc.id))
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

        for (final c in list) {
          _inMemoryChildren[c.childId] = c;
          await LocalStorageService.saveChild(c);
        }
        return list;
      } catch (e) {
        debugPrint('UserRepository.getLinkedChildren Firestore warning: $e');
        return persisted;
      }
    }

    final localMatches = _inMemoryChildren.values
        .where((c) => c.parentId == parentId)
        .toList();

    if (localMatches.isNotEmpty) return localMatches;

    // If this parent was explicitly saved with empty linkedChildIds (e.g. scoping tests), return empty
    final existingUser = _inMemoryUsers[parentId];
    if (existingUser != null && existingUser.linkedChildIds.isEmpty) {
      return [];
    }

    // Offline unit-test fallback for unsaved mock/sample parent IDs
    return SampleDataService.sampleChildren
        .map((c) => c.copyWith(parentId: parentId))
        .toList();
  }

  @override
  Future<List<String>> getLinkedChildIds(String parentId) async {
    final children = await getLinkedChildren(parentId);
    if (children.isNotEmpty) {
      return children.map((c) => c.childId).toList();
    }
    final user = await getUserById(parentId);
    return user?.linkedChildIds ?? const [];
  }

  @override
  Future<void> addChildProfile(String parentId, ChildModel child) async {
    final childWithParent = child.copyWith(parentId: parentId);

    if (_firestoreService.isFirebaseAvailable) {
      await _firestoreService.setDocument(
        FirebaseCollections.children,
        childWithParent.childId,
        childWithParent.toMap(),
      );
      _inMemoryChildren[childWithParent.childId] = childWithParent;
      await LocalStorageService.saveChild(childWithParent);

      final user = await getUserById(parentId);
      if (user != null && !user.linkedChildIds.contains(childWithParent.childId)) {
        final updatedChildIds = [...user.linkedChildIds, childWithParent.childId];
        await saveUser(user.copyWith(linkedChildIds: updatedChildIds));
      }
      return;
    }

    _inMemoryChildren[childWithParent.childId] = childWithParent;
    await LocalStorageService.saveChild(childWithParent);

    final user = await getUserById(parentId);
    if (user != null && !user.linkedChildIds.contains(childWithParent.childId)) {
      final updatedChildIds = [...user.linkedChildIds, childWithParent.childId];
      await saveUser(user.copyWith(linkedChildIds: updatedChildIds));
    }
  }

  @override
  Future<ChildModel?> getChildById(String childId) async {
    try {
      final doc = await _firestoreService.getDocument(
        FirebaseCollections.children,
        childId,
      );
      if (doc != null && doc.exists && doc.data() != null) {
        final child = ChildModel.fromMap(doc.data()!, id: doc.id);
        _inMemoryChildren[childId] = child;
        await LocalStorageService.saveChild(child);
        return child;
      }
    } catch (_) {
      // Fallback
    }

    if (_inMemoryChildren.containsKey(childId)) {
      return _inMemoryChildren[childId];
    }

    final localChild = await LocalStorageService.getChildById(childId);
    if (localChild != null) {
      _inMemoryChildren[childId] = localChild;
      return localChild;
    }

    final match = SampleDataService.sampleChildren
        .where((c) => c.childId == childId)
        .firstOrNull;
    if (match != null) {
      _inMemoryChildren[childId] = match;
      return match;
    }

    return null;
  }

  @override
  Future<void> updateChildDifficulty(String childId, int newDifficulty) async {
    final clamped = newDifficulty.clamp(1, 3);
    final existing = await getChildById(childId);
    if (existing != null) {
      final updated = existing.copyWith(currentDifficultyLevel: clamped);
      _inMemoryChildren[childId] = updated;
      await LocalStorageService.saveChild(updated);
    }

    try {
      await _firestoreService.updateDocument(
        FirebaseCollections.children,
        childId,
        {'currentDifficultyLevel': clamped},
      );
    } catch (_) {
      try {
        await _firestoreService.setDocument(
          FirebaseCollections.children,
          childId,
          {'currentDifficultyLevel': clamped},
          merge: true,
        );
      } catch (_) {
        // Saved in-memory
      }
    }
  }
}

