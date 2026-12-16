import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/accounts/sign_in.dart';
import 'package:mad_assignment_xiuta/accounts/account_service.dart';
import 'package:mad_assignment_xiuta/admin/admin_home.dart';
import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/student_home.dart';

class XiuTaApp extends StatelessWidget {
  const XiuTaApp({super.key, this.accounts, this.setupError});

  final AccountService? accounts;
  final String? setupError;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => OfflineStatus(),
    child: MaterialApp(
      builder: (context, child) => AppOfflineBanner(
        child: child ?? const SizedBox.shrink(),
      ),
      title: 'XiuTa',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: XiuTaColors.primary,
          primary: XiuTaColors.primaryStrong,
          surface: Colors.white,
          onSurface: XiuTaColors.ink,
        ),
        scaffoldBackgroundColor: XiuTaColors.background,
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: XiuTaColors.pinkCard,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        ),
      ),
      home: accounts == null
          ? AccountPage(
        title: 'XiuTa',
        children: [
          const XiuTaLogo(),
          const Text('Account service unavailable'),
          Text(
            setupError ??
                'Set your Supabase key in main.dart before launching XiuTa.',
          ),
        ],
      )
          : _AccountGate(service: accounts!),
    ),
  );
}

class _AccountGate extends StatefulWidget {
  const _AccountGate({required this.service});
  final AccountService service;

  @override
  State<_AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<_AccountGate>
    with WidgetsBindingObserver {
  late final StreamSubscription<AuthState> _authEvents;
  Future<AccountProfile?>? _profile;
  bool _checkingOut = false;
  String? _recoveryEmail;
  bool? _lastOffline;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.service.auth.currentSession != null) {
      _profile = widget.service.currentProfile();
    }

    _authEvents = widget.service.auth.onAuthStateChange.listen(
          (state) {
        if (!mounted) return;

        if (state.event == AuthChangeEvent.passwordRecovery) {
          final email = state.session?.user.email;

          if (email != null) {
            setState(() {
              _recoveryEmail = email;
              _profile = null;
            });
          }
        } else if (state.event == AuthChangeEvent.signedOut) {
          Navigator.of(context).popUntil(
                (route) => route.isFirst,
          );

          setState(() {
            _profile = null;
            _recoveryEmail = null;
          });
        } else if (state.event == AuthChangeEvent.signedIn) {
          if (_profile != null) {
            _refresh();
          }
        }
      },
      onError: (Object _) {},
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final offline = OfflineStatus.of(context);
    final reconnected = _lastOffline == true && !offline;
    _lastOffline = offline;
    if (reconnected && _profile != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _profile != null) _refresh();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _profile != null) _refresh();
  }

  void _refresh() {
    final result = widget.service.currentProfile();
    setState(() {
      _profile = result;
    });
    unawaited(result.then<void>((profile) {
      if (!mounted || _profile != result) return;
      if (profile == null || !profile.active ||
          !{'student', 'staff', 'admin'}.contains(profile.role)) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }, onError: (Object error, StackTrace stack) {
      if (!mounted || _profile != result) return;
      final accessDenied =
          (error is AuthException && error is! AuthRetryableFetchException) ||
              (error is PostgrestException &&
                  {'42501', 'PGRST301', 'PGRST302', 'PGRST303'}.contains(error.code));
      if (accessDenied) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      // FutureBuilder displays the original error and provides Retry.
    }));
  }

  Future<void> _signOut() async {
    setState(() => _checkingOut = true);
    try {
      await widget.service.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not sign out. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _checkingOut = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authEvents.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_profile == null) {
      return SignInPage(
        service: widget.service,
        recoveryEmail: _recoveryEmail,
        onAuthenticated: _refresh,
      );
    }
    return FutureBuilder(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done &&
            snapshot.data == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final profile = snapshot.data;
        if (snapshot.hasError ||
            profile == null ||
            !profile.active ||
            !{'student', 'staff', 'admin'}.contains(profile.role)) {
          return AccountPage(
            title: 'Account access',
            children: [
              Text(
                snapshot.hasError
                    ? 'Could not load your account.'
                    : profile?.active == false
                    ? 'Your access is blocked. Contact your administrator.'
                    : 'Your account profile has not been set up. Contact your administrator.',
              ),
              if (snapshot.hasError)
                OutlinedButton(onPressed: _refresh, child: const Text('Retry')),
              FilledButton(
                onPressed: _checkingOut ? null : _signOut,
                child: const Text('Sign out'),
              ),
            ],
          );
        }
        if (profile.isAdmin) {
          return AdminHomePage(
            service: widget.service,
            profile: profile,
            onSignOut: _signOut,
            onRefreshAccount: _refresh,
          );
        }
        return StudentShell(
          service: widget.service,
          profile: profile,
          onSignOut: _signOut,
        );
      },
    );
  }
}