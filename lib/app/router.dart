import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers/app_state.dart';
import '../features/auth/bloc/auth_bloc.dart';
import '../features/analytics/analytics_screen.dart';
import '../features/auth/auth_screens.dart';
import '../features/auth/apple_signup_complete_screen.dart';
import '../features/books/books_screens.dart';
import '../features/dashboard/dashboard_screens.dart';
import '../features/info/info_screens.dart';
import '../features/todays_mcqs/todays_mcqs_screen.dart';
import '../features/todays_mcqs/todays_mcq_test_screens.dart';
import '../features/practice/practice_screens.dart';
import '../features/profile/profile_screens.dart';
import '../features/subscriptions/paywall_screen.dart';
import '../features/subscriptions/subscriptions_screen.dart';
import '../features/tests/tests_screens.dart';
import '../features/support/help_center_screen.dart';
import '../features/streaks/streaks_screen.dart';
import '../features/leaderboard/leaderboard_screen.dart';
import '../features/ai_intelligence/screens/ai_dashboard_screen.dart';
import '../features/ai_intelligence/screens/category_topics_screen.dart';
import '../features/ai_intelligence/screens/topic_detail_screen.dart';
import '../features/ai_intelligence/screens/study_plan_screen.dart';
import '../features/na_ai/screens/na_ai_screen.dart';

final goRouterProvider = Provider<GoRouter>((ref) {
  final authBloc = ref.read(authBlocProvider);
  String? redirect(BuildContext context, GoRouterState state) {
    final auth = authBloc.state;
    // final ui = ref.read(appUiControllerProvider); // TEMP: unused while subscription gate is disabled
    final loc = state.uri.path;

    const publicPaths = <String>{
      '/',
      '/onboarding',
      '/login',
      '/signup',
      '/signup/apple-complete',
      '/forgot-password',
    };
    // const purchasePaths = {'/paywall', '/subscriptions'}; // TEMP: unused while subscription gate is disabled

    if (!auth.isLoggedIn) {
      if (publicPaths.contains(loc)) return null;
      return '/login';
    }

    // TEMP: subscription gate disabled — all users get full access
    // if (!ui.hasActiveSubscription) {
    //   if (purchasePaths.contains(loc)) return null;
    //   if (loc == '/') return null;
    //   if (publicPaths.contains(loc)) return '/paywall';
    //   return '/paywall';
    // }

    if (loc == '/paywall') return '/dashboard/0';
    if (loc == '/login' ||
        loc == '/signup' ||
        loc == '/signup/apple-complete' ||
        loc == '/onboarding' ||
        loc == '/forgot-password') {
      return '/dashboard/0';
    }
    return null;
  }

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: GoRouterAuthRefreshStream(authBloc.stream),
    redirect: redirect,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/signup/apple-complete',
        builder: (context, state) => const AppleSignupCompleteScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/paywall',
        builder: (context, state) => const PaywallScreen(),
      ),
      GoRoute(
        path: '/dashboard/:tab',
        pageBuilder: (context, state) {
          final tabIndex = int.tryParse(state.pathParameters['tab'] ?? '0') ?? 0;
          return NoTransitionPage(
            child: DashboardShellScreen(tabIndex: tabIndex.clamp(0, 5)),
          );
        },
      ),
      GoRoute(
        path: '/community',
        redirect: (context, state) => '/dashboard/5',
      ),
      GoRoute(
        path: '/books/chapter/:chapterId',
        builder: (context, state) {
          final chapterId =
              int.tryParse(state.pathParameters['chapterId'] ?? '') ?? 0;
          return ChapterDetailScreen(chapterId: chapterId);
        },
      ),
      GoRoute(
        path: '/practice/attempt/:setId',
        builder: (context, state) {
          final setId = int.tryParse(state.pathParameters['setId'] ?? '') ?? 0;
          return PracticeAttemptScreen(setId: setId);
        },
      ),
      GoRoute(
        path: '/tests/detail/:testId',
        builder: (context, state) {
          final testId = int.tryParse(state.pathParameters['testId'] ?? '') ?? 0;
          return TestDetailScreen(testId: testId);
        },
      ),
      GoRoute(
        path: '/tests/result/:testId',
        builder: (context, state) {
          final testId = int.tryParse(state.pathParameters['testId'] ?? '') ?? 0;
          return TestResultScreen(testId: testId);
        },
      ),
      GoRoute(
        path: '/todays-mcq-test',
        builder: (context, state) => const TodaysMcqTestPreviewScreen(),
      ),
      GoRoute(
        path: '/todays-mcq-test/attempt',
        builder: (context, state) => const TodaysMcqTestAttemptScreen(),
      ),
      GoRoute(
        path: '/todays-mcqs',
        builder: (context, state) => const TodaysMcqsScreen(),
      ),
      GoRoute(
        path: '/info/:slug',
        builder: (context, state) {
          final slug = state.pathParameters['slug'] ?? '';
          return InfoDetailScreen(slug: slug);
        },
      ),
      GoRoute(
        path: '/analytics',
        builder: (context, state) => const AnalyticsScreen(),
      ),
      GoRoute(
        path: '/ai-learning',
        builder: (context, state) => const AiDashboardScreen(),
      ),
      GoRoute(
        path: '/ai-learning/category/:category',
        builder: (context, state) {
          final cat = state.pathParameters['category'] ?? 'not_studied';
          return CategoryTopicsScreen(initialCategory: cat);
        },
      ),
      GoRoute(
        path: '/ai-learning/topic',
        builder: (context, state) {
          final subject = state.uri.queryParameters['subject'] ?? 'General';
          final topic = state.uri.queryParameters['topic'] ?? 'Topic';
          return TopicDetailScreen(subject: subject, topic: topic);
        },
      ),
      GoRoute(
        path: '/ai-learning/study-plan',
        builder: (context, state) => const StudyPlanScreen(),
      ),
      GoRoute(
        path: '/na-ai',
        builder: (context, state) => const NaAiScreen(),
      ),
      GoRoute(
        path: '/streaks',
        builder: (context, state) => const StreaksScreen(),
      ),
      GoRoute(
        path: '/leaderboard',
        builder: (context, state) => const LeaderboardScreen(),
      ),
      GoRoute(
        path: '/subscriptions',
        builder: (context, state) => const SubscriptionsScreen(),
      ),
      GoRoute(
        path: '/saved',
        builder: (context, state) => const SavedRevisionScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/profile/edit',
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileShellScreen(),
      ),
      GoRoute(
        path: '/help-center',
        builder: (context, state) => const HelpCenterScreen(),
      ),
    ],
  );

  ref.listen(appUiControllerProvider, (previous, next) {
    if (previous?.hasActiveSubscription != next.hasActiveSubscription) {
      router.refresh();
    }
  });
  return router;
});

/// Only refresh routing when login or subscription status actually changes.
/// Avoids rebuilding /subscriptions on every auth loading tick.
class GoRouterAuthRefreshStream extends ChangeNotifier {
  GoRouterAuthRefreshStream(Stream<AuthState> stream) {
    _subscription = stream.listen(_onAuthState);
  }

  late final StreamSubscription<AuthState> _subscription;
  bool _loggedIn = false;
  String _phone = '';
  bool _subscribed = false;

  void _onAuthState(AuthState state) {
    final loggedIn = state.isLoggedIn;
    final phone = state.user?.mobileNumber ?? '';
    final subscribed = state.user?.hasActiveSubscription ?? false;
    if (_loggedIn == loggedIn && _phone == phone && _subscribed == subscribed) {
      return;
    }
    _loggedIn = loggedIn;
    _phone = phone;
    _subscribed = subscribed;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
