import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account_service.dart';
import 'account_widgets.dart';

enum _SignInMode { login, recovery, invite }

class SignInPage extends StatefulWidget {
  const SignInPage({
    super.key,
    required this.service,
    required this.onAuthenticated,
    this.recoveryEmail,
  });

  final AccountService service;
  final VoidCallback onAuthenticated;
  final String? recoveryEmail;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _form = GlobalKey<FormState>();
  final _emailField = GlobalKey<FormFieldState<String>>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  _SignInMode _mode = _SignInMode.login;
  bool _busy = false;
  bool _passwordHidden = true;
  late bool _codeRequested;
  late bool _verified;
  String? _feedback;
  Timer? _feedbackTimer;

  @override
  void initState() {
    super.initState();
    _email.text = widget.recoveryEmail ?? '';
    _mode = widget.recoveryEmail == null
        ? _SignInMode.login
        : _SignInMode.recovery;
    _codeRequested = widget.recoveryEmail != null;
    _verified = widget.recoveryEmail != null;
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _code.dispose();
    super.dispose();
  }

  void _switch(_SignInMode mode) {
    _feedbackTimer?.cancel();
    _form.currentState?.reset();

    setState(() {
      _mode = mode;
      _codeRequested = false;
      _verified = false;
      _feedback = null;
      _email.clear();
      _password.clear();
      _confirm.clear();
      _code.clear();
      _passwordHidden = true;
    });
  }

  void _showTemporaryFeedback(String message) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = message);
    _feedbackTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  Future<void> _resendActivationCode() async {
    if (_busy || _mode != _SignInMode.invite || _verified) return;
    if (_emailField.currentState?.validate() != true) return;

    _feedbackTimer?.cancel();
    setState(() {
      _busy = true;
      _feedback = null;
    });
    final email = _email.text;

    try {
      await widget.service.resendActivationCode(email);
      if (!mounted) return;
      _code.clear();
      _showTemporaryFeedback(
        'If this account is awaiting activation, a new verification code '
        'has been sent.',
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _feedback = accountError(
            error,
            'Could not resend the verification code. Try again.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _codeField({required bool activating}) => TextFormField(
    controller: _code,
    enabled: !_busy,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    maxLength: 6,
    autofillHints: const [AutofillHints.oneTimeCode],
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: activating ? 20 : 24,
      letterSpacing: activating ? 5 : 8,
      fontWeight: FontWeight.bold,
    ),
    decoration: InputDecoration(
      labelText: activating ? 'Activation Code' : 'Verification Code',
      counterText: '',
      suffixIcon: activating
          ? Padding(
              padding: const EdgeInsets.only(right: 4),
              child: TextButton(
                onPressed: _busy ? null : _resendActivationCode,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFA82462),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('Resend Code'),
              ),
            )
          : null,
    ),
    validator: (value) =>
        value?.length == 6 ? null : 'Enter the six-digit code.',
  );

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;

    _feedbackTimer?.cancel();
    setState(() {
      _busy = true;
      _feedback = null;
    });

    final email = _email.text.trim();

    try {
      if (_mode == _SignInMode.login) {
        await widget.service.signIn(
          email,
          _password.text,
        );

        if (mounted) {
          widget.onAuthenticated();
        }
      } else if (
      _mode == _SignInMode.recovery && !_codeRequested
      ) {
        try {
          await widget.service.requestRecovery(email);
        } catch (_) {}

        if (mounted) {
          setState(() => _codeRequested = true);
          _showTemporaryFeedback(
            'If an account exists, a verification code '
            'will be sent to your email.',
          );
        }
      } else if (!_verified) {
        await widget.service.verifyCode(
          email,
          _code.text.trim(),
          invite: _mode == _SignInMode.invite,
        );

        if (mounted) {
          setState(() {
            _verified = true;
            _feedback = null;
          });
        }
      } else {
        final activating = _mode == _SignInMode.invite;

        await widget.service.setPassword(_password.text);
        await widget.service.signOut();

        if (!mounted) return;

        _switch(_SignInMode.login);

        _showTemporaryFeedback(
          activating
              ? 'Account activated successfully. '
                'Please log in using your User ID and Password.'
              : 'Password reset successfully. Please log in.',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _feedback = accountError(
            error,
            'Could not complete this step. Please try again.',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _cancelSetup() async {
    _feedbackTimer?.cancel();
    setState(() => _busy = true);
    try {
      await widget.service.signOut();
      if (mounted) {
        _verified = false;
        _switch(_SignInMode.login);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _feedback = 'Could not end the session. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    final login = _mode == _SignInMode.login;
    final activating = _mode == _SignInMode.invite;
    final recoveryStart =
        _mode == _SignInMode.recovery && !_codeRequested;

    if (login) {
      return _buildDesignedLogin(context);
    }

    return AccountPage(
      title: '',
      children: [
        const XiuTaLogo(),
        const SizedBox(height: 12),
        CircleAvatar(
          radius: 34,
          backgroundColor: const Color(0xFFFFE8F2),
          child: Icon(
            _verified
                ? Icons.lock_reset
                : Icons.mark_email_read_outlined,
            size: 34,
            color: const Color(0xFFA82462),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _verified
              ? 'Create Password'
              : activating
              ? 'Activate Account'
              : 'Reset Password',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Color(0xFF25212A),
          ),
        ),
        Text(
          _verified
              ? 'Create a secure password for your account.'
              : activating
              ? 'Enter your registered email and the '
              '6-digit activation code sent to you.'
              : recoveryStart
              ? 'Enter your registered email to reset '
              'your password.'
              : 'Enter the verification code sent '
              'to your email.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF777078),
          ),
        ),
        const SizedBox(height: 16),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (!_verified)
                TextFormField(
                  key: _emailField,
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Registered Email',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: universityEmail,
                ),
              if (!recoveryStart && !_verified)
                _codeField(activating: activating),
              if (_verified) ...[
                PasswordField(
                  controller: _password,
                  label: 'New Password',
                  validator: newPassword,
                ),
                PasswordField(
                  controller: _confirm,
                  label: 'Confirm Password',
                  validator: (value) =>
                  value == _password.text
                      ? null
                      : 'Passwords do not match.',
                ),
                const Text(
                  'Password must contain at least 8 characters.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF777078),
                  ),
                ),
              ],
              if (_feedback != null)
                Text(
                  _feedback!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFA82462),
                    fontSize: 13,
                  ),
                ),
              SizedBox(
                height: 54,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFEA5D9A),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                      : Text(
                    _verified
                        ? activating
                        ? 'Activate Account'
                        : 'Reset Password'
                        : recoveryStart
                        ? 'Send Verification Code'
                        : 'Verify Code',
                  ),
                ),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : _verified
                    ? _cancelSetup
                    : () => _switch(_SignInMode.login),
                child: const Text('Back to Login'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDesignedLogin(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFFF8FC),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 40
                      ? constraints.maxHeight - 40
                      : 0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 50,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          if (_feedbackTimer?.isActive == true &&
                              _feedback != null)
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: Semantics(
                                liveRegion: true,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFE8F2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    _feedback!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF9C315D),
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 190,
                      child: Center(
                        child: Image.asset(
                          'assets/xiuta_logo_login.png',
                          width: 240,
                          height: 160,
                          fit: BoxFit.contain,
                          semanticLabel: 'XiuTa',
                        ),
                      ),
                    ),
                    const SizedBox(height: 30),
                    Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _email,
                            enabled: !_busy,
                            keyboardType: TextInputType.text,
                            autofillHints: const [
                              AutofillHints.username,
                            ],
                            validator: loginIdentifier,
                            decoration: _loginInputDecoration(
                              hint: 'Login ID',
                              icon: Icons.person_outline,
                            ),
                          ),
                          const SizedBox(height: 22),
                          TextFormField(
                            controller: _password,
                            enabled: !_busy,
                            obscureText: _passwordHidden,
                            autocorrect: false,
                            enableSuggestions: false,
                            autofillHints: const [
                              AutofillHints.password,
                            ],
                            validator: requiredText,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: _loginInputDecoration(
                              hint: 'Password',
                              icon: Icons.lock_outline,
                            ).copyWith(
                              suffixIcon: IconButton(
                                tooltip: _passwordHidden
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: _busy
                                    ? null
                                    : () => setState(
                                      () => _passwordHidden =
                                  !_passwordHidden,
                                ),
                                icon: Icon(
                                  _passwordHidden
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 20,
                                  color: const Color(0xFF9E929A),
                                ),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _switch(
                                _SignInMode.recovery,
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor:
                                const Color(0xFFD46F9D),
                                padding: const EdgeInsets.only(
                                  top: 5,
                                  bottom: 12,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                'Forgot Password?',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(height: 25),
                          if (_feedback != null &&
                              _feedbackTimer?.isActive != true) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFE8F2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _feedback!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFF9C315D),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          SizedBox(
                            height: 54,
                            child: FilledButton(
                              onPressed: _busy ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor:
                                const Color(0xFFE583B1),
                                foregroundColor: Colors.white,
                                disabledBackgroundColor:
                                const Color(0xFFE8A6C3),
                                shape: const StadiumBorder(),
                                elevation: 0,
                              ),
                              child: _busy
                                  ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                                  : const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Login',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SizedBox(width: 10),
                                  Icon(
                                    Icons.arrow_forward,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          const Row(
                            children: [
                              Expanded(
                                child: Divider(
                                  color: Color(0xFFF0D8E3),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  'New User?',
                                  style: TextStyle(
                                    color: Color(0xFF9E929A),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Divider(
                                  color: Color(0xFFF0D8E3),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 52,
                            child: OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _switch(
                                _SignInMode.invite,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                const Color(0xFFA82462),
                                backgroundColor:
                                const Color(0xFFFFF3F8),
                                side: const BorderSide(
                                  color: Color(0xFFE583B1),
                                  width: 1.2,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              icon: const Icon(
                                Icons.person_add_alt,
                                size: 20,
                              ),
                              label: const Text(
                                'Activate Account',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'First time using XiuTa?\n'
                                'Activate your account using the code '
                                'sent to your registered email.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.5,
                              color: Color(0xFF9E929A),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  InputDecoration _loginInputDecoration({
    required String hint,
    required IconData icon,
  }) {
    const outline = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(28)),
      borderSide: BorderSide(color: Color(0xFFF0D8E3), width: 1),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFFAAA0A7), fontSize: 14),
      filled: true,
      fillColor: const Color(0xFFFFF3F8),
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
      prefixIcon: Icon(icon, size: 19, color: const Color(0xFF786D75)),
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: const BorderSide(color: Color(0xFFE583B1), width: 1.4),
      ),
      errorBorder: outline.copyWith(
        borderSide: const BorderSide(color: Color(0xFFC84E78)),
      ),
      focusedErrorBorder: outline.copyWith(
        borderSide: const BorderSide(color: Color(0xFFC84E78), width: 1.4),
      ),
    );
  }
}
