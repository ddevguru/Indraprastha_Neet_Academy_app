import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/access/content_access.dart';
import '../../core/network/resilient_http_client.dart';
import '../../core/providers/app_state.dart';
import '../../core/services/completed_attempt_store.dart';
import '../../core/services/incorrect_pdf_service.dart';
import '../../core/services/onboarding_checklist_service.dart';
import '../../core/services/attempt_draft_store.dart';
import '../onboarding/onboarding_checklist_widget.dart';
import '../../models/app_models.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/fast_network_image.dart';
import '../../core/utils/drive_image_url.dart';
import 'test_performance_analytics_screen.dart';
import '../../core/utils/question_fields.dart';
import '../../widgets/content_lock.dart';
import '../../widgets/paginated_answer_review.dart';
import '../../core/constants/api_constants.dart';
import '../../widgets/question_report_dialog.dart';

num? _asNum(dynamic value) {
  if (value is num) return value;
  if (value is String) return num.tryParse(value);
  return null;
}

String _formatTestScoreLabel(Map<String, dynamic> test) {
  final score = _asNum(test['last_score']);
  if (score == null) return '--';
  final qCount = _asNum(test['question_count'])?.toInt() ?? (test['questions'] as List?)?.length;
  final marks = qCount != null && qCount > 0 ? qCount * 4 : ((_asNum(test['marks']) ?? 720).toInt());
  return '${score.toInt()} / $marks';
}

String _normalizedTestCategory(Map<String, dynamic> test) {
  final categoryType = (test['category_type']?.toString() ?? '').toLowerCase().trim();
  if (categoryType == 'subject') return 'subject';
  if (categoryType == 'chapter') return 'chapter';
  if (categoryType == 'grand') return 'grand';

  final category = (test['category']?.toString() ?? '').toLowerCase().trim();
  final title = (test['title']?.toString() ?? '').toLowerCase().trim();
  final topic = (test['topic']?.toString() ?? '').toLowerCase().trim();
  final subject = (test['subject']?.toString() ?? '').toLowerCase().trim();

  // 1. Title acronyms and keywords check (e.g. TST 01, ST-02, CT 01, GT 05)
  final titleIsSubject = RegExp(
    r'^(tst|st|sub|subject)[-_\s0-9:]|\b(tst|st|subject|sub-test|sub\s+test|subjectwise|subject-wise)\b',
    caseSensitive: false,
  ).hasMatch(title);

  final titleIsChapter = RegExp(
    r'^(ct|chapter)[-_\s0-9:]|\b(ct|chapter|chapterwise|chapter-wise)\b',
    caseSensitive: false,
  ).hasMatch(title);

  final titleIsGrand = RegExp(
    r'^(gt|flt|fmt|grand)[-_\s0-9:]|\b(gt|grand|full\s*syllabus|flt|fmt|full\s*mock)\b',
    caseSensitive: false,
  ).hasMatch(title);

  if (titleIsSubject && !titleIsGrand) return 'subject';
  if (titleIsChapter && !titleIsGrand) return 'chapter';
  if (titleIsGrand && !titleIsSubject) return 'grand';

  // 2. Explicit DB category check
  if (category.isNotEmpty) {
    if (category.contains('subject') ||
        category.contains('tst') ||
        RegExp(r'\b(st|tst)\b', caseSensitive: false).hasMatch(category)) {
      return 'subject';
    }
    if (category.contains('chapter') ||
        category.contains('ct') ||
        RegExp(r'\bct\b', caseSensitive: false).hasMatch(category)) {
      return 'chapter';
    }
    if (category.contains('grand') ||
        category.contains('gt') ||
        category.contains('full syllabus') ||
        RegExp(r'\bgt\b', caseSensitive: false).hasMatch(category)) {
      return 'grand';
    }
  }

  // 3. Search full text (category + title + topic + subject)
  final fullText = '$category $title $topic $subject';
  if (RegExp(r'\b(tst|st|subject|sub-test|sub\s+test|subjectwise)\b', caseSensitive: false)
      .hasMatch(fullText)) {
    return 'subject';
  }
  if (RegExp(r'\b(ct|chapter|chapterwise)\b', caseSensitive: false)
      .hasMatch(fullText)) {
    return 'chapter';
  }
  if (RegExp(r'\b(gt|grand|full\s*syllabus|flt|fmt)\b', caseSensitive: false)
      .hasMatch(fullText)) {
    return 'grand';
  }

  return 'grand';
}

String _displayCategory(Map<String, dynamic> test) {
  final cat = (test['category']?.toString() ?? '').trim();
  final norm = _normalizedTestCategory(test);

  if (cat.isNotEmpty && cat.toLowerCase() != 'grand test') {
    return cat;
  }

  return switch (norm) {
    'subject' => 'Subject test',
    'chapter' => 'Chapter test',
    _ => 'Grand test',
  };
}

List<Map<String, dynamic>> _questionsForReview({
  required List<Map<String, dynamic>> questions,
  Map<String, dynamic>? submitResponse,
}) {
  final enriched =
      submitResponse?['questionsWithExplanations'] as List<dynamic>?;
  if (enriched != null && enriched.isNotEmpty) {
    final byId = {for (final q in questions) q['id']: q};
    return List<Map<String, dynamic>>.from(
      enriched.map((e) {
        final merged = Map<String, dynamic>.from(e as Map);
        final original = byId[merged['id']];
        if (original != null &&
            !hasQuestionImage(merged) &&
            hasQuestionImage(original)) {
          merged['question_image_link'] = original['question_image_link'];
          merged['question_image_drive_file_id'] =
              original['question_image_drive_file_id'];
          merged['question_image_drive_folder_id'] =
              original['question_image_drive_folder_id'];
        }
        return merged;
      }),
    );
  }
  return questions;
}

int? _scoreFromSubmitResponse(Map<String, dynamic>? response) {
  if (response == null) return null;
  final attempt = response['attempt'];
  if (attempt is Map) {
    final score = _asNum(attempt['score']);
    if (score != null) return score.toInt();
  }
  final ai = response['aiAnalytics'];
  if (ai is Map) {
    final score = _asNum(ai['score']);
    if (score != null) return score.toInt();
  }
  return null;
}

double? _accuracyFromSubmitResponse(Map<String, dynamic>? response) {
  if (response == null) return null;
  final analytics = response['analytics'];
  if (analytics is Map) {
    final accuracy = _asNum(analytics['overall_accuracy']);
    if (accuracy != null) return accuracy.toDouble();
  }
  return null;
}

Widget _buildQuestionImage(String rawUrl, {String title = 'Question Image'}) {
  return FastNetworkImage(
    url: rawUrl,
    width: double.infinity,
    height: 220,
    fit: BoxFit.contain,
    thumbWidth: 900,
    borderRadius: BorderRadius.circular(AppRadii.md),
    enableZoom: true,
    showZoomBadge: true,
    zoomTitle: title,
  );
}


class TestsScreen extends ConsumerStatefulWidget {
  const TestsScreen({super.key});

  @override
  ConsumerState<TestsScreen> createState() => _TestsScreenState();
}

class _TestsScreenState extends ConsumerState<TestsScreen> {
  late final Future<List<Map<String, dynamic>>> _testsFuture;
  String? _activeFilter;

  static const _filters = [
    'Grand tests',
    'Subject tests',
    'Chapter tests',
    'Upcoming',
    'Completed',
  ];

  @override
  void initState() {
    super.initState();
    _testsFuture = ref.read(contentRepositoryProvider).fetchTests();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(completeOnboardingStep(
        ref,
        OnboardingChecklistStep.takeFirstTest,
      ));
    });
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> tests) {
    if (_activeFilter == null) return tests;
    return tests.where((t) {
      final category = _normalizedTestCategory(t);
      final isCompleted = _isTestCompleted(t);
      return switch (_activeFilter) {
        'Grand tests' => category == 'grand',
        'Subject tests' => category == 'subject',
        'Chapter tests' => category == 'chapter',
        'Upcoming' => !isCompleted,
        'Completed' => isCompleted,
        _ => true,
      };
    }).toList();
  }

  void _reloadTests() {
    setState(() {
      _testsFuture = ref.read(contentRepositoryProvider).fetchTests();
    });
  }

  bool _isTestCompleted(Map<String, dynamic> test) {
    return isTruthyCompletionFlag(test['is_completed']);
  }

  String _sectionTitle() {
    return switch (_activeFilter) {
      'Grand tests' => 'Grand tests',
      'Subject tests' => 'Subject tests',
      'Chapter tests' => 'Chapter tests',
      'Upcoming' => 'Upcoming tests',
      'Completed' => 'Completed tests',
      _ => 'All tests',
    };
  }

  String _sectionSubtitle() {
    return switch (_activeFilter) {
      'Grand tests' => 'Full-syllabus grand mock tests.',
      'Subject tests' => 'Subject-wise mock tests.',
      'Chapter tests' => 'Chapter-wise tests for focused practice.',
      'Upcoming' => 'Tests you have not attempted yet.',
      'Completed' => 'Review your submitted tests and scores.',
      _ => 'Grand tests, subject tests, chapter tests, and more.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final hasSubscription =
        ref.watch(appUiControllerProvider).hasActiveSubscription ||
            (ref.watch(authBlocProvider).state.user?.hasActiveSubscription ??
                false);
    return SingleChildScrollView(
      padding: mobileScrollPadding(context),
      child: CenteredContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              title: 'Test series',
              subtitle:
                  'Grand tests, subject tests, chapter tests, upcoming, and completed.',
            ),
            if (!hasSubscription) ...[
              const SizedBox(height: AppSpacing.md),
              const FreePreviewBanner(),
            ],
            const SizedBox(height: AppSpacing.lg),
            const SearchBarWidget(
                hint: 'Search mocks, subject tests, and chapters'),
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: _filters
                  .map(
                    (label) => _FilterChip(
                      label: label,
                      selected: _activeFilter == label,
                      onTap: () => setState(() {
                        _activeFilter = _activeFilter == label ? null : label;
                      }),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: _sectionTitle(),
              subtitle: _sectionSubtitle(),
            ),
            const SizedBox(height: AppSpacing.md),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _testsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SkeletonLoader(cardCount: 4);
                }
                if (snapshot.hasError) {
                  return EmptyStateWidget(
                    title: 'Unable to load tests',
                    subtitle: snapshot.error.toString(),
                    icon: Icons.error_outline_rounded,
                  );
                }
                final allTests = snapshot.data ?? const [];
                final tests = _applyFilter(allTests);
                if (allTests.isEmpty) {
                  return const EmptyStateWidget(
                    title: 'No tests yet',
                    subtitle:
                        'Available test series will appear here.',
                    icon: Icons.assignment_rounded,
                  );
                }
                if (tests.isEmpty) {
                  return EmptyStateWidget(
                    title:
                        'No ${_activeFilter?.toLowerCase() ?? 'tests'} found',
                    subtitle:
                        'No tests currently available for this category.',
                    icon: Icons.filter_list_rounded,
                  );
                }
                return Column(
                  children: tests.asMap().entries.map(
                    (entry) {
                      final index = allTests.indexWhere(
                        (t) => '${t['id']}' == '${entry.value['id']}',
                      );
                      final testIndex = index < 0 ? entry.key : index;
                      final locked = !ContentAccess.isTestUnlocked(
                        index: testIndex,
                        hasActiveSubscription: hasSubscription,
                      );
                      final t = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: TestCard(
                          locked: locked,
                          test: TestItem(
                            id: '${t['id']}',
                            title: t['title']?.toString() ?? 'Test',
                            category: _displayCategory(t),
                            durationMinutes:
                                (t['duration_minutes'] as num?)?.toInt() ?? 180,
                            marks: (t['marks'] as num?)?.toInt() ?? 720,
                            questions:
                                (t['question_count'] as num?)?.toInt() ?? 180,
                            syllabusCoverage:
                                t['syllabus_coverage']?.toString() ?? '',
                            scheduleLabel:
                                t['schedule_label']?.toString() ?? '',
                            completed: _isTestCompleted(t),
                            scoreLabel: _formatTestScoreLabel(t),
                          ),
                          onTap: () => ContentAccess.handleTap(
                            context: context,
                            locked: locked,
                            onUnlocked: () async {
                              await context.push('/tests/detail/${t['id']}');
                              _reloadTests();
                            },
                          ),
                        ),
                      );
                    },
                  ).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class TestDetailScreen extends ConsumerStatefulWidget {
  const TestDetailScreen({
    super.key,
    required this.testId,
  });

  final int testId;

  @override
  ConsumerState<TestDetailScreen> createState() => _TestDetailScreenState();
}

class _TestDetailScreenState extends ConsumerState<TestDetailScreen> {
  bool _paywallHandled = false;

  @override
  Widget build(BuildContext context) {
    final hasSubscription =
        ref.watch(appUiControllerProvider).hasActiveSubscription ||
            (ref.watch(authBlocProvider).state.user?.hasActiveSubscription ??
                false);
    final repo = ref.read(contentRepositoryProvider);
    final accessFuture = repo.fetchTests().then((tests) {
      final ids = tests.map((t) => '${t['id']}').toList();
      return ContentAccess.isTestIdUnlocked(
        testId: '${widget.testId}',
        orderedIds: ids,
        hasActiveSubscription: hasSubscription,
      );
    });
    final future = repo.fetchTestQuestions(widget.testId);
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([future, accessFuture]),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        final unlocked = snapshot.data?[1] as bool? ?? hasSubscription;
        if (!unlocked) {
          if (!_paywallHandled) {
            _paywallHandled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) return;
              ContentAccess.openSubscriptions(context);
              context.pop();
            });
          }
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final testData = snapshot.data?[0] as Map<String, dynamic>?;
        final test =
            Map<String, dynamic>.from(testData?['test'] as Map? ?? const {});
        return Scaffold(
          appBar: AppBar(title: Text(test['title']?.toString() ?? 'Test')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: CenteredContent(
              maxWidth: 960,
              child: SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(test['subject']?.toString() ?? '',
                        style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: AppSpacing.sm),
                    Text(test['title']?.toString() ?? '',
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: [
                        Expanded(
                          child: StatCard(
                            title: 'Duration',
                            value: '${test['duration_minutes'] ?? 180} min',
                            subtitle: 'Set by admin',
                            icon: Icons.schedule_rounded,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: StatCard(
                            title: 'Questions',
                            value: '${test['question_count'] ?? 0}',
                            subtitle: '${test['marks'] ?? 0} marks',
                            icon: Icons.help_outline_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Builder(
                      builder: (context) {
                        final userId = ref.read(authBlocProvider).state.user?.mobileNumber;
                        final completedStore = CompletedAttemptStore(
                          ref.read(sharedPreferencesProvider),
                          userId: userId,
                        );
                        final isCompleted = completedStore.isTestCompleted(widget.testId) ||
                            isTruthyCompletionFlag(test['is_completed']);
                        return PrimaryButton(
                          label: isCompleted ? 'View Results & Review' : 'Start test',
                          expanded: true,
                          icon: isCompleted
                              ? Icons.fact_check_rounded
                              : Icons.play_arrow_rounded,
                          onPressed: () async {
                            final submitted = await context
                                .push<bool>('/tests/result/${widget.testId}');
                            if (submitted == true && context.mounted) {
                              context.pop(true);
                            }
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class TestResultScreen extends ConsumerStatefulWidget {
  const TestResultScreen({
    super.key,
    required this.testId,
  });

  final int testId;

  @override
  ConsumerState<TestResultScreen> createState() => _TestResultScreenState();
}

class _TestResultScreenState extends ConsumerState<TestResultScreen> {
  int _index = 0;
  int _timeLeft = 0;
  bool _submitted = false;
  bool _submitting = false;
  bool _draftRestored = false;
  Map<String, dynamic>? _submitResponse;
  final Map<int, String> _answers = {};
  late final Future<Map<String, dynamic>> _attemptFuture;
  Timer? _timer;
  late final PageController _pageController;
  double _fontSize = 16.0;

  void _updateFontSize(double val) {
    setState(() => _fontSize = val);
    SharedPreferences.getInstance().then((prefs) {
      prefs.setDouble('app_content_font_size', val);
    });
  }

  String? get _userId => ref.read(authBlocProvider).state.user?.mobileNumber;

  AttemptDraftStore get _draftStore =>
      AttemptDraftStore(ref.read(sharedPreferencesProvider), userId: _userId);

  CompletedAttemptStore get _completedStore =>
      CompletedAttemptStore(ref.read(sharedPreferencesProvider), userId: _userId);

  void _restoreDraftIfNeeded() {
    if (_draftRestored) return;

    // Check if test was ALREADY completed
    final completed = _completedStore.loadCompletedTest(widget.testId);
    if (completed != null) {
      _submitted = true;
      final savedAnswers = completed['answers'];
      if (savedAnswers is Map) {
        savedAnswers.forEach((key, value) {
          final idx = int.tryParse(key.toString());
          if (idx != null && value != null) {
            _answers[idx] = value.toString();
          }
        });
      }
      if (completed['submitResponse'] is Map) {
        _submitResponse = Map<String, dynamic>.from(
          completed['submitResponse'] as Map,
        );
      }
      _draftRestored = true;
      return;
    }

    final draft = _draftStore.loadTestDraft(widget.testId);
    if (draft == null) {
      _draftRestored = true;
      return;
    }
    final savedIndex = (draft['index'] as num?)?.toInt();
    final savedTime = (draft['timeLeft'] as num?)?.toInt();
    final savedAnswers = draft['answers'];
    if (savedIndex != null) _index = savedIndex;
    if (savedTime != null && savedTime > 0) _timeLeft = savedTime;
    if (savedAnswers is Map) {
      savedAnswers.forEach((key, value) {
        final idx = int.tryParse(key.toString());
        if (idx != null && value != null) {
          _answers[idx] = value.toString();
        }
      });
    }
    _draftRestored = true;
  }

  Future<void> _persistDraft() async {
    if (_submitted) return;
    await _draftStore.saveTestDraft(widget.testId, {
      'index': _index,
      'timeLeft': _timeLeft,
      'answers': _answers.map((k, v) => MapEntry('$k', v)),
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _autoSubmitTest({
    required List<Map<String, dynamic>> questions,
    required Map<String, dynamic> test,
  }) async {
    if (_submitted || _submitting) return;
    setState(() => _submitting = true);
    int correct = 0;
    int wrong = 0;
    int unattempted = 0;
    for (var i = 0; i < questions.length; i++) {
      final marked = _answers[i];
      final actual = questions[i]['correct_option']?.toString().trim().toUpperCase() ?? '';
      if (marked == null || marked.toString().trim().isEmpty) {
        unattempted++;
      } else if (marked.toString().trim().toUpperCase() == actual) {
        correct++;
      } else {
        wrong++;
      }
    }
    final score = (correct * 4) - (wrong * 1);
    final attempted = correct + wrong;
    final accuracy = attempted == 0 ? 0.0 : (correct / attempted) * 100;
    try {
      final userAnswersList = _answers.entries.map((e) {
        final qIdx = e.key;
        final qId = (qIdx >= 0 && qIdx < questions.length) ? questions[qIdx]['id'] : null;
        return {
          'questionId': qId,
          'selectedOption': e.value,
        };
      }).toList();

      final res = await ref.read(contentRepositoryProvider).submitTestAttempt(
        testId: widget.testId,
        score: score,
        accuracy: accuracy,
        correctCount: correct,
        wrongCount: wrong,
        unattemptedCount: unattempted,
        userAnswers: userAnswersList,
      );
      if (!mounted) return;

      // Log activity to Streaks
      await _logTestActivity(questions.length, score, accuracy);

      await _completedStore.saveCompletedTest(widget.testId, {
        'testId': widget.testId,
        'answers': _answers.map((k, v) => MapEntry('$k', v)),
        'score': score,
        'accuracy': accuracy,
        'correctCount': correct,
        'wrongCount': wrong,
        'unattemptedCount': unattempted,
        'submitResponse': res,
      });
      await _draftStore.clearTestDraft(widget.testId);
      setState(() {
        _submitted = true;
        _submitResponse = res;
      });
    } catch (e) {
      if (!mounted) return;
      final fallbackRes = _buildLocalSubmitResponse(questions: questions, test: test);
      await _completedStore.saveCompletedTest(widget.testId, {
        'testId': widget.testId,
        'answers': _answers.map((k, v) => MapEntry('$k', v)),
        'score': score,
        'accuracy': accuracy,
        'correctCount': correct,
        'wrongCount': wrong,
        'unattemptedCount': unattempted,
        'submitResponse': fallbackRes,
      });
      setState(() {
        _submitted = true;
        _submitResponse = fallbackRes;
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _logTestActivity(int totalQuestions, int score, double accuracy) async {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final token = prefs.getString('auth_token') ?? '';

      await ResilientHttpClient.instance.post(
        Uri.parse('$baseUrl/streaks/log-activity'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'activityType': 'test',
          'activityCount': totalQuestions,
          'durationMinutes': 180, // Standard test duration
          'metadata': {
            'testId': widget.testId,
            'score': score,
            'accuracy': accuracy.toStringAsFixed(1),
          },
        }),
        timeout: const Duration(seconds: 10),
      );
    } catch (e) {
      // Silently fail - activity logging is non-critical
    }
  }

  Map<String, dynamic> _buildLocalSubmitResponse({
    required List<Map<String, dynamic>> questions,
    required Map<String, dynamic> test,
  }) {
    int correct = 0;
    int wrong = 0;
    int unattempted = 0;
    for (var i = 0; i < questions.length; i++) {
      final marked = _answers[i];
      final actual =
          questions[i]['correct_option']?.toString().trim().toUpperCase() ?? '';
      if (marked == null || marked.toString().trim().isEmpty) {
        unattempted++;
      } else if (marked.toString().trim().toUpperCase() == actual) {
        correct++;
      } else {
        wrong++;
      }
    }
    final score = (correct * 4) - (wrong * 1);
    final attempted = correct + wrong;
    final accuracy = attempted == 0 ? 0.0 : (correct / attempted) * 100;
    return {
      'attempt': {
        'score': score,
      },
      'analytics': {
        'overall_accuracy': accuracy,
        'correct_count': correct,
        'wrong_count': wrong,
        'unattempted_count': unattempted,
      },
      'donut': {
        'correct': correct,
        'wrong': wrong,
        'unattempted': unattempted,
      },
      'insights': const <Map<String, dynamic>>[],
    };
  }

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      final saved = prefs.getDouble('app_content_font_size');
      if (saved != null && mounted) {
        setState(() => _fontSize = saved);
      }
    });
    _pageController = PageController(initialPage: _index);
    final repo = ref.read(contentRepositoryProvider);
    _attemptFuture =
        repo.fetchTestQuestions(widget.testId).then((data) {
      final questions = List<Map<String, dynamic>>.from(
        data['questions'] as List<dynamic>? ?? const [],
      );
      unawaited(
        warmImageCacheUrls(
          questions
              .map((q) => questionImageRawUrl(q))
              .where((url) => url.isNotEmpty),
          thumbWidth: 700,
          maxItems: 12,
        ),
      );
      return data;
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _timer?.cancel();
    if (!_submitted) {
      unawaited(_persistDraft());
    }
    super.dispose();
  }

  void _goToPage(int page, int totalQuestions) {
    if (page < 0 || page >= totalQuestions) return;
    setState(() => _index = page);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        page,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<bool> _handleBack() async {
    if (_submitted) {
      if (mounted) context.pop(true);
      return false;
    }
    await _persistDraft();
    if (mounted) context.pop(false);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_handleBack());
      },
      child: FutureBuilder<Map<String, dynamic>>(
      future: _attemptFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Test')),
            body: Center(
              child: EmptyStateWidget(
                title: 'Unable to load questions',
                subtitle: snapshot.error.toString(),
                icon: Icons.wifi_off_rounded,
              ),
            ),
          );
        }
        final test = Map<String, dynamic>.from(
            snapshot.data?['test'] as Map? ?? const {});
        final questions = List<Map<String, dynamic>>.from(
          snapshot.data?['questions'] as List<dynamic>? ?? const [],
        );
        if (!_draftRestored && questions.isNotEmpty) {
          _restoreDraftIfNeeded();
          if (_timeLeft == 0) {
            _timeLeft =
                ((test['duration_minutes'] as num?)?.toInt() ?? 180) * 60;
          }
        }
        if (!_submitted && _timer == null) {
          _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
            if (!mounted || _submitted) {
              timer.cancel();
              return;
            }
            if (_timeLeft <= 0) {
              timer.cancel();
              unawaited(_autoSubmitTest(questions: questions, test: test));
              return;
            }
            setState(() => _timeLeft--);
          });
        }
        if (questions.isEmpty) {
          return const Scaffold(
            body: Center(
              child: EmptyStateWidget(
                title: 'No questions in this test',
                subtitle: 'No questions added to this test yet.',
                icon: Icons.help_outline_rounded,
              ),
            ),
          );
        }
        if (_submitted) {
          final response = _submitResponse ??
              _buildLocalSubmitResponse(
                questions: questions,
                test: test,
              );
          final perfData = response['performance_analysis'] is Map
              ? Map<String, dynamic>.from(response['performance_analysis'] as Map)
              : (response['performanceAnalysis'] is Map
                  ? Map<String, dynamic>.from(response['performanceAnalysis'] as Map)
                  : null);

          void handleReviewAnswers() {
            final reviewQuestions = _questionsForReview(
              questions: questions,
              submitResponse: response,
            );
            final marks = questions.length * 4;
            final testSubject = test['subject']?.toString().trim();
            final testTopic = (test['topic'] ?? test['chapter'] ?? test['title'])?.toString().trim();
            final items = List.generate(
              reviewQuestions.length,
              (i) {
                final q = Map<String, dynamic>.from(reviewQuestions[i]);
                final currentSubj = q['subject']?.toString().trim();
                final currentTop = (q['topic'] ?? q['chapter'])?.toString().trim();
                if ((currentSubj == null || currentSubj.isEmpty) && testSubject != null && testSubject.isNotEmpty) {
                  q['subject'] = testSubject;
                }
                if ((currentTop == null || currentTop.isEmpty) && testTopic != null && testTopic.isNotEmpty) {
                  q['topic'] = testTopic;
                }
                return AnswerReviewEntry.fromAbcdMap(
                  question: q,
                  index: i,
                  selectedOption: _answers[i],
                );
              },
            );
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => PaginatedAnswerReviewScreen(
                  title: 'Review Answers',
                  items: items,
                  score: _scoreFromSubmitResponse(response),
                  totalMarks: marks,
                  accuracy: _accuracyFromSubmitResponse(response),
                ),
              ),
            );
          }

          void handleDownloadPdf() {
            final reviewQuestions = _questionsForReview(
              questions: questions,
              submitResponse: response,
            );
            final testSubject = test['subject']?.toString().trim();
            final testTopic = (test['topic'] ?? test['chapter'] ?? test['title'])?.toString().trim();
            final items = List.generate(
              reviewQuestions.length,
              (i) {
                final q = Map<String, dynamic>.from(reviewQuestions[i]);
                final currentSubj = q['subject']?.toString().trim();
                final currentTop = (q['topic'] ?? q['chapter'])?.toString().trim();
                if ((currentSubj == null || currentSubj.isEmpty) && testSubject != null && testSubject.isNotEmpty) {
                  q['subject'] = testSubject;
                }
                if ((currentTop == null || currentTop.isEmpty) && testTopic != null && testTopic.isNotEmpty) {
                  q['topic'] = testTopic;
                }
                return AnswerReviewEntry.fromAbcdMap(
                  question: q,
                  index: i,
                  selectedOption: _answers[i],
                );
              },
            );
            IncorrectPdfService.downloadFromReviewEntries(
              context: context,
              title: test['title']?.toString() ?? 'Test Result',
              entries: items,
            );
          }

          return TestPerformanceAnalyticsScreen(
            testId: widget.testId,
            preloadedData: perfData,
            onReviewAnswers: handleReviewAnswers,
            onDownloadPdf: handleDownloadPdf,
          );
        }

        // ── Active Test: swipeable PageView ──────────────────────────────
        return Scaffold(
          appBar: AppBar(
            title: Text(test['title']?.toString() ?? 'Test Attempt'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 14, top: 14),
                child: Text(
                  '${(_timeLeft ~/ 60).toString().padLeft(2, '0')}:${(_timeLeft % 60).toString().padLeft(2, '0')}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              FontSizeAdjusterBar(
                fontSize: _fontSize,
                onChanged: _updateFontSize,
              ),
              // ── Progress indicator ─────────────────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    Text(
                      'Q ${_index + 1} / ${questions.length}',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (_index + 1) / questions.length,
                          minHeight: 5,
                          backgroundColor: AppColors.border,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.primary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Swipeable questions ────────────────────────────────────
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  onPageChanged: (page) {
                    setState(() => _index = page);
                    unawaited(_persistDraft());
                  },
                  itemCount: questions.length,
                  itemBuilder: (context, idx) {
                    final qItem = questions[idx];
                    final selectedOpt = _answers[idx];
                    final qOptions = readQuestionOptions(qItem);
                    final qOptionImages = readQuestionOptionImages(qItem);
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: CenteredContent(
                        maxWidth: 980,
                        child: SurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Q ${idx + 1}/${questions.length}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              buildQuestionTextBlock(
                                context,
                                qItem,
                                style: questionContentTextStyle(
                                  context,
                                  fontSize: _fontSize + 2.0,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (hasQuestionImage(qItem)) ...[
                                const SizedBox(height: AppSpacing.md),
                                _buildQuestionImage(
                                  questionImageRawUrl(qItem),
                                  title: 'Question Diagram',
                                ),
                              ],
                              const SizedBox(height: AppSpacing.lg),
                              ...qOptions.entries.map(
                                (e) => Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: AppSpacing.sm),
                                  child: OutlinedButton(
                                    onPressed: _submitted
                                        ? null
                                        : () {
                                            setState(
                                                () => _answers[idx] = e.key);
                                            unawaited(_persistDraft());
                                          },
                                    style: OutlinedButton.styleFrom(
                                      minimumSize:
                                          const Size.fromHeight(52),
                                      backgroundColor: selectedOpt == e.key
                                          ? AppColors.indigoSoft
                                          : Theme.of(context).cardColor,
                                      side: BorderSide(
                                        color: selectedOpt == e.key
                                            ? AppColors.indigo
                                            : AppColors.border,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                            AppRadii.md),
                                      ),
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            if (e.value.isNotEmpty)
                                              Text(
                                                e.value,
                                                style: questionContentTextStyle(
                                                  context,
                                                  fontSize: _fontSize,
                                                  fontWeight: selectedOpt == e.key
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: selectedOpt == e.key
                                                      ? AppColors.primaryDark
                                                      : Theme.of(context)
                                                          .colorScheme
                                                          .onSurface,
                                                ),
                                              ),
                                            if (qOptionImages[e.key] != null &&
                                                qOptionImages[e.key]!.isNotEmpty) ...[
                                              if (e.value.isNotEmpty) const SizedBox(height: 8),
                                              ClipRRect(
                                                borderRadius: BorderRadius.circular(AppRadii.sm),
                                                child: FastNetworkImage(
                                                  url: qOptionImages[e.key]!,
                                                  width: double.infinity,
                                                  height: 160,
                                                  fit: BoxFit.contain,
                                                  borderRadius: BorderRadius.circular(AppRadii.sm),
                                                  zoomTitle: 'Option ${e.key} Diagram',
                                                  zoomOnBadgeOnly: true,
                                                  optionLabel: 'Option ${e.key}',
                                                  isOptionSelected: selectedOpt == e.key,
                                                  onTap: _submitted
                                                      ? null
                                                      : () {
                                                          setState(() => _answers[idx] = e.key);
                                                          unawaited(_persistDraft());
                                                        },
                                                  onSelectOption: _submitted
                                                      ? null
                                                      : () {
                                                          setState(() => _answers[idx] = e.key);
                                                          unawaited(_persistDraft());
                                                        },
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              // Submit Test Button
                              PrimaryButton(
                                label: 'Submit Test',
                                icon: Icons.check_rounded,
                                expanded: true,
                                onPressed: _submitting
                                    ? null
                                    : () async {
                                        final confirmed =
                                            await showDialog<bool>(
                                          context: context,
                                          barrierDismissible: false,
                                          builder: (context) => AlertDialog(
                                            title:
                                                const Text('Submit Test?'),
                                            content: const Text(
                                              'Are you sure you want to submit the Test Now',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(
                                                        context, false),
                                                child: const Text('Cancel'),
                                              ),
                                              FilledButton(
                                                onPressed: () =>
                                                    Navigator.pop(
                                                        context, true),
                                                child: const Text('Submit'),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirmed != true) return;

                                        setState(() => _submitting = true);
                                        int correct = 0;
                                        int wrong = 0;
                                        int unattempted = 0;
                                        for (var i = 0; i < questions.length; i++) {
                                          final marked = _answers[i];
                                          final actual = questions[i]['correct_option']?.toString().trim().toUpperCase() ?? '';
                                          if (marked == null || marked.toString().trim().isEmpty) {
                                            unattempted++;
                                          } else if (marked.toString().trim().toUpperCase() == actual) {
                                            correct++;
                                          } else {
                                            wrong++;
                                          }
                                        }
                                        final score = (correct * 4) - (wrong * 1);
                                        final attempted = correct + wrong;
                                        final accuracy = attempted == 0 ? 0.0 : (correct / attempted) * 100;
                                        try {
                                          final res = await ref
                                              .read(
                                                  contentRepositoryProvider)
                                              .submitTestAttempt(
                                            testId: widget.testId,
                                            score: score,
                                            accuracy: accuracy,
                                            correctCount: correct,
                                            wrongCount: wrong,
                                            unattemptedCount: unattempted,
                                          );
                                          if (!mounted) return;
                                          await _completedStore.saveCompletedTest(widget.testId, {
                                            'testId': widget.testId,
                                            'answers': _answers.map((k, v) => MapEntry('$k', v)),
                                            'score': score,
                                            'accuracy': accuracy,
                                            'correctCount': correct,
                                            'wrongCount': wrong,
                                            'unattemptedCount': unattempted,
                                            'submitResponse': res,
                                          });
                                          await _draftStore
                                              .clearTestDraft(widget.testId);
                                          setState(() {
                                            _submitted = true;
                                            _submitResponse = res;
                                          });
                                        } catch (e) {
                                          if (!mounted) return;
                                          final fallbackRes =
                                              _buildLocalSubmitResponse(
                                            questions: questions,
                                            test: test,
                                          );
                                          await _completedStore.saveCompletedTest(widget.testId, {
                                            'testId': widget.testId,
                                            'answers': _answers.map((k, v) => MapEntry('$k', v)),
                                            'score': score,
                                            'accuracy': accuracy,
                                            'correctCount': correct,
                                            'wrongCount': wrong,
                                            'unattemptedCount': unattempted,
                                            'submitResponse': fallbackRes,
                                          });
                                          setState(() {
                                            _submitted = true;
                                            _submitResponse = fallbackRes;
                                          });
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Server submit failed, local result shown. Error: $e',
                                              ),
                                            ),
                                          );
                                        } finally {
                                          if (mounted) {
                                            setState(
                                                () => _submitting = false);
                                          }
                                        }
                                      },
                              ),
                              const SizedBox(height: AppSpacing.md),
                              // Navigation Buttons
                              Row(
                                children: [
                                  Expanded(
                                    child: SecondaryButton(
                                      label: '← Previous',
                                      onPressed: _index == 0
                                          ? null
                                          : () => _goToPage(
                                              _index - 1, questions.length),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: SecondaryButton(
                                      label: 'Next →',
                                      onPressed: _index ==
                                              questions.length - 1
                                          ? null
                                          : () => _goToPage(
                                              _index + 1, questions.length),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              QuestionDisclaimerReportMark(
                                questionId:
                                    qItem['id']?.toString() ?? '$idx',
                                questionText: qItem['question']?.toString(),
                                moduleTitle: test['title']?.toString(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary
              : isDark
                  ? AppColors.surfaceMuted.withValues(alpha: 0.22)
                  : AppColors.surface,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _ScoreSummaryCard extends StatelessWidget {
  const _ScoreSummaryCard({
    required this.testTitle,
    required this.marks,
    required this.questions,
    required this.response,
  });

  final String testTitle;
  final int marks;
  final int questions;
  final Map<String, dynamic> response;

  @override
  Widget build(BuildContext context) {
    final analytics =
        Map<String, dynamic>.from(response['analytics'] as Map? ?? const {});
    final attempt =
        Map<String, dynamic>.from(response['attempt'] as Map? ?? const {});
    final donut =
        Map<String, dynamic>.from(response['donut'] as Map? ?? const {});
    final correct = _asNum(donut['correct'])?.toInt() ??
        _asNum(analytics['correct_count'])?.toInt() ??
        0;
    final wrong = _asNum(donut['wrong'])?.toInt() ??
        _asNum(analytics['wrong_count'])?.toInt() ??
        0;
    final unattempted = _asNum(donut['unattempted'])?.toInt() ??
        _asNum(analytics['unattempted_count'])?.toInt() ??
        0;
    final score = _asNum(attempt['score'])?.toInt() ??
        _asNum((response['aiAnalytics'] as Map?)?['score'])?.toInt() ??
        0;
    final accuracy = _asNum(analytics['overall_accuracy'])?.toDouble() ?? 0.0;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scorePanelColor = isDark
        ? scheme.primaryContainer.withValues(alpha: 0.55)
        : AppColors.indigoSoft;
    final scoreLabelStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
          color: isDark ? scheme.onPrimaryContainer : AppColors.textSecondary,
        );

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Result', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          Text(testTitle, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: scorePanelColor,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: isDark
                        ? Border.all(color: scheme.outlineVariant)
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Score', style: scoreLabelStyle),
                      const SizedBox(height: 6),
                      Text(
                        '$score / $marks',
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color:
                                  isDark ? scheme.primary : AppColors.indigo,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Accuracy: ${accuracy.toStringAsFixed(1)}%',
                        style: scoreLabelStyle,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              _DonutMini(
                  correct: correct, wrong: wrong, unattempted: unattempted),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
              'Correct: $correct  •  Wrong: $wrong  •  Unattempted: $unattempted'),
        ],
      ),
    );
  }
}

class _DonutMini extends StatelessWidget {
  const _DonutMini({
    required this.correct,
    required this.wrong,
    required this.unattempted,
  });

  final int correct;
  final int wrong;
  final int unattempted;

  @override
  Widget build(BuildContext context) {
    final total = (correct + wrong + unattempted).clamp(1, 1000000);
    final correctPct = correct / total * 100;
    final wrongPct = wrong / total * 100;
    final unattemptedPct = unattempted / total * 100;

    return SizedBox(
      width: 180,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Performance graph',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Row(
              children: [
                if (correct > 0)
                  Expanded(
                    flex: correct,
                    child: Container(height: 12, color: AppColors.success),
                  ),
                if (wrong > 0)
                  Expanded(
                    flex: wrong,
                    child: Container(height: 12, color: AppColors.danger),
                  ),
                if (unattempted > 0)
                  Expanded(
                    flex: unattempted,
                    child: Container(height: 12, color: AppColors.indigo),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('Correct: ${correctPct.toStringAsFixed(0)}%'),
          Text('Wrong: ${wrongPct.toStringAsFixed(0)}%'),
          Text('Unattempted: ${unattemptedPct.toStringAsFixed(0)}%'),
        ],
      ),
    );
  }
}

class _AiInsightsPanel extends StatelessWidget {
  const _AiInsightsPanel({required this.insights});

  final List<Map<String, dynamic>> insights;

  @override
  Widget build(BuildContext context) {
    if (insights.isEmpty) {
      return const EmptyStateWidget(
        title: 'AI insights will appear here',
        subtitle: 'Submit a test to generate performance recommendations.',
        icon: Icons.auto_awesome_rounded,
      );
    }
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('AI Insights', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          ...insights.map((i) {
            final title = i['insight_title']?.toString() ?? 'Insight';
            final body = i['insight_body']?.toString() ?? '';
            final priority =
                (i['priority']?.toString() ?? 'medium').toLowerCase();
            final color = priority == 'high'
                ? AppColors.danger
                : priority == 'low'
                    ? AppColors.textSecondary
                    : AppColors.indigo;
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.surfaceMuted.withValues(alpha: 0.25)
                      : AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.bolt_rounded, color: color),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            title,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(body),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
