import 'dart:math';
import 'package:flutter/material.dart';
import '../core/constants/firebase_collections.dart';
import '../models/quiz_question_model.dart';
import '../models/quiz_result_model.dart';
import '../models/vocabulary_item_model.dart';
import '../services/firestore_service.dart';
import '../services/local_storage_service.dart';
import 'mock_data_repository.dart';
import 'vocabulary_repository.dart';

/// Repository interface for interactive quiz assessments and result logging (Week 10).
abstract class QuizRepository {
  /// Stores a granular quiz attempt log in Cloud Firestore.
  Future<void> recordQuizResult(QuizResultModel result);

  /// Retrieves all quiz results associated with a specific session.
  Future<List<QuizResultModel>> getQuizResultsForSession(String sessionId);

  /// Retrieves quiz results for a specific child profile.
  Future<List<QuizResultModel>> getQuizResultsForChild(String childId);

  /// Retrieves or generates a 3-option quiz question for a learning category.
  Future<QuizQuestionModel> getQuizQuestionForCategory(String categoryId);

  /// Generates a series of 3-option multiple-choice questions from vocabulary data (Task 3, 4, 11, 12).
  Future<List<QuizQuestionModel>> getQuizQuestionsForCategory(
    String categoryId, {
    int count = 5,
    int? maxDifficulty,
    bool shuffle = true,
    bool? isArabic,
  });
}

/// Base implementation of [QuizRepository] communicating with Cloud Firestore.
class BaseQuizRepository implements QuizRepository {
  final FirestoreService _firestoreService;
  final VocabularyRepository _vocabularyRepository;
  static final List<QuizResultModel> _inMemoryResults = [];
  static final Map<String, List<String>> _recentTargetsByCategory = {};
  static final Map<String, List<String>> _lastSequenceByCategory = {};

  @visibleForTesting
  static void resetRotationHistoryForTesting() {
    _recentTargetsByCategory.clear();
    _lastSequenceByCategory.clear();
  }

  BaseQuizRepository({
    FirestoreService? firestoreService,
    VocabularyRepository? vocabularyRepository,
  })  : _firestoreService = firestoreService ?? FirestoreService(),
        _vocabularyRepository = vocabularyRepository ?? BaseVocabularyRepository();

  @override
  Future<void> recordQuizResult(QuizResultModel result) async {
    _inMemoryResults.add(result);
    await LocalStorageService.saveQuizResult(result);
    try {
      await _firestoreService.setDocument(
        FirebaseCollections.quizResults,
        result.resultId,
        result.toMap(),
      );
    } catch (e) {
      debugPrint('QuizRepository: Saved quiz result locally (${result.resultId}): $e');
    }
  }

  @override
  Future<List<QuizResultModel>> getQuizResultsForSession(String sessionId) async {
    if (_firestoreService.isFirebaseAvailable) {
      try {
        final snapshot = await _firestoreService.queryCollection(
          FirebaseCollections.quizResults,
          whereEquals: {'sessionId': sessionId},
        );
        final list = snapshot.docs
            .map((doc) => QuizResultModel.fromMap(doc.data(), id: doc.id))
            .toList();
        for (final r in list) {
          await LocalStorageService.saveQuizResult(r);
        }
        return list;
      } catch (e) {
        debugPrint('QuizRepository.getQuizResultsForSession Firestore warning: $e');
      }
    }

    final allLocal = await LocalStorageService.getAllQuizResults();
    final map = <String, QuizResultModel>{};
    for (final r in _inMemoryResults.where((r) => r.sessionId == sessionId)) {
      map[r.resultId] = r;
    }
    for (final r in allLocal.where((r) => r.sessionId == sessionId)) {
      map[r.resultId] = r;
    }
    return map.values.toList();
  }

  @override
  Future<List<QuizResultModel>> getQuizResultsForChild(String childId) async {
    if (_firestoreService.isFirebaseAvailable) {
      try {
        final snapshot = await _firestoreService.queryCollection(
          FirebaseCollections.quizResults,
          whereEquals: {'childId': childId},
        );
        final list = snapshot.docs
            .map((doc) => QuizResultModel.fromMap(doc.data(), id: doc.id))
            .toList();
        for (final r in list) {
          await LocalStorageService.saveQuizResult(r);
        }
        return list;
      } catch (e) {
        debugPrint('QuizRepository.getQuizResultsForChild Firestore warning: $e');
      }
    }

    final localResults = await LocalStorageService.getQuizResultsForChild(childId);
    final map = <String, QuizResultModel>{};
    for (final r in _inMemoryResults.where((r) => r.childId == childId)) {
      map[r.resultId] = r;
    }
    for (final r in localResults) {
      map[r.resultId] = r;
    }
    return map.values.toList();
  }


  @override
  Future<QuizQuestionModel> getQuizQuestionForCategory(String categoryId) async {
    return MockDataRepository.getQuizQuestionForCategory(categoryId);
  }

  @override
  Future<List<QuizQuestionModel>> getQuizQuestionsForCategory(
    String categoryId, {
    int count = 5,
    int? maxDifficulty,
    bool shuffle = true,
    bool? isArabic,
  }) async {
    final normalizedCat = (categoryId == 'colors' || categoryId == 'colours')
        ? 'colours'
        : (categoryId == 'mixed' ? 'all' : categoryId.toLowerCase());
    final effectiveIsArabic =
        (normalizedCat == 'letters' || normalizedCat == 'all') ? isArabic : null;
    final historyKey = (effectiveIsArabic == false &&
            (normalizedCat == 'letters' || normalizedCat == 'all'))
        ? '${normalizedCat}_en'
        : normalizedCat;

    final Map<String, VocabularyItemModel> itemMap = {};
    try {
      final repoItems = normalizedCat == 'all'
          ? await _vocabularyRepository.getVocabularyItems(
              isArabic: effectiveIsArabic ?? true,
            )
          : await _vocabularyRepository.getVocabularyForCategory(
              normalizedCat,
              isArabic: effectiveIsArabic,
            );
      for (final item in repoItems) {
        if (item.categoryId == 'letters' && effectiveIsArabic != null) {
          final matchesLang = effectiveIsArabic
              ? !MockDataRepository.isEnglishLetterId(item.id)
              : MockDataRepository.isEnglishLetterId(item.id);
          if (!matchesLang) continue;
        }
        itemMap[item.id] = item;
      }
    } catch (_) {}

    // Merge canonical MockDataRepository items so all colors, animals, numbers, and language-matching letters are available
    for (final item in MockDataRepository.getVocabularyForCategory(
      normalizedCat,
      isArabic: effectiveIsArabic,
    )) {
      itemMap.putIfAbsent(item.id, () => item);
    }

    List<VocabularyItemModel> items = itemMap.values.toList();
    if (items.isEmpty) {
      return MockDataRepository.getQuizQuestionsForCategory(
        normalizedCat,
        count: count,
        shuffle: shuffle,
        isArabic: effectiveIsArabic,
      );
    }

    final random = Random();

    if (!shuffle) {
      // Deterministic path (preserves legacy unit tests with shuffle: false)
      if (maxDifficulty != null) {
        final filtered = items.where((i) => i.difficultyLevel <= maxDifficulty).toList();
        if (filtered.isNotEmpty) {
          items = filtered;
        }
      }
      final questions = <QuizQuestionModel>[];
      if ((normalizedCat == 'animals' || normalizedCat == 'all') && items.any((i) => i.id == 'dog')) {
        questions.add(
          MockDataRepository.getQuizQuestionForCategory('animals').copyWith(
            categoryId: 'animals',
            difficultyLevel: 1,
          ),
        );
      }
      for (final target in items) {
        if (questions.any((q) => q.correctChoiceId == target.id)) continue;
        if (questions.length >= count) break;
        final distractors = items.where((i) => i.id != target.id).take(2).toList();
        if (distractors.length < 2) continue;
        questions.add(
          QuizQuestionModel(
            id: 'quiz_${target.categoryId}_${target.id}',
            promptEn: _buildPromptEn(target),
            promptAr: _buildPromptAr(target),
            correctChoiceId: target.id,
            choices: [
              _buildChoiceFromItem(target),
              _buildChoiceFromItem(distractors[0]),
              _buildChoiceFromItem(distractors[1]),
            ],
            categoryId: target.categoryId,
            difficultyLevel: target.difficultyLevel,
            targetItem: target,
          ),
        );
      }
      return questions.take(count).toList();
    }

    // Randomized & non-repeating path across quizzes:
    // 1. Prioritize unseen items since recent quizzes in this category.
    final recentIds = List<String>.from(_recentTargetsByCategory[historyKey] ?? const []);
    final lastSeq = _lastSequenceByCategory[historyKey] ?? const [];

    List<VocabularyItemModel> sortWithDifficultyPreference(List<VocabularyItemModel> list) {
      if (maxDifficulty == null) {
        return List<VocabularyItemModel>.from(list)..shuffle(random);
      }
      final withinDiff = list.where((i) => i.difficultyLevel <= maxDifficulty).toList()..shuffle(random);
      final aboveDiff = list.where((i) => i.difficultyLevel > maxDifficulty).toList()..shuffle(random);
      return [...withinDiff, ...aboveDiff];
    }

    final unseen = sortWithDifficultyPreference(
      items.where((i) => !recentIds.contains(i.id)).toList(),
    );
    final seen = sortWithDifficultyPreference(
      items.where((i) => recentIds.contains(i.id) && !lastSeq.contains(i.id)).toList(),
    );
    final veryRecent = sortWithDifficultyPreference(
      items.where((i) => lastSeq.contains(i.id)).toList(),
    );

    final orderedCandidates = <VocabularyItemModel>[
      ...unseen,
      ...seen,
      ...veryRecent,
    ];

    final targetCount = min(count, orderedCandidates.length);
    var selectedTargets = orderedCandidates.take(targetCount).toList();

    // Ensure question order differs from the immediately preceding quiz
    if (selectedTargets.length > 1 && lastSeq.length == selectedTargets.length) {
      final currentSeq = selectedTargets.map((e) => e.id).toList();
      final isSameOrder = List.generate(currentSeq.length, (i) => currentSeq[i] == lastSeq[i]).every((e) => e);
      if (isSameOrder) {
        selectedTargets = [...selectedTargets.sublist(1), selectedTargets.first];
      }
    }

    // Update cross-quiz history (clear old entries when full category has been rotated)
    final updatedRecent = <String>{...recentIds, ...selectedTargets.map((e) => e.id)}.toList();
    if (updatedRecent.length >= items.length) {
      _recentTargetsByCategory[historyKey] = selectedTargets.map((e) => e.id).toList();
    } else {
      _recentTargetsByCategory[historyKey] = updatedRecent;
    }
    _lastSequenceByCategory[historyKey] = selectedTargets.map((e) => e.id).toList();

    final questions = <QuizQuestionModel>[];
    for (final target in selectedTargets) {
      // Pick 2 distractors from same category first (or overall pool for 'all')
      final sameCategoryPool = items
          .where((i) => i.id != target.id && (normalizedCat == 'all' ? i.categoryId == target.categoryId : true))
          .toList()
        ..shuffle(random);
      final distractors = <VocabularyItemModel>[...sameCategoryPool.take(2)];

      if (distractors.length < 2) {
        final otherPool = items
            .where((i) => i.id != target.id && !distractors.any((d) => d.id == i.id))
            .toList()
          ..shuffle(random);
        distractors.addAll(otherPool.take(2 - distractors.length));
      }

      final allChoices = <QuizChoice>[
        _buildChoiceFromItem(target),
        _buildChoiceFromItem(distractors[0]),
        _buildChoiceFromItem(distractors[1]),
      ]..shuffle(random);

      questions.add(
        QuizQuestionModel(
          id: 'quiz_${target.categoryId}_${target.id}',
          promptEn: _buildPromptEn(target),
          promptAr: _buildPromptAr(target),
          correctChoiceId: target.id,
          choices: allChoices,
          categoryId: target.categoryId,
          difficultyLevel: target.difficultyLevel,
          targetItem: target,
        ),
      );
    }

    // Guarantee correct answer is NOT stuck on the 1st card across all questions
    if (questions.length >= 2 &&
        questions.every((q) => q.choices.isNotEmpty && q.choices.first.id == q.correctChoiceId)) {
      for (int i = 0; i < questions.length; i++) {
        final swapIdx = (i % 2) + 1; // places answer at index 1 or 2
        if (swapIdx < questions[i].choices.length) {
          final updatedChoices = List<QuizChoice>.from(questions[i].choices);
          final temp = updatedChoices[0];
          updatedChoices[0] = updatedChoices[swapIdx];
          updatedChoices[swapIdx] = temp;
          questions[i] = questions[i].copyWith(choices: updatedChoices);
        }
      }
    }

    return questions;
  }

  QuizChoice _buildChoiceFromItem(VocabularyItemModel item) {
    return QuizChoice(
      id: item.id,
      labelEn: item.wordEn,
      labelAr: item.wordAr,
      imageUrl: item.imageUrl,
      icon: _getIconForId(item.id),
      accentColor: _getColorForId(item.id),
      vocabularyItem: item,
    );
  }

  String _buildPromptEn(VocabularyItemModel item) {
    final lower = item.wordEn.toLowerCase();
    if (lower.startsWith('letter ') || lower.startsWith('number ')) {
      return 'Where is ${item.wordEn}?';
    }
    if (item.categoryId == 'colours' || item.categoryId == 'colors') {
      return 'Which one is ${item.wordEn}?';
    }
    return 'Where is the ${item.wordEn.toLowerCase()}?';
  }

  String _buildPromptAr(VocabularyItemModel item) {
    if (item.categoryId == 'colours' || item.categoryId == 'colors') {
      return 'أين اللون ال${item.wordAr}؟';
    }
    return 'أين ${item.wordAr}؟';
  }

  IconData _getIconForId(String id) {
    switch (id.toLowerCase()) {
      case 'cat':
        return Icons.cruelty_free_rounded;
      case 'dog':
      case 'lion':
        return Icons.pets_rounded;
      case 'rabbit':
        return Icons.cruelty_free_rounded;
      case 'bird':
        return Icons.flutter_dash_rounded;
      case 'fish':
        return Icons.set_meal_rounded;
      case 'red':
      case 'blue':
      case 'green':
      case 'yellow':
      case 'orange':
      case 'purple':
      case 'pink':
      case 'brown':
      case 'black':
      case 'white':
        return Icons.circle;
      case 'one':
        return Icons.looks_one_rounded;
      case 'two':
        return Icons.looks_two_rounded;
      case 'three':
        return Icons.looks_3_rounded;
      case 'alif':
      case 'baa':
      case 'taa':
      default:
        return Icons.text_fields_rounded;
    }
  }

  Color _getColorForId(String id) {
    switch (id.toLowerCase()) {
      case 'dog':
        return const Color(0xFF22C55E);
      case 'cat':
      case 'blue':
        return const Color(0xFF3B82F6);
      case 'fish':
        return const Color(0xFFA855F7);
      case 'rabbit':
      case 'orange':
        return const Color(0xFFF97316);
      case 'lion':
      case 'yellow':
        return const Color(0xFFF59E0B);
      case 'bird':
      case 'one':
        return const Color(0xFF0288D1);
      case 'red':
        return const Color(0xFFEF4444);
      case 'green':
      case 'three':
        return const Color(0xFF10B981);
      case 'purple':
        return const Color(0xFFA855F7);
      case 'pink':
        return const Color(0xFFEC4899);
      case 'brown':
        return const Color(0xFF92400E);
      case 'black':
        return const Color(0xFF18181B);
      case 'white':
        return const Color(0xFF64748B);
      default:
        return const Color(0xFF8E24AA);
    }
  }
}
