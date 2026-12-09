import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:evolve/core/data.dart';
import 'package:evolve/core/auth.dart';
import 'package:evolve/main.dart';
import 'package:evolve/screens/auth_screen.dart';
import 'package:evolve/screens/onboarding.dart';

void main() {
  testWidgets('EvolveApp renders sign-in after restoring a signed-out state',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: EvolveApp()));
    await tester.pumpAndSettle();
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('EvolveApp gates onboarding until signed-in data is loaded',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_UnloadedSignedInAuth.new),
        ],
        child: const EvolveApp(),
      ),
    );
    await tester.pump();
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  test('Epley 1RM: 100 kg x 5 reps', () {
    expect(oneRm(100, 5), closeTo(116.67, 0.01));
  });

  test('Session volume = sum of weight x reps', () {
    final s = Session('Push Day', DateTime.now(), 600, {
      'bench': [SetLog(100, 5, true), SetLog(80, 10, true)],
    });
    expect(s.volume, 1300);
    expect(s.sets, 2);
  });

  test('Streak counts consecutive days', () {
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final history = [
      Session('A', now, 60, {
        'bench': [SetLog(100, 5, true)],
      }),
      Session('B', yesterday, 60, {
        'bench': [SetLog(100, 5, true)],
      }),
    ];
    expect(streak(history), 2);
  });

  test('Best 1RM is tracked per exercise', () {
    final h = [
      Session('A', DateTime.now(), 60, {
        'bench': [SetLog(100, 5, true)]
      }),
      Session('B', DateTime.now(), 60, {
        'bench': [SetLog(60, 10, true)]
      }),
    ];
    expect(bestOneRms(h)['bench'], closeTo(116.67, 0.01));
  });
}

class _UnloadedSignedInAuth extends AuthN {
  @override
  AuthState build() => const AuthState(
        AuthStatus.signedIn,
        dataLoaded: false,
      );
}
