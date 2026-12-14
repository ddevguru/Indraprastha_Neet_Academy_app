import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/bloc/auth_bloc.dart';
import '../../core/providers/app_state.dart';
import '../../core/services/attempt_draft_store.dart';
import '../../core/services/notification_service.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/adaptive_scaffold.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/content_lock.dart';
import '../onboarding/onboarding_checklist_widget.dart';
import '../books/books_screens.dart';
import '../practice/practice_screens.dart';
import '../tests/tests_screens.dart';
import '../videos/videos_screen.dart';
import '../community/screens/community_home_screen.dart';
import 'widgets/home_image_slider.dart';
import 'widgets/weekly_streak_widget.dart';
import 'widgets/home_leaderboard_widget.dart';
import 'widgets/home_ai_intelligence_widget.dart';

String _greetingLine(String firstName) {
  final h = DateTime.now().hour;
  final g = h < 12
      ? 'Good morning'
      : (h < 17 ? 'Good afternoon' : 'Good evening');
  return '$g, $firstName';
}

class DashboardShellScreen extends StatelessWidget {
  const DashboardShellScreen({
    super.key,
    required this.tabIndex,
  });

  final int tabIndex;

  static const _titles = [
    'Home',
    'Notes',
    'Practice',
    'Tests',
    'Videos',
    'Community',
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      const DashboardHomeScreen(),
      const BooksScreen(),
      const PracticeHomeScreen(),
      const TestsScreen(),
      const VideosScreen(),
      const CommunityHomeScreen(),
    ];

    final index = tabIndex.clamp(0, pages.length - 1);

    return AdaptiveScaffold(
      currentIndex: index,
      appBarTitle: _titles[index],
      onDestinationSelected: (i) => context.go('/dashboard/$i'),
      body: pages[index],
    );
  }
}

class DashboardHomeScreen extends ConsumerStatefulWidget {
  const DashboardHomeScreen({super.key});

  @override
  ConsumerState<DashboardHomeScreen> createState() => _DashboardHomeScreenState();
}

class _DashboardHomeScreenState extends ConsumerState<DashboardHomeScreen> {
  late Future<List<dynamic>> _statsFuture;
  late Future<List<Map<String, dynamic>>> _recentTestsFuture;
  late Future<Map<String, dynamic>> _analyticsFuture;
  late Future<List<Map<String, dynamic>>> _sliderImagesFuture;
  DateTime? _lastReloadTime;

  @override
  void initState() {
    super.initState();
    _reloadStats();
    try {
      NotificationService.instance.uploadToken();
    } catch (_) {}
  }

  void _reloadStats() {
    _lastReloadTime = DateTime.now();
    final repo = ref.read(contentRepositoryProvider);
    _recentTestsFuture = repo.fetchTests();
    _analyticsFuture = repo.fetchLatestAnalytics();
    _sliderImagesFuture = repo.fetchSliderImages();
    _statsFuture = Future.wait([
      _recentTestsFuture,
      _analyticsFuture,
      repo.fetchDailyMcqCount(),
    ]);
  }

  void _refreshIfNeeded() {
    if (_lastReloadTime == null ||
        DateTime.now().difference(_lastReloadTime!).inMinutes >= 5) {
      setState(_reloadStats);
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshIfNeeded();
    });

    final user = context.watch<AuthBloc>().state.user;
    if (user == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 720;

    return RefreshIndicator(
      onRefresh: () async {
        setState(_reloadStats);
        await _statsFuture;
      },
      child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: mobileScrollPadding(context),
      child: CenteredContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const OnboardingChecklistWidget(),
            const SizedBox(height: AppSpacing.md),
            // ── Greeting card ──────────────────────────────────────────────
            SurfaceCard(
              borderRadius: AppRadii.xl,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              onPressed: () => context.push('/saved'),
                              icon: const Icon(Icons.bookmark_outline_rounded),
                            ),
                            IconButton(
                              onPressed: () => context.push('/notifications'),
                              icon: const Icon(Icons.notifications_none_rounded),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      // ── Theme toggle ───────────────────────────────────
                      Container(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: IconButton(
                          onPressed: () => ref
                              .read(appUiControllerProvider.notifier)
                              .toggleTheme(
                                ref.read(appUiControllerProvider).themeMode != ThemeMode.dark,
                              ),
                          icon: Icon(
                            ref.watch(appUiControllerProvider).themeMode == ThemeMode.dark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_outlined,
                          ),
                          tooltip: 'Toggle dark mode',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CircleAvatar(
                        radius: 29,
                        backgroundImage: AssetImage('assets/logo_app.jpeg'),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _greetingLine(user.fullName.split(' ').first),
                                style:
                                    Theme.of(context).textTheme.headlineMedium,
                                maxLines: 1,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              '${user.targetExamYear} target. Stay consistent and keep the revision cycle tight.',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            // ── Today's MCQs — separate blue banner ───────────────────────
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.xl),
              child: InkWell(
                onTap: () => context.push('/todays-mcq-test'),
                borderRadius: BorderRadius.circular(AppRadii.xl),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppGradients.primary,
                    borderRadius: BorderRadius.circular(AppRadii.xl),
                    boxShadow: AppShadows.soft,
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 28,
                        backgroundImage: AssetImage('assets/logo_app.jpeg'),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "Today's MCQs",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Daily MCQ test — subjects, chapters, start',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            // ── Image Slider Section (5 images sliding right to left) ────
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _sliderImagesFuture,
              builder: (context, snapshot) {
                final images = snapshot.data ?? const [];
                if (images.isEmpty &&
                    snapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 160,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (images.isEmpty) return const SizedBox.shrink();
                return HomeImageSlider(images: images);
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            const WeeklyStreakWidget(),
            const SizedBox(height: AppSpacing.md),
            const HomeAiIntelligenceWidget(),
            const SizedBox(height: AppSpacing.md),
            InkWell(
              onTap: () => context.push('/na-ai'),
              borderRadius: BorderRadius.circular(AppRadii.lg),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  border: Border.all(
                    color: const Color(0xFFFF5A00).withValues(alpha: 0.6),
                    width: 1.4,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF5A00).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.psychology_alt_rounded,
                        color: Color(0xFFFF5A00),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'NA AI — Grounded NEET Tutor',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Interactive Whiteboard • NCERT & Notes Citations • Diagrams',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFFFF5A00), size: 16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const HomeLeaderboardWidget(),
            const SizedBox(height: AppSpacing.lg),
            const SearchBarWidget(),
            const SizedBox(height: AppSpacing.lg),
            FutureBuilder<List<dynamic>>(
              future: _statsFuture,
              builder: (context, snapshot) {
                final tests = snapshot.data != null
                    ? List<Map<String, dynamic>>.from(snapshot.data![0] as List)
                    : const <Map<String, dynamic>>[];
                final analytics = snapshot.data != null
                    ? Map<String, dynamic>.from(snapshot.data![1] as Map)
                    : const <String, dynamic>{};
                final mcqCount = snapshot.data != null
                    ? (snapshot.data![2] as int? ?? 0)
                    : 0;

                // Extract data exactly like analytics_screen.dart does
                final donut = (analytics['donut'] as Map<String, dynamic>?) ?? const {};
                final overallStats = (analytics['analytics'] as Map<String, dynamic>?) ?? const {};

                // Calculate metrics
                final correct = _extractInt(donut['correct']);
                final wrong = _extractInt(donut['wrong']);
                final unattempted = _extractInt(donut['unattempted']);
                final attempted = correct + wrong;
                final total = attempted + unattempted;
                final coverage = total == 0 ? 0.0 : (attempted / total).clamp(0.0, 1.0);
                final accuracy = attempted == 0
                    ? 0.0
                    : ((correct / attempted) * 100 / 100).clamp(0.0, 1.0);
                final overallAccuracy = _extractInt(overallStats['overall_accuracy']);
                final bestScore = _extractInt(overallStats['best_score']);
                final testsCompleted = _extractInt(overallStats['tests_completed']);
                final completedFromList = tests
                    .where((t) => isTruthyCompletionFlag(t['is_completed']))
                    .length;
                final takenCount = testsCompleted > 0 ? testsCompleted : completedFromList;
                final streak = overallAccuracy > 0 ? '$overallAccuracy%' : '--';

                if (compact) {
                  return Column(
                    children: [
                      _CurrentPlanCard(
                        activePlan: user.preferredPlan,
                        syllabus: '${(coverage * 100).round()}%',
                        streak: streak == '0%' ? '--' : streak,
                        testsTaken: '$takenCount',
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _DailyTargetCard(
                        coverage: coverage,
                        accuracy: accuracy,
                        testsTaken: takenCount,
                        mcqCount: mcqCount,
                        bestScore: bestScore,
                      ),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: _CurrentPlanCard(
                        activePlan: user.preferredPlan,
                        syllabus: '${(coverage * 100).round()}%',
                        streak: streak == '0%' ? '--' : streak,
                        testsTaken: '$takenCount',
                      ),
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: _DailyTargetCard(
                        coverage: coverage,
                        accuracy: accuracy,
                        testsTaken: takenCount,
                        mcqCount: mcqCount,
                        bestScore: bestScore,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: 'Continue studying',
              subtitle: 'Jump back into your active study materials.',
              actionLabel: 'Open Notes',
              onAction: () => context.go('/dashboard/1'),
            ),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(
              builder: (context, constraints) {
                return const EmptyStateWidget(
                  title: 'Notes list moved to Notes tab',
                  subtitle: 'Explore all notes and study materials in the Notes section.',
                  icon: Icons.menu_book_rounded,
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: 'Subject progress',
              subtitle: 'Coverage and accuracy snapshot across core subjects.',
              actionLabel: 'View analytics',
              onAction: () => context.push('/analytics'),
            ),
            const SizedBox(height: AppSpacing.md),
            FutureBuilder<Map<String, dynamic>>(
              future: _analyticsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SurfaceCard(
                    child: SizedBox(
                      height: 180,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return SurfaceCard(
                    child: EmptyStateWidget(
                      title: 'Error loading analytics',
                      subtitle: snapshot.error.toString(),
                      icon: Icons.error_outline_rounded,
                    ),
                  );
                }

                final payload = snapshot.data ?? const {};
                final overall = (payload['analytics'] as Map<String, dynamic>?) ?? const {};
                final donut = (payload['donut'] as Map<String, dynamic>?) ?? const {};

                // Extract available metrics using helper function
                final overallAccuracy = _extractInt(overall['overall_accuracy']);
                final bestScore = _extractInt(overall['best_score']);
                final correct = _extractInt(donut['correct']);
                final wrong = _extractInt(donut['wrong']);
                final attempted = correct + wrong;

                // Show empty state if no data
                if (overallAccuracy == 0 && bestScore == 0 && attempted == 0) {
                  return const EmptyStateWidget(
                    title: 'No tests attempted yet',
                    subtitle: 'Submit a test to see your performance analytics here.',
                    icon: Icons.insights_rounded,
                  );
                }

                return SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Performance Overview',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _AnalyticsMetric(
                        label: 'Overall Accuracy',
                        value: overallAccuracy > 0 ? '$overallAccuracy%' : '--',
                        icon: Icons.track_changes_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _AnalyticsMetric(
                        label: 'Questions Attempted',
                        value: attempted > 0 ? '$attempted' : '--',
                        icon: Icons.quiz_rounded,
                        color: const Color(0xFF1976D2),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _AnalyticsMetric(
                        label: 'Best Score',
                        value: bestScore > 0 ? '$bestScore/720' : '--',
                        icon: Icons.trending_up_rounded,
                        color: const Color(0xFFC99A33),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 820) {
                  return Column(
                    children: [
                      _RecentTestsPanel(testsFuture: _recentTestsFuture),
                      SizedBox(height: AppSpacing.lg),
                      _WeakTopicsPanel(analyticsFuture: _analyticsFuture),
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: _RecentTestsPanel(
                        testsFuture: _recentTestsFuture,
                      ),
                    ),
                    SizedBox(width: AppSpacing.lg),
                    Expanded(
                      flex: 2,
                      child: _WeakTopicsPanel(
                        analyticsFuture: _analyticsFuture,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            const _QuickActionsPanel(),
          ],
        ),
      ),
    ),
    );
  }
}

class _CurrentPlanCard extends StatelessWidget {
  const _CurrentPlanCard({
    required this.activePlan,
    required this.syllabus,
    required this.streak,
    required this.testsTaken,
  });

  final String activePlan;
  final String syllabus;
  final String streak;
  final String testsTaken;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: AppGradients.primary,
        borderRadius: BorderRadius.circular(AppRadii.xl),
        boxShadow: AppShadows.soft,
      ),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Text(
                  'Current plan',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => context.push('/subscriptions'),
                child: const Text(
                  'Manage',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            activePlan,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Full access to practice modules, test series, analytics, and revision lists.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              _PlanMiniStat(title: 'Syllabus', value: syllabus),
              const SizedBox(width: AppSpacing.lg),
              _PlanMiniStat(title: 'Accuracy', value: streak),
              const SizedBox(width: AppSpacing.lg),
              _PlanMiniStat(title: 'Tests taken', value: testsTaken),
            ],
          ),
        ],
      ),
    );
  }
}

class _DailyTargetCard extends StatelessWidget {
  const _DailyTargetCard({
    required this.coverage,
    required this.accuracy,
    required this.testsTaken,
    required this.mcqCount,
    this.bestScore = 0,
  });

  final double coverage;
  final double accuracy;
  final int testsTaken;
  final int mcqCount;
  final int bestScore;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Daily target', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: AppSpacing.sm),
          MetricBar(
            label: 'Daily MCQs',
            value: mcqCount > 0 ? 1.0 : 0.0,
            trailing: mcqCount > 0 ? '$mcqCount available' : 'None today',
          ),
          const SizedBox(height: AppSpacing.md),
          MetricBar(
            label: 'Accuracy',
            value: accuracy,
            trailing: '${(accuracy * 100).round()}%',
          ),
          const SizedBox(height: AppSpacing.md),
          MetricBar(
            label: 'Tests reviewed',
            value: testsTaken == 0 ? 0 : 1,
            trailing: '$testsTaken total',
          ),
          if (bestScore > 0) ...[
            const SizedBox(height: AppSpacing.md),
            MetricBar(
              label: 'Best score',
              value: (bestScore / 720).clamp(0.0, 1.0),
              trailing: '$bestScore/720',
            ),
          ],
        ],
      ),
    );
  }
}

class _RecentTestsPanel extends StatelessWidget {
  const _RecentTestsPanel({required this.testsFuture});

  final Future<List<Map<String, dynamic>>> testsFuture;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Recent tests',
            subtitle: 'Upcoming and recently completed assessments.',
            actionLabel: 'Open tests',
            onAction: () => context.go('/dashboard/3'),
          ),
          const SizedBox(height: AppSpacing.md),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: testsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SkeletonLoader(cardCount: 3);
              }

              if (snapshot.hasError) {
                return EmptyStateWidget(
                  title: 'Error loading tests',
                  subtitle: snapshot.error.toString(),
                  icon: Icons.error_outline_rounded,
                );
              }

              final tests = snapshot.data ?? const [];
              if (tests.isEmpty) {
                return const EmptyStateWidget(
                  title: 'No tests yet',
                  subtitle: 'Upcoming test series will appear here.',
                  icon: Icons.assignment_outlined,
                );
              }
              return Column(
                children: tests.take(3).map((t) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t['title']?.toString() ?? ''),
                    subtitle: Text(
                      '${t['category'] ?? ''} . ${t['subject'] ?? ''}',
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _WeakTopicsPanel extends StatelessWidget {
  const _WeakTopicsPanel({required this.analyticsFuture});

  final Future<Map<String, dynamic>> analyticsFuture;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('AI insights', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.xs),
          const Text('Latest performance suggestions from backend analytics.'),
          const SizedBox(height: AppSpacing.md),
          FutureBuilder<Map<String, dynamic>>(
            future: analyticsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SkeletonLoader(cardCount: 3);
              }

              if (snapshot.hasError) {
                return EmptyStateWidget(
                  title: 'Error loading insights',
                  subtitle: snapshot.error.toString(),
                  icon: Icons.error_outline_rounded,
                );
              }

              final insights = List<Map<String, dynamic>>.from(
                snapshot.data?['insights'] as List<dynamic>? ?? const [],
              );
              if (insights.isEmpty) {
                return const EmptyStateWidget(
                  title: 'No insights yet',
                  subtitle: 'AI insights will appear after completing tests.',
                  icon: Icons.lightbulb_outline,
                );
              }

              return Column(
                children: insights.map((insight) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundImage: AssetImage('assets/logo_app.jpeg'),
                    ),
                    title: Text(insight['insight_title']?.toString() ?? ''),
                    subtitle: Text(insight['insight_body']?.toString() ?? ''),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _QuickActionsPanel extends StatelessWidget {
  const _QuickActionsPanel();

  @override
  Widget build(BuildContext context) {
    final actions = [
      ('Analytics', Icons.insights_rounded, '/analytics'),
      ('Subscriptions', Icons.workspace_premium_rounded, '/subscriptions'),
      ('Saved & Revision', Icons.bookmarks_rounded, '/saved'),
      ('Notifications', Icons.notifications_active_outlined, '/notifications'),
    ];

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            title: 'Quick actions',
            subtitle: 'Reach important learning workflows faster.',
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: actions
                .map(
                  (action) => SizedBox(
                    width: 220,
                    child: InkWell(
                      onTap: () => context.push(action.$3),
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                      child: SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              backgroundColor: Theme.of(context).brightness == Brightness.dark
                                  ? AppColors.primary.withValues(alpha: 0.18)
                                  : AppColors.indigoSoft,
                              child: Icon(action.$2, color: AppColors.indigo),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              action.$1,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            const Text('Open module'),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

int _extractInt(dynamic value) {
  if (value == null) return 0;
  if (value is int) return value;
  if (value is double) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

class _PlanMiniStat extends StatelessWidget {
  const _PlanMiniStat({
    required this.title,
    required this.value,
  });

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: AppSpacing.xs),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnalyticsMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _AnalyticsMetric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
