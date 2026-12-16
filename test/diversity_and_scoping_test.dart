import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:asd_learning_assistant/core/localization/app_localizations.dart';
import 'package:asd_learning_assistant/models/child_model.dart';
import 'package:asd_learning_assistant/models/user_model.dart';
import 'package:asd_learning_assistant/providers/auth_provider.dart';
import 'package:asd_learning_assistant/repositories/mock_data_repository.dart';
import 'package:asd_learning_assistant/repositories/quiz_repository.dart';
import 'package:asd_learning_assistant/repositories/user_repository.dart';
import 'package:asd_learning_assistant/screens/parent/child_selection_screen.dart';
import 'package:asd_learning_assistant/services/ai_adaptive_service.dart';
import 'package:asd_learning_assistant/services/local_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    LocalStorageService.resetForTesting();
    SharedPreferences.setMockInitialValues({});
    BaseQuizRepository.resetRotationHistoryForTesting();
    BaseAiAdaptiveService.resetRotationHistoryForTesting();
  });

  group('Per-Parent/Educator Child Scoping & Isolation', () {
    test('BaseUserRepository scopes children strictly to each parentId', () async {
      final repo = BaseUserRepository();

      await repo.saveUser(UserModel(
        userId: 'parent_a',
        email: 'parenta@test.com',
        role: 'parent',
        createdAt: DateTime.now(),
      ));
      await repo.saveUser(UserModel(
        userId: 'parent_b',
        email: 'parentb@test.com',
        role: 'educator',
        createdAt: DateTime.now(),
      ));
      await repo.saveUser(UserModel(
        userId: 'parent_empty',
        email: 'empty@test.com',
        role: 'parent',
        createdAt: DateTime.now(),
      ));

      await repo.addChildProfile(
        'parent_a',
        ChildModel(
          childId: 'c_layla',
          parentId: 'parent_a',
          name: 'Layla',
          createdAt: DateTime.now(),
        ),
      );
      await repo.addChildProfile(
        'parent_b',
        ChildModel(
          childId: 'c_yusuf',
          parentId: 'parent_b',
          name: 'Yusuf',
          createdAt: DateTime.now(),
        ),
      );

      final aChildren = await repo.getLinkedChildren('parent_a');
      expect(aChildren.map((c) => c.name).toList(), ['Layla']);

      final bChildren = await repo.getLinkedChildren('parent_b');
      expect(bChildren.map((c) => c.name).toList(), ['Yusuf']);

      final emptyChildren = await repo.getLinkedChildren('parent_empty');
      expect(emptyChildren, isEmpty);
    });

    testWidgets('ChildSelectionScreen renders empty state when authenticated user has no children',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final authProvider = AuthProvider();
      addTearDown(authProvider.dispose);
      await authProvider.signUp('newparent@test.com', 'password123', displayName: 'New Parent');

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: ChildSelectionScreen(authProvider: authProvider),
        ),
      );
      await tester.pumpAndSettle();

      // Must NOT show hardcoded Adam, Sara, or Omar
      expect(find.text('Adam'), findsNothing);
      expect(find.text('Sara'), findsNothing);
      expect(find.text('Omar'), findsNothing);
      expect(find.text('No child profiles added to your account yet'), findsOneWidget);
    });
  });

  group('Quiz Non-Repetition & Answer Position Diversity', () {
    test('BaseQuizRepository generates 5 unique questions per category and varies across consecutive quizzes', () async {
      final repo = BaseQuizRepository();
      for (final category in ['colours', 'letters', 'animals', 'numbers', 'all']) {
        final q1 = await repo.getQuizQuestionsForCategory(
          category,
          count: 5,
          maxDifficulty: 1,
          shuffle: true,
        );
        expect(q1.length, 5, reason: '$category quiz 1 must have 5 questions');
        expect(
          q1.map((q) => q.correctChoiceId).toSet().length,
          5,
          reason: '$category quiz 1 must not repeat any question',
        );

        // Answer must not always be card 0
        final firstQuizZeroCount =
            q1.where((q) => q.choices.first.id == q.correctChoiceId).length;
        expect(
          firstQuizZeroCount,
          lessThan(5),
          reason: '$category quiz 1 must not always put answer on card 1',
        );

        final q2 = await repo.getQuizQuestionsForCategory(
          category,
          count: 5,
          maxDifficulty: 1,
          shuffle: true,
        );
        expect(q2.length, 5, reason: '$category quiz 2 must have 5 questions');
        expect(
          q2.map((q) => q.correctChoiceId).toSet().length,
          5,
          reason: '$category quiz 2 must not repeat any question',
        );

        final seq1 = q1.map((q) => q.correctChoiceId).toList();
        final seq2 = q2.map((q) => q.correctChoiceId).toList();
        expect(
          seq2,
          isNot(equals(seq1)),
          reason: '$category consecutive quizzes must differ in sequence/variety',
        );

        if (category != 'animals') {
          // 10 colors, 28 letters, 10 numbers, 56 all -> zero overlap on 2nd quiz!
          expect(
            seq1.toSet().intersection(seq2.toSet()),
            isEmpty,
            reason: '$category 2nd quiz should pick completely unseen items',
          );
        }
      }
    });

    test('BaseAiAdaptiveService generates 5 unique questions and varies consecutive sessions', () async {
      final aiService = BaseAiAdaptiveService();
      for (final category in ['colours', 'letters', 'animals', 'numbers', 'all']) {
        final s1 = await aiService.generateAdaptiveQuizSession(
          categoryId: category,
          difficultyLevel: 1,
          preferredLanguage: 'ar',
          count: 5,
        );
        expect(s1.length, 5, reason: '$category AI session 1 must have 5 questions');
        expect(
          s1.map((q) => q.correctChoiceId).toSet().length,
          5,
          reason: '$category AI session 1 must have 5 unique targets',
        );
        expect(
          s1.where((q) => q.choices.first.id == q.correctChoiceId).length,
          lessThan(5),
          reason: '$category AI session 1 must not always put answer first',
        );

        final s2 = await aiService.generateAdaptiveQuizSession(
          categoryId: category,
          difficultyLevel: 1,
          preferredLanguage: 'ar',
          count: 5,
        );
        expect(s2.length, 5);
        expect(s2.map((q) => q.correctChoiceId).toSet().length, 5);
        expect(
          s2.map((q) => q.correctChoiceId).toList(),
          isNot(equals(s1.map((q) => q.correctChoiceId).toList())),
          reason: '$category consecutive AI quiz sessions must differ',
        );
      }
    });
  });

  group('Matching Game & Color Assets Verification', () {
    test('BaseAiAdaptiveService.generateMatchingGameRound varies pairs across consecutive Level 1 rounds', () async {
      final aiService = BaseAiAdaptiveService();
      final round1 = await aiService.generateMatchingGameRound(
        categoryId: 'animals',
        difficultyLevel: 1,
        preferredLanguage: 'ar',
      );
      final round2 = await aiService.generateMatchingGameRound(
        categoryId: 'animals',
        difficultyLevel: 1,
        preferredLanguage: 'ar',
      );

      final pairs1 = round1.cards.map((c) => c.pairId).toSet();
      final pairs2 = round2.cards.map((c) => c.pairId).toSet();
      expect(pairs1.length, 2);
      expect(pairs2.length, 2);
      expect(pairs1.intersection(pairs2), isEmpty);
    });

    test('All 10 solid color square image assets exist', () {
      const expected = [
        'color_red.jpg',
        'color_blue.jpg',
        'color_green.jpg',
        'color_yellow.jpg',
        'color_orange.jpg',
        'color_purple.jpg',
        'color_pink.jpg',
        'color_brown.jpg',
        'color_black.jpg',
        'color_white.jpg',
      ];
      for (final file in expected) {
        expect(File('assets/images/$file').existsSync(), isTrue, reason: '$file must exist');
      }
    });
  });

  group('Arabic vs English Letters Separation Verification', () {
    test('MockDataRepository separates 26 English letters and 28 Arabic letters cleanly', () {
      final enLetters = MockDataRepository.getVocabularyForCategory('letters', isArabic: false);
      final arLetters = MockDataRepository.getVocabularyForCategory('letters', isArabic: true);

      expect(enLetters.length, 26);
      expect(enLetters.every((i) => MockDataRepository.isEnglishLetterId(i.id)), isTrue);
      expect(enLetters.first.wordEn, 'Letter A');
      expect(enLetters.last.wordEn, 'Letter Z');

      expect(arLetters.length, 28);
      expect(arLetters.every((i) => MockDataRepository.isArabicLetterId(i.id)), isTrue);
      expect(arLetters.first.wordAr, 'أَلِف');
      expect(arLetters.last.wordAr, 'يَاء');
    });

    test('Quizzes and Matching Game generate pure English letters for en and pure Arabic letters for ar', () async {
      final quizRepo = BaseQuizRepository();
      final aiService = BaseAiAdaptiveService();

      final enQuiz = await quizRepo.getQuizQuestionsForCategory('letters', count: 5, isArabic: false);
      final arQuiz = await quizRepo.getQuizQuestionsForCategory('letters', count: 5, isArabic: true);
      expect(enQuiz.length, 5);
      expect(enQuiz.every((q) => MockDataRepository.isEnglishLetterId(q.correctChoiceId)), isTrue);
      expect(arQuiz.length, 5);
      expect(arQuiz.every((q) => MockDataRepository.isArabicLetterId(q.correctChoiceId)), isTrue);

      final enMatch = await aiService.generateMatchingGameRound(
        categoryId: 'letters',
        difficultyLevel: 2,
        preferredLanguage: 'en',
      );
      final arMatch = await aiService.generateMatchingGameRound(
        categoryId: 'letters',
        difficultyLevel: 2,
        preferredLanguage: 'ar',
      );
      expect(enMatch.cards.every((c) => MockDataRepository.isEnglishLetterId(c.pairId)), isTrue);
      expect(arMatch.cards.every((c) => MockDataRepository.isArabicLetterId(c.pairId)), isTrue);
    });
  });
}
