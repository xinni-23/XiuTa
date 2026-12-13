import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mad_assignment_xiuta/accounts/account_service.dart';
import 'package:mad_assignment_xiuta/app.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TestAccounts extends AccountService {
  TestAccounts(String role, {bool active = true})
    : profile = AccountProfile({
        'id': 'test-user',
        'full_name': 'Test user',
        'role': role,
        'is_active': active,
        'email': 'test@university.example',
        'institutional_id': 'S123',
      }),
      super(
        SupabaseClient(
          'https://example.invalid',
          'test-public-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final AccountProfile profile;

  @override
  Future<void> signIn(String email, String password) async {
    if (forceError) throw StateError('test');
    signedIn = true;
  }

  bool signedIn = false;
  bool forceError = false;

  @override
  Future<AccountProfile?> currentProfile() async => profile;

  @override
  Future<List<AccountProfile>> accounts(
    String search,
    String? role,
    int offset,
  ) async => [];
}

Future<TestAccounts> createTestAccounts(
  WidgetTester tester,
  String role, {
  bool active = true,
}) async {
  // The Supabase client starts a real isolate for JSON work.
  final accounts = (await tester.runAsync(
    () async => TestAccounts(role, active: active),
  ))!;
  addTearDown(() => tester.runAsync(accounts.supabase.dispose));
  return accounts;
}

Future<void> signIn(WidgetTester tester, TestAccounts accounts) async {
  await tester.binding.setSurfaceSize(const Size(400, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(XiuTaApp(accounts: accounts));
  await tester.ensureVisible(find.byType(TextFormField).at(0));
  await tester.enterText(
    find.byType(TextFormField).at(0),
    'test@university.example',
  );
  await tester.ensureVisible(find.byType(TextFormField).at(1));
  await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
  final loginButton = find.widgetWithText(FilledButton, 'Login');
  await tester.ensureVisible(loginButton);
  await tester.tap(loginButton);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1));
  expect(accounts.signedIn, isTrue);
}

void main() {
  testWidgets('Missing configuration renders a setup message', (tester) async {
    await tester.pumpWidget(const XiuTaApp());
    expect(find.text('Account service unavailable'), findsOneWidget);
    expect(find.text('Open admin demo'), findsNothing);
    expect(find.bySemanticsLabel('XiuTa'), findsWidgets);
  });

  testWidgets('A student sees their profile and no user management entry', (
    tester,
  ) async {
    await signIn(tester, await createTestAccounts(tester, 'student'));
    expect(find.text('My profile'), findsOneWidget);
    expect(find.text('User management'), findsNothing);
    await tester.tap(find.text('My profile'));
    await tester.pumpAndSettle();
    expect(find.text('S123'), findsOneWidget);
    expect(find.text('Edit profile'), findsOneWidget);
  });

  testWidgets('A blocked account cannot enter the student area', (
    tester,
  ) async {
    await signIn(
      tester,
      await createTestAccounts(tester, 'student', active: false),
    );
    expect(find.textContaining('Your access is blocked'), findsOneWidget);
    expect(find.text('My profile'), findsNothing);
  });

  testWidgets('Invalid sign in displays a recoverable error', (tester) async {
    final accounts = await createTestAccounts(tester, 'student');
    accounts.forceError = true;
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(XiuTaApp(accounts: accounts));
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'test@university.example',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'wrong-password');
    final loginButton = find.widgetWithText(FilledButton, 'Login');
    await tester.ensureVisible(loginButton);
    await tester.tap(loginButton);
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Could not complete this step. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('Admin can reach the account list and invite form', (
    tester,
  ) async {
    await signIn(tester, await createTestAccounts(tester, 'admin'));
    await tester.tap(find.text('User management'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Invite user'));
    await tester.pumpAndSettle();
    expect(find.text('Institutional ID'), findsOneWidget);
    expect(find.text('University email'), findsOneWidget);
  });
}
