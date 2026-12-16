import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_colors.dart';

String? requiredText(String? value) =>
    (value ?? '').trim().isEmpty ? 'Required' : null;

String? universityEmail(String? value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((value ?? '').trim())
        ? null
        : 'Enter a valid university email.';

String? loginIdentifier(String? value) {
  final identifier = (value ?? '').trim();
  if (identifier.contains('@')) return universityEmail(identifier);
  return RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,39}$').hasMatch(identifier)
      ? null
      : 'Enter a valid Login ID.';
}

String? phoneNumber(String? value) {
  final phone = (value ?? '').trim();
  return phone.isEmpty || RegExp(r'^[+\d() .-]{5,32}$').hasMatch(phone)
      ? null
      : 'Enter a valid phone number.';
}

String? newPassword(String? value) =>
    (value ?? '').length < 8 ? 'Use at least 8 characters.' : null;

String displayBirthDate(String value) {
  final date = DateTime.tryParse(value);
  if (date == null) return value;
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

class AccountPage extends StatelessWidget {
  const AccountPage({
    super.key,
    required this.title,
    required this.children,
    this.actions,
  });
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                for (final child in children)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: child,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class XiuTaLogo extends StatelessWidget {
  const XiuTaLogo({super.key});

  @override
  Widget build(BuildContext context) => const Center(child: XiuTaPageLogo());
}

class XiuTaPageLogo extends StatelessWidget {
  const XiuTaPageLogo({super.key});

  static const width = 96.0;
  static const height = 44.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: Image.asset(
      'assets/xiuta_logo_login.png',
      fit: BoxFit.contain,
      semanticLabel: 'XiuTa',
    ),
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
  });

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String> validator;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    validator: widget.validator,
    obscureText: _hidden,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(
      labelText: widget.label,
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Show password' : 'Hide password',
        onPressed: () => setState(() => _hidden = !_hidden),
        icon: Icon(
          _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
  );
}

// One connection status for the whole app, including pages opened with
// Navigator.push. Connectivity changes never recreate the Navigator.
class OfflineStatus extends ChangeNotifier with WidgetsBindingObserver {
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _offline = false;
  bool _disposed = false;
  int _checkVersion = 0;

  bool get isOffline => _offline;

  OfflineStatus() {
    WidgetsBinding.instance.addObserver(this);
    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      _checkVersion++;
      _update(results);
    }, onError: (Object _) {});
    unawaited(refresh());
  }

  Future<void> refresh() async {
    final version = ++_checkVersion;
    try {
      final results = await _connectivity.checkConnectivity()
          .timeout(const Duration(seconds: 3));
      if (!_disposed && version == _checkVersion) _update(results);
    } catch (_) {
      // Keep the last known connection state.
    }
  }

  void _update(List<ConnectivityResult> results) {
    if (_disposed) return;
    final offline = results.every((r) => r == ConnectivityResult.none);
    if (offline != _offline) {
      _offline = offline;
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    super.dispose();
  }

  static bool of(BuildContext context, {bool listen = true}) =>
      Provider.of<OfflineStatus?>(context, listen: listen)?.isOffline ?? false;
}

// Shared compact notice for pages that need an explanation of saved data.
class OfflineNotice extends StatelessWidget {
  const OfflineNotice(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: XiuTaColors.pinkPale,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: Row(
      children: [
        const Icon(Icons.cloud_off_outlined,
            size: 18, color: XiuTaColors.primaryStrong),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message,
              style: const TextStyle(
                color: XiuTaColors.secondaryInk,
                fontSize: 12,
              )),
        ),
      ],
    ),
  );
}

// Adds a banner above the Navigator. The same Navigator stays mounted when
// the banner appears or disappears, so in-progress forms are preserved.
class AppOfflineBanner extends StatelessWidget {
  const AppOfflineBanner({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final offline = OfflineStatus.of(context);
    return Column(
      children: [
        if (offline)
          Material(
            color: XiuTaColors.pinkCard,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off_outlined,
                        size: 16, color: XiuTaColors.primaryStrong),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Offline mode: showing saved data where available.',
                        style: TextStyle(
                          fontSize: 11,
                          color: XiuTaColors.primaryStrong,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          const SizedBox.shrink(),
        Expanded(
          key: const ValueKey('xiuta-navigator'),
          child: MediaQuery.removePadding(
            context: context,
            removeTop: offline,
            child: child,
          ),
        ),
      ],
    );
  }
}
