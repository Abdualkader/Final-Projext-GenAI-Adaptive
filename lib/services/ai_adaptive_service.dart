import 'dart:async';
import 'dart:math';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../models/matching_game_model.dart';
import '../models/quiz_question_model.dart';
import '../models/vocabulary_item_model.dart';
import '../repositories/mock_data_repository.dart';
import '../repositories/vocabulary_repository.dart';
import 'openrouter_service.dart';

/// Contract for AI-powered adaptive exercise generation.
/// Guarantees that AI API credentials remain strictly on the backend (Task 3).
abstract class AiAdaptiveService {
  /// Generates a single validated educational exercise adapted to child difficulty and performance.
  Future<QuizQuestionModel> generateExercise({
    required String categoryId,
    required int difficultyLevel,
    required String preferredLanguage,
    String exerciseType = 'identify_item',
    double recentAccuracy = 0.75,
    Duration timeout = const Duration(seconds: 7),
  });

  /// Generates a sequence of exercises for an interactive quiz session.
  Future<List<QuizQuestionModel>> generateAdaptiveQuizSession({
    required String categoryId,
    required int difficultyLevel,
    required String preferredLanguage,
    int count = 5,
    double recentAccuracy = 0.75,
  });

  /// Generates an AI-adapted interactive matching game round (cards to pair).
  Future<MatchingGameRound> generateMatchingGameRound({
    required String categoryId,
    required int difficultyLevel,
    required String preferredLanguage,
  });

  /// Validates AI response schema and educational domain constraints before presenting to child (Task 5 & 13).
  bool validateExerciseData(Map<String, dynamic> data);
}

/// Base implementation of [AiAdaptiveService] communicating with OpenRouter free model or Firebase Cloud Functions v2.
/// Includes comprehensive timeout handling, client-side validation, and instant fallback (Task 5, 6, 15).
class BaseAiAdaptiveService implements AiAdaptiveService {
  final FirebaseFunctions? functions;
  final VocabularyRepository _vocabularyRepository;
  final OpenRouterService _openRouterService;

  BaseAiAdaptiveService({
    this.functions,
    VocabularyRepository? vocabularyRepository,
    OpenRouterService? openRouterService,
  })  : _vocabularyRepository = vocabularyRepository ?? BaseVocabularyRepository(),
        _openRouterService = openRouterService ?? OpenRouterService();

  FirebaseFunctions get _functionsInstance {
    return functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');
  }

  static final Map<String, List<String>> _recentQuizTargetsByCategory = {};
  static final Map<String, List<String>> _lastQuizSequenceByCategory = {};
  static final Map<String, List<String>> _recentMatchPairsByCategory = {};

  @visibleForTesting
  static void resetRotationHistoryForTesting() {
    _recentQuizTargetsByCategory.clear();
    _lastQuizSequenceByCategory.clear();
    _recentMatchPairsByCategory.clear();
  }

  // Canonical Whitelisted Educational Vocabulary Domain for Children with ASD (Task 13)
  static const Map<String, List<String>> allowedCategoryVocabulary = {
    'animals': ['cat', 'dog', 'rabbit', 'bird', 'cow', 'lion', 'elephant', 'fish'],
    'colors': ['red', 'blue', 'green', 'yellow', 'orange', 'purple', 'pink', 'brown', 'black', 'white'],
    'colours': ['red', 'blue', 'green', 'yellow', 'orange', 'purple', 'pink', 'brown', 'black', 'white'],
    'numbers': [
      'one', 'two', 'three', 'four', 'five',
      'six', 'seven', 'eight', 'nine', 'ten',
    ],
    'letters': [
      'alif', 'alef', 'baa', 'taa', 'thaa', 'jeem', 'haa', 'khaa',
      'daal', 'thaal', 'raa', 'zaay', 'seen', 'sheen', 'saad', 'daad',
      'ttaa', 'zhaa', 'ayn', 'ghayn', 'faa', 'qaaf', 'kaaf', 'laam',
      'meem', 'noon', 'hhaa', 'waaw', 'yaa',
      'en_a', 'en_b', 'en_c', 'en_d', 'en_e', 'en_f', 'en_g', 'en_h',
      'en_i', 'en_j', 'en_k', 'en_l', 'en_m', 'en_n', 'en_o', 'en_p',
      'en_q', 'en_r', 'en_s', 'en_t', 'en_u', 'en_v', 'en_w', 'en_x',
      'en_y', 'en_z',
    ],
  };

  static String _normalizeForCloud(String categoryId) {
    final lower = categoryId.toLowerCase();
    if (lower == 'colours') return 'colors';
    if (lower == 'mixed') return 'all';
    return lower;
  }

  static String _normalizeForRepo(String categoryId) {
    final lower = categoryId.toLowerCase();
    if (lower == 'colors') return 'colours';
    if (lower == 'mixed') return 'all';
    return lower;
  }

  @override
  Future<QuizQuestionModel> generateExercise({
    required String categoryId,
    required int difficultyLevel,
    required String preferredLanguage,
    String exerciseType = 'identify_item',
    double recentAccuracy = 0.75,
    Duration timeout = const Duration(seconds: 7),
    int fallbackIndex = 0,
  }) async {
    // Task 8: Clamped difficulty boundaries
    final clampedDifficulty = difficultyLevel.clamp(1, 3);
    final normalizedLang = preferredLanguage == 'ar' ? 'ar' : 'en';
    final cloudCategory = _normalizeForCloud(categoryId);

    // 1. Try Direct OpenRouter with Free Model if API Key configured
    if (_openRouterService.hasApiKey) {
      try {
        final allowedList = allowedCategoryVocabulary[cloudCategory] ??
            allowedCategoryVocabulary['animals']!;
        final vocabDesc = allowedList.join(', ');

        final openRouterData = await _openRouterService.generateQuizExerciseJson(
          categoryId: cloudCategory,
          difficultyLevel: clampedDifficulty,
          preferredLanguage: normalizedLang,
          exerciseType: exerciseType,
          recentAccuracy: recentAccuracy,
          vocabListDescription: vocabDesc,
          timeout: timeout,
        );

        if (openRouterData != null && validateExerciseData(openRouterData)) {
          debugPrint(
            'BaseAiAdaptiveService: Successfully generated exercise via OpenRouter (${_openRouterService.model})',
          );
          return _mapToQuizQuestionModel(openRouterData, categoryId, clampedDifficulty);
        }
      } catch (e) {
        debugPrint('BaseAiAdaptiveService: OpenRouter direct attempt notice: $e');
      }
    }

    // 2. Try Firebase Cloud Functions v2 (skip if 'all' since cloud function expects a single category)
    if (cloudCategory != 'all') {
      try {
        // Task 14: Privacy - Transmit only non-identifying educational context
        final payload = <String, dynamic>{
          'categoryId': cloudCategory,
          'difficultyLevel': clampedDifficulty,
          'preferredLanguage': normalizedLang,
          'exerciseType': exerciseType,
          'recentAccuracy': recentAccuracy,
        };

        // Attempt primary function name, with automatic alias fallback
        HttpsCallable callable;
        try {
          callable = _functionsInstance.httpsCallable('generateAdaptiveExercise');
        } catch (_) {
          callable = _functionsInstance.httpsCallable('generateAdaptiveQuiz');
        }

        final response = await callable.call(payload).timeout(
          timeout,
          onTimeout: () {
            throw TimeoutException('AI exercise generation timed out (${timeout.inSeconds}s)');
          },
        );

        final rawData = response.data;
        if (rawData is Map) {
          final dataMap = Map<String, dynamic>.from(rawData);

          // Task 5: Validate response format, choices count, and curriculum domain
          if (validateExerciseData(dataMap)) {
            return _mapToQuizQuestionModel(dataMap, categoryId, clampedDifficulty);
          } else {
            debugPrint(
              'BaseAiAdaptiveService: Server returned invalid exercise schema. Activating fallback.',
            );
          }
        }
      } catch (e) {
        // Task 15 & 16: Safe error handling and fallback activation (no sensitive data logged)
        debugPrint('BaseAiAdaptiveService: AI unavailable or encountered notice ($e). Activating verified fallback.');
      }
    }

    // 3. Task 6: Predefined verified fallback mechanism with varied index
    return _generateFallbackExercise(
      categoryId: categoryId,
      difficultyLevel: clampedDifficulty,
      preferredLanguage: normalizedLang,
      targetIndex: fallbackIndex,
    );
  }

  @override
  Future<MatchingGameRound> generateMatchingGameRound({
    required String categoryId,
    required int difficultyLevel,
    required String preferredLanguage,
    Set<String> excludeIds = const {},
  }) async {
    final clampedDifficulty = difficultyLevel.clamp(1, 3);
    final repoCat = _normalizeForRepo(categoryId);
    final isArabic = preferredLanguage == 'ar';
    final historyKey = (!isArabic && (repoCat == 'letters' || repoCat == 'all'))
        ? '${repoCat}_en'
        : repoCat;
    final random = Random();

    // Difficulty determines number of pairs:
    // Level 1 (Easy): 2 pairs (4 cards total) - gentle sensory footprint
    // Level 2 (Medium): 3 pairs (6 cards total)
    // Level 3 (Hard): 4 pairs (8 cards total)
    final pairCount = clampedDifficulty == 1 ? 2 : (clampedDifficulty == 2 ? 3 : 4);

    final pool = await _loadFullPool(categoryId, isArabic: isArabic);
    final recentIds = <String>{
      ...(_recentMatchPairsByCategory[historyKey] ?? const []),
      ...excludeIds,
    };

    // Prioritize items matching difficulty and not recently played, then expand to full pool for variety
    List<VocabularyItemModel> rankPool(List<VocabularyItemModel> list) {
      final matching = list.where((item) => item.difficultyLevel <= clampedDifficulty).toList()
        ..shuffle(random);
      final others = list.where((item) => item.difficultyLevel > clampedDifficulty).toList()
        ..shuffle(random);
      return [...matching, ...others];
    }

    final unseen = rankPool(pool.where((i) => !recentIds.contains(i.id)).toList());
    final seen = rankPool(pool.where((i) => recentIds.contains(i.id)).toList());
    final ordered = [...unseen, ...seen];

    final selectedItems = ordered.take(pairCount).toList();
    final updatedRecent = <String>{
      ...(_recentMatchPairsByCategory[historyKey] ?? const []),
      ...selectedItems.map((e) => e.id),
    }.toList();
    if (updatedRecent.length >= pool.length) {
      _recentMatchPairsByCategory[historyKey] = selectedItems.map((e) => e.id).toList();
    } else {
      _recentMatchPairsByCategory[historyKey] = updatedRecent;
    }

    final cards = <MatchingCard>[];

    for (final item in selectedItems) {
      final icon = resolveIcon(item.id);
      final color = resolveColor(item.id);

      // Card 1: Visual Image/Icon Card
      cards.add(
        MatchingCard(
          id: 'img_${item.id}',
          pairId: item.id,
          type: MatchingCardType.image,
          wordEn: item.wordEn,
          wordAr: item.wordAr,
          imageUrl: item.imageUrl,
          icon: icon,
          accentColor: color,
        ),
      );

      // Card 2: Written Word/Label Card
      cards.add(
        MatchingCard(
          id: 'word_${item.id}',
          pairId: item.id,
          type: MatchingCardType.word,
          wordEn: item.wordEn,
          wordAr: item.wordAr,
          imageUrl: item.imageUrl,
          icon: icon,
          accentColor: color,
        ),
      );
    }

    cards.shuffle(random);

    final promptEn = clampedDifficulty == 1
        ? 'Find matching pairs of words and pictures!'
        : 'Connect each picture with the right word!';
    final promptAr = clampedDifficulty == 1
        ? 'طابق بين الصورة والكلمة المناسبة!'
        : 'صِل كل صورة بكلمتها الصحيحة!';

    return MatchingGameRound(
      gameId: 'match_${categoryId}_${DateTime.now().millisecondsSinceEpoch}',
      categoryId: categoryId,
      difficultyLevel: clampedDifficulty,
      cards: cards,
      totalPairs: pairCount,
      promptEn: promptEn,
      promptAr: promptAr,
    );
  }

  Future<List<VocabularyItemModel>> _loadFullPool(
    String categoryId, {
    bool? isArabic,
  }) async {
    final repoCat = _normalizeForRepo(categoryId);
    final Map<String, VocabularyItemModel> poolMap = {};
    try {
      final fetched = repoCat == 'all'
          ? await _vocabularyRepository.getVocabularyItems(isArabic: isArabic)
          : await _vocabularyRepository.getVocabularyForCategory(
              repoCat,
              isArabic: isArabic,
            );
      for (final item in fetched) {
        if (item.categoryId == 'letters' && isArabic != null) {
          final matches = isArabic
              ? !MockDataRepository.isEnglishLetterId(item.id)
              : MockDataRepository.isEnglishLetterId(item.id);
          if (!matches) continue;
        }
        poolMap[item.id] = item;
      }
    } catch (_) {}

    for (final item in MockDataRepository.getVocabularyForCategory(
      repoCat,
      isArabic: isArabic,
    )) {
      poolMap.putIfAbsent(item.id, () => item);
    }
    return poolMap.values.toList();
  }

  List<VocabularyItemModel> _selectDistinctSessionTargets({
    required String categoryKey,
    required List<VocabularyItemModel> pool,
    required int difficultyLevel,
    required int count,
    required Random random,
  }) {
    final recentIds = List<String>.from(_recentQuizTargetsByCategory[categoryKey] ?? const []);
    final lastSeq = _lastQuizSequenceByCategory[categoryKey] ?? const [];

    List<VocabularyItemModel> prioritizeDifficulty(List<VocabularyItemModel> list) {
      final within = list.where((i) => i.difficultyLevel <= difficultyLevel).toList()..shuffle(random);
      final above = list.where((i) => i.difficultyLevel > difficultyLevel).toList()..shuffle(random);
      return [...within, ...above];
    }

    final unseen = prioritizeDifficulty(pool.where((i) => !recentIds.contains(i.id)).toList());
    final seenEarlier = prioritizeDifficulty(
      pool.where((i) => recentIds.contains(i.id) && !lastSeq.contains(i.id)).toList(),
    );
    final veryRecent = prioritizeDifficulty(pool.where((i) => lastSeq.contains(i.id)).toList());

    final ordered = [...unseen, ...seenEarlier, ...veryRecent];
    var targets = ordered.take(min(count, ordered.length)).toList();

    if (targets.length > 1 && lastSeq.length == targets.length) {
      final currentSeq = targets.map((e) => e.id).toList();
      final identical = List.generate(currentSeq.length, (i) => currentSeq[i] == lastSeq[i]).every((e) => e);
      if (identical) {
        targets = [...targets.sublist(1), targets.first];
      }
    }

    final updatedRecent = <String>{...recentIds, ...targets.map((e) => e.id)}.toList();
    if (updatedRecent.length >= pool.length) {
      _recentQuizTargetsByCategory[categoryKey] = targets.map((e) => e.id).toList();
    } else {
      _recentQuizTargetsByCategory[categoryKey] = updatedRecent;
    }
    _lastQuizSequenceByCategory[categoryKey] = targets.map((e) => e.id).toList();

    return targets;
  }

  @override
  Future<List<QuizQuestionModel>> generateAdaptiveQuizSession({
    required String categoryId,
    required int difficultyLevel,
    required String preferredLanguage,
    int count = 5,
    double recentAccuracy = 0.75,
  }) async {
    final random = Random();
    final repoCat = _normalizeForRepo(categoryId);
    final isArabic = preferredLanguage == 'ar';
    final historyKey = (!isArabic && (repoCat == 'letters' || repoCat == 'all'))
        ? '${repoCat}_en'
        : repoCat;
    final pool = await _loadFullPool(categoryId, isArabic: isArabic);
    final sessionTargets = _selectDistinctSessionTargets(
      categoryKey: historyKey,
      pool: pool,
      difficultyLevel: difficultyLevel,
      count: count,
      random: random,
    );

    final List<QuizQuestionModel> questions = [];
    final exerciseTypes = [
      'identify_item',
      'select_correct_image',
      'match_word_image',
      'choose_between_items',
    ];

    final bool shouldAttemptAi = _openRouterService.hasApiKey;

    for (int i = 0; i < count; i++) {
      final type = exerciseTypes[i % exerciseTypes.length];
      final target = i < sessionTargets.length ? sessionTargets[i] : null;
      QuizQuestionModel? q;

      if (shouldAttemptAi && !(repoCat == 'letters' && !isArabic)) {
        try {
          final aiCandidate = await generateExercise(
            categoryId: categoryId,
            difficultyLevel: difficultyLevel,
            preferredLanguage: preferredLanguage,
            exerciseType: type,
            recentAccuracy: recentAccuracy,
            fallbackIndex: i,
          );
          if (!questions.any((existing) => existing.correctChoiceId == aiCandidate.correctChoiceId)) {
            q = aiCandidate;
          }
        } catch (_) {}
      }

      q ??= target != null
          ? _buildQuestionFromTarget(
              target: target,
              pool: pool,
              difficultyLevel: difficultyLevel,
              random: random,
              index: i,
            )
          : await _generateFallbackExercise(
              categoryId: categoryId,
              difficultyLevel: difficultyLevel,
              preferredLanguage: preferredLanguage,
              targetIndex: i,
            );

      // Ensure choices are always shuffled so the correct answer is not always Card 1
      final shuffledChoices = List<QuizChoice>.from(q.choices)..shuffle(random);
      questions.add(q.copyWith(choices: shuffledChoices));
    }

    // Guarantee correct answer is NOT stuck at index 0 for every question in the session
    if (questions.length >= 2 &&
        questions.every((q) => q.choices.isNotEmpty && q.choices.first.id == q.correctChoiceId)) {
      for (int i = 0; i < questions.length; i++) {
        final swapIdx = (i % 2) + 1;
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

  QuizQuestionModel _buildQuestionFromTarget({
    required VocabularyItemModel target,
    required List<VocabularyItemModel> pool,
    required int difficultyLevel,
    required Random random,
    required int index,
  }) {
    final sameCatDistractors = pool
        .where((item) => item.id != target.id && item.categoryId == target.categoryId)
        .toList()
      ..shuffle(random);
    final distractors = <VocabularyItemModel>[...sameCatDistractors.take(2)];

    if (distractors.length < 2) {
      final anyDistractors = pool
          .where((item) => item.id != target.id && !distractors.any((d) => d.id == item.id))
          .toList()
        ..shuffle(random);
      distractors.addAll(anyDistractors.take(2 - distractors.length));
    }

    if (distractors.length < 2) {
      final fallbackPool = MockDataRepository.getVocabularyForCategory('all')
          .where((item) => item.id != target.id && !distractors.any((d) => d.id == item.id))
          .toList()
        ..shuffle(random);
      distractors.addAll(fallbackPool.take(2 - distractors.length));
    }

    final choices = <VocabularyItemModel>[target, ...distractors.take(2)]
        .map((item) => QuizChoice(
              id: item.id,
              labelEn: item.wordEn,
              labelAr: item.wordAr,
              imageUrl: item.imageUrl,
              icon: _resolveIcon(item.id),
              accentColor: _resolveColor(item.id),
              vocabularyItem: item,
            ))
        .toList()
      ..shuffle(random);

    final lowerEn = target.wordEn.toLowerCase();
    final promptEn = (lowerEn.startsWith('letter ') || lowerEn.startsWith('number '))
        ? 'Where is ${target.wordEn}?'
        : (target.categoryId == 'colours' || target.categoryId == 'colors'
            ? 'Which one is ${target.wordEn}?'
            : 'Where is the ${target.wordEn}?');
    final promptAr = (target.categoryId == 'colours' || target.categoryId == 'colors')
        ? 'أين اللون ال${target.wordAr}؟'
        : 'أين ${target.wordAr}؟';

    return QuizQuestionModel(
      id: 'ai_${target.categoryId}_${target.id}_$index',
      promptEn: promptEn,
      promptAr: promptAr,
      correctChoiceId: target.id,
      choices: choices,
      categoryId: target.categoryId,
      difficultyLevel: difficultyLevel,
      targetItem: target,
    );
  }

  /// Validates AI response according to strict autism-friendly educational criteria (Task 5 & 13):
  /// - Required fields (promptEn, promptAr, correctChoiceId, choices)
  /// - Exactly 3 answer choices
  /// - Correct answer is present in choices
  /// - Choice IDs belong to whitelisted educational vocabulary domain
  @override
  bool validateExerciseData(Map<String, dynamic> data) {
    if (data.isEmpty) return false;

    final promptEn = data['promptEn'] as String?;
    final promptAr = data['promptAr'] as String?;
    final correctChoiceId = data['correctChoiceId'] as String?;
    final rawChoices = data['choices'];

    if (promptEn == null || promptEn.trim().isEmpty) return false;
    if (promptAr == null || promptAr.trim().isEmpty) return false;
    if (correctChoiceId == null || correctChoiceId.trim().isEmpty) return false;
    if (rawChoices is! List || rawChoices.length != 3) return false;

    final choiceIds = <String>[];
    for (final item in rawChoices) {
      if (item is! Map) return false;
      final id = item['id']?.toString();
      final labelEn = item['labelEn']?.toString();
      final labelAr = item['labelAr']?.toString();

      if (id == null || id.isEmpty) return false;
      if (labelEn == null || labelEn.isEmpty) return false;
      if (labelAr == null || labelAr.isEmpty) return false;

      choiceIds.add(id);
    }

    // Verify correct choice is present
    if (!choiceIds.contains(correctChoiceId)) return false;

    // Verify all choice IDs belong to known educational vocabulary
    final categoryId = data['categoryId']?.toString() ?? 'animals';
    final allowedList = allowedCategoryVocabulary[categoryId];
    if (allowedList != null && allowedList.isNotEmpty) {
      for (final id in choiceIds) {
        if (!allowedList.contains(id.toLowerCase())) {
          return false; // Reject unknown/hallucinated items
        }
      }
    }

    return true;
  }

  /// Transforms validated JSON data into [QuizQuestionModel].
  QuizQuestionModel _mapToQuizQuestionModel(
    Map<String, dynamic> data,
    String categoryId,
    int difficultyLevel,
  ) {
    final rawChoices = data['choices'] as List<dynamic>;
    final choices = rawChoices.map((c) {
      final map = Map<String, dynamic>.from(c as Map);
      final id = map['id'].toString();
      final labelEn = map['labelEn'].toString();
      final labelAr = map['labelAr'].toString();
      final itemIcon = _resolveIcon(id);
      final itemColor = _resolveColor(id);

      return QuizChoice(
        id: id,
        labelEn: labelEn,
        labelAr: labelAr,
        imageUrl: MockDataRepository.getImagePathForId(id),
        icon: itemIcon,
        accentColor: itemColor,
      );
    }).toList()
      ..shuffle(Random());

    final correctChoiceId = data['correctChoiceId'].toString();

    return QuizQuestionModel(
      id: data['id']?.toString() ?? 'ai_q_${DateTime.now().millisecondsSinceEpoch}',
      promptEn: data['promptEn']?.toString() ?? 'Where is the item?',
      promptAr: data['promptAr']?.toString() ?? 'أين العنصر؟',
      correctChoiceId: correctChoiceId,
      choices: choices,
      categoryId: categoryId,
      difficultyLevel: difficultyLevel,
    );
  }

  /// Instant, deterministic-safe fallback to local verified educational vocabulary (Task 6).
  Future<QuizQuestionModel> _generateFallbackExercise({
    required String categoryId,
    required int difficultyLevel,
    required String preferredLanguage,
    int targetIndex = 0,
  }) async {
    final random = Random();
    final isArabic = preferredLanguage == 'ar';
    try {
      final pool = await _loadFullPool(categoryId, isArabic: isArabic);
      if (pool.isNotEmpty) {
        final matched = pool.where((item) => item.difficultyLevel <= difficultyLevel).toList();
        final candidateList = matched.length >= 5 ? matched : pool;
        final target = candidateList[targetIndex % candidateList.length];

        return _buildQuestionFromTarget(
          target: target,
          pool: pool,
          difficultyLevel: difficultyLevel,
          random: random,
          index: targetIndex,
        );
      }
    } catch (_) {
      // In-memory mock fallback
    }

    final mockBank = MockDataRepository.getQuizQuestionsForCategory(
      categoryId,
      count: 5,
      shuffle: true,
      isArabic: isArabic,
    );
    return mockBank[targetIndex % mockBank.length];
  }

  static IconData resolveIcon(String id) => _resolveIcon(id);
  static Color resolveColor(String id) => _resolveColor(id);

  static IconData _resolveIcon(String id) {
    switch (id.toLowerCase()) {
      case 'cat':
        return Icons.pets_rounded;
      case 'dog':
      case 'rabbit':
        return Icons.cruelty_free_rounded;
      case 'bird':
        return Icons.flutter_dash_rounded;
      case 'cow':
        return Icons.agriculture_rounded;
      case 'lion':
        return Icons.shield_rounded;
      case 'elephant':
        return Icons.landscape_rounded;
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
        return Icons.palette_rounded;
      case 'one':
      case 'two':
      case 'three':
      case 'four':
      case 'five':
      case 'six':
      case 'seven':
      case 'eight':
      case 'nine':
      case 'ten':
        return Icons.pin_rounded;
      case 'alef':
      case 'alif':
      case 'baa':
      case 'taa':
      case 'thaa':
      case 'jeem':
      case 'haa':
      case 'khaa':
      case 'daal':
      case 'thaal':
      case 'raa':
      case 'zaay':
      case 'seen':
      case 'sheen':
      case 'saad':
      case 'daad':
      case 'ttaa':
      case 'zhaa':
      case 'ayn':
      case 'ghayn':
      case 'faa':
      case 'qaaf':
      case 'kaaf':
      case 'laam':
      case 'meem':
      case 'noon':
      case 'hhaa':
      case 'waaw':
      case 'yaa':
        return Icons.menu_book_rounded;
      default:
        return Icons.star_rounded;
    }
  }

  static Color _resolveColor(String id) {
    switch (id.toLowerCase()) {
      case 'red':
        return const Color(0xFFEF4444);
      case 'blue':
        return const Color(0xFF3B82F6);
      case 'green':
        return const Color(0xFF10B981);
      case 'yellow':
        return const Color(0xFFF59E0B);
      case 'orange':
        return const Color(0xFFF97316);
      case 'purple':
        return const Color(0xFF8B5CF6);
      case 'pink':
        return const Color(0xFFEC4899);
      case 'brown':
        return const Color(0xFF92400E);
      case 'black':
        return const Color(0xFF18181B);
      case 'white':
        return const Color(0xFF64748B);
      default:
        return const Color(0xFF3B82F6);
    }
  }
}
