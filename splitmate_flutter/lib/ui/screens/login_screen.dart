// Email one-time-code sign-in (Supabase). Step 1: email. Step 2: the 6-digit code
// from the email. Optional: the app works fully offline without signing in.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/auth_providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

const resendCooldownSeconds = 30;

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;
  int _cooldown = 0;
  Timer? _timer;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = resendCooldownSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authActionsProvider).sendCode(email);
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _busy = false;
        _code.clear();
      });
      _startCooldown();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = authErrorMessage(e);
        });
      }
    }
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit code from the email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authActionsProvider).verifyCode(_email.text, code);
      if (!mounted) return;
      context.canPop() ? context.pop() : context.go(Routes.account);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = authErrorMessage(e);
        });
      }
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go(Routes.account);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final ready = ref.watch(supabaseReadyProvider);

    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Sign in', onBack: _back),
            Expanded(
              child: !ready
                  ? const EmptyView(
                      icon: Icons.cloud_off_outlined,
                      title: 'Sync is not set up',
                      message: 'SplitMate is running offline on this phone.',
                    )
                  : ListView(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.of(context).viewInsets.bottom),
                      children: [
                        Text(
                          _codeSent ? 'Check your email' : 'Sync with your friends',
                          style: text.headlineSmall!.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _codeSent
                              ? 'We sent a 6-digit code to ${_email.text.trim()}.'
                              : 'Sign in with your email to share groups and keep expenses in sync. '
                                  'No password needed.',
                          style: text.bodyMedium!.copyWith(color: tokens.text2),
                        ),
                        const SizedBox(height: 20),
                        if (!_codeSent) ..._emailStep(tokens) else ..._codeStep(tokens, text),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(_error!, style: text.bodyMedium!.copyWith(color: tokens.danger)),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _emailStep(SplitTokens tokens) {
    return [
      TextField(
        controller: _email,
        enabled: !_busy,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.email],
        autocorrect: false,
        style: TextStyle(color: tokens.text),
        decoration: const InputDecoration(labelText: 'Email', hintText: 'you@example.com'),
        onSubmitted: (_) => _sendCode(),
      ),
      const SizedBox(height: 16),
      _primary(tokens, 'Send code', _busy ? null : _sendCode),
    ];
  }

  List<Widget> _codeStep(SplitTokens tokens, TextTheme text) {
    return [
      TextField(
        controller: _code,
        enabled: !_busy,
        autofocus: true,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        textAlign: TextAlign.center,
        style: text.headlineSmall!.copyWith(
          color: tokens.text,
          letterSpacing: 6,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        decoration: const InputDecoration(labelText: '6-digit code', counterText: ''),
        onChanged: (v) {
          if (v.length == 6 && !_busy) _verify();
        },
        onSubmitted: (_) => _verify(),
      ),
      const SizedBox(height: 16),
      _primary(tokens, 'Verify', _busy ? null : _verify),
      const SizedBox(height: 8),
      SizedBox(
        height: 48,
        child: TextButton(
          onPressed: (_busy || _cooldown > 0) ? null : _sendCode,
          child: Text(_cooldown > 0 ? 'Resend code in ${_cooldown}s' : 'Resend code'),
        ),
      ),
      SizedBox(
        height: 48,
        child: TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                    _codeSent = false;
                    _error = null;
                    _timer?.cancel();
                    _cooldown = 0;
                  }),
          child: const Text('Use a different email'),
        ),
      ),
    ];
  }

  Widget _primary(SplitTokens tokens, String label, VoidCallback? onPressed) {
    return SizedBox(
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: tokens.brand,
          foregroundColor: tokens.onBrand,
          disabledBackgroundColor: tokens.border,
          disabledForegroundColor: tokens.text3,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: _busy
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: tokens.text3),
              )
            : Text(label),
      ),
    );
  }
}
