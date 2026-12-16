import '../core/constants/firebase_collections.dart';
import '../core/utils/content_validator.dart';
import '../models/vocabulary_item_model.dart';
import '../services/firestore_service.dart';
import '../services/sample_data_service.dart';
import 'mock_data_repository.dart';

/// Repository interface for vocabulary cards and learning items.
abstract class VocabularyRepository {
  /// Retrieves all vocabulary items with optional maximum difficulty ceiling.
  Future<List<VocabularyItemModel>> getVocabularyItems({
    int? maxDifficulty,
    bool? isArabic,
  });

  /// Retrieves vocabulary items for a specific learning category.
  Future<List<VocabularyItemModel>> getVocabularyForCategory(
    String categoryId, {
    int? maxDifficulty,
    bool? isArabic,
  });

  /// Retrieves an individual vocabulary card by unique item identifier.
  Future<VocabularyItemModel?> getVocabularyItemById(String itemId);

  /// Saves or updates a single vocabulary item.
  Future<void> saveVocabularyItem(VocabularyItemModel item);

  /// Seeds a batch of vocabulary items into Cloud Firestore.
  Future<void> seedVocabularyItems(List<VocabularyItemModel> items);
}

/// Base implementation of [VocabularyRepository] communicating with Cloud Firestore.
class BaseVocabularyRepository implements VocabularyRepository {
  final FirestoreService _firestoreService;
  final List<VocabularyItemModel> _inMemoryItems = [
    ...SampleDataService.sampleVocabulary,
    ...MockDataRepository.englishLetters,
  ];

  BaseVocabularyRepository({FirestoreService? firestoreService})
      : _firestoreService = firestoreService ?? FirestoreService();

  bool _matchesLetterLanguage(VocabularyItemModel item, bool? isArabic) {
    if (item.categoryId.toLowerCase() != 'letters' || isArabic == null) {
      return true;
    }
    return isArabic
        ? !MockDataRepository.isEnglishLetterId(item.id)
        : MockDataRepository.isEnglishLetterId(item.id);
  }

  @override
  Future<List<VocabularyItemModel>> getVocabularyItems({
    int? maxDifficulty,
    bool? isArabic,
  }) async {
    try {
      final snapshot = await _firestoreService.getCollection(
        FirebaseCollections.vocabularyItems,
      );
      if (snapshot.docs.isNotEmpty) {
        final items = snapshot.docs
            .map((doc) => VocabularyItemModel.fromMap(doc.data(), id: doc.id))
            .where((i) => _matchesLetterLanguage(i, isArabic))
            .toList();
        final validItems = ContentValidator.filterValidItems(items);
        if (validItems.isNotEmpty) {
          if (maxDifficulty != null) {
            return validItems.where((i) => i.difficultyLevel <= maxDifficulty).toList();
          }
          return validItems;
        }
      }
    } catch (_) {
      // Offline fallback
    }

    final validFallback = ContentValidator.filterValidItems(_inMemoryItems)
        .where((i) => _matchesLetterLanguage(i, isArabic))
        .toList();
    if (maxDifficulty != null) {
      return validFallback.where((i) => i.difficultyLevel <= maxDifficulty).toList();
    }
    return validFallback;
  }

  @override
  Future<List<VocabularyItemModel>> getVocabularyForCategory(
    String categoryId, {
    int? maxDifficulty,
    bool? isArabic,
  }) async {
    final searchIds = (categoryId == 'colors' || categoryId == 'colours')
        ? ['colours', 'colors']
        : [categoryId];
    // Preserve backward compatibility for legacy callers that pass isArabic == null on 'letters'
    final effectiveLetterIsArabic =
        categoryId == 'letters' ? (isArabic ?? true) : isArabic;

    try {
      // Query Firestore collection
      final snapshot = await _firestoreService.getCollection(
        FirebaseCollections.vocabularyItems,
      );
      if (snapshot.docs.isNotEmpty) {
        final allItems = snapshot.docs
            .map((doc) => VocabularyItemModel.fromMap(doc.data(), id: doc.id))
            .where((i) =>
                searchIds.contains(i.categoryId) &&
                _matchesLetterLanguage(i, effectiveLetterIsArabic))
            .toList();

        final valid = ContentValidator.filterValidItems(allItems);
        if (valid.isNotEmpty) {
          if (maxDifficulty != null) {
            return valid.where((i) => i.difficultyLevel <= maxDifficulty).toList();
          }
          return valid;
        }
      }
    } catch (_) {
      // Offline fallback
    }

    final items = _inMemoryItems
        .where((i) =>
            searchIds.contains(i.categoryId) &&
            _matchesLetterLanguage(i, effectiveLetterIsArabic))
        .toList();
    final validItems = ContentValidator.filterValidItems(items);
    if (maxDifficulty != null) {
      return validItems.where((i) => i.difficultyLevel <= maxDifficulty).toList();
    }
    return validItems;
  }

  @override
  Future<VocabularyItemModel?> getVocabularyItemById(String itemId) async {
    try {
      final doc = await _firestoreService.getDocument(
        FirebaseCollections.vocabularyItems,
        itemId,
      );
      if (doc != null && doc.exists && doc.data() != null) {
        final item = VocabularyItemModel.fromMap(doc.data()!, id: doc.id);
        if (ContentValidator.isValidVocabularyItem(item)) {
          return item;
        }
      }
    } catch (_) {
      // Offline fallback
    }

    try {
      final match = _inMemoryItems.firstWhere((i) => i.id == itemId);
      if (ContentValidator.isValidVocabularyItem(match)) {
        return match;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveVocabularyItem(VocabularyItemModel item) async {
    final index = _inMemoryItems.indexWhere((i) => i.id == item.id);
    if (index != -1) {
      _inMemoryItems[index] = item;
    } else {
      _inMemoryItems.add(item);
    }
    try {
      await _firestoreService.setDocument(
        FirebaseCollections.vocabularyItems,
        item.id,
        item.toMap(),
      );
    } catch (_) {
      // Saved in-memory
    }
  }

  @override
  Future<void> seedVocabularyItems(List<VocabularyItemModel> items) async {
    for (final item in items) {
      await saveVocabularyItem(item);
    }
  }
}
