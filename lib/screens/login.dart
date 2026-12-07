// Cloud account login/signup with email OTP when Supabase is configured.
// Local account remains as an offline fallback for unconfigured builds.
import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class LoginScreen extends StatefulWidget {
  final AppStore store;
  final VoidCallback onAuthenticated;
  const LoginScreen({
    super.key,
    required this.store,
    required this.onAuthenticated,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _businessName = TextEditingController();
  final _username = TextEditingController();
  final _identifier = TextEditingController();
  final _phone = TextEditingController();
  late final TextEditingController _email;
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _otp = TextEditingController();
  bool _otpSent = false;
  bool _obscure = true;
  bool _signUp = false;
  bool _forgot = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _signUp = !widget.store.cloudConfigured && !widget.store.hasAccount;
    _email = TextEditingController(text: widget.store.currentUserEmail);
    _name.text = widget.store.currentUserName;
    _businessName.text = widget.store.settings.businessName;
    _phone.text = widget.store.settings.phone;
    _username.text = widget.store.settings.username;
    _identifier.text = widget.store.settings.username.isNotEmpty
        ? widget.store.settings.username
        : widget.store.currentUserEmail;
  }

  @override
  void dispose() {
    _name.dispose();
    _businessName.dispose();
    _username.dispose();
    _identifier.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    if (widget.store.cloudConfigured) {
      if (!_otpSent) {
        error = _forgot
            ? await widget.store.startForgotPassword(_identifier.text)
            : _signUp
            ? await widget.store.startCloudRegister(
                name: _name.text,
                username: _username.text,
                businessName: _businessName.text,
                phone: _phone.text,
                email: _email.text,
                password: _password.text,
              )
            : await widget.store.startCloudLogin(
                identifier: _identifier.text,
                password: _password.text,
              );
        if (!mounted) return;
        setState(() {
          _busy = false;
          _otpSent = error == null;
          _error = error;
        });
        return;
      }
      error = _forgot
          ? await widget.store.resetPasswordWithOtp(
              code: _otp.text,
              newPassword: _password.text,
            )
          : await widget.store.verifyCloudOtp(
              name: _name.text,
              email: widget.store.pendingCloudEmail,
              code: _otp.text,
              businessName: _businessName.text,
              phone: _phone.text,
              username: _signUp
                  ? _username.text
                  : widget.store.pendingCloudUsername,
            );
    } else {
      error = _signUp
          ? await widget.store.registerAccount(
              name: _name.text,
              email: _email.text,
              password: _password.text,
            )
          : await widget.store.loginAccount(
              email: _email.text,
              password: _password.text,
            );
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    widget.onAuthenticated();
  }

  InputDecoration _decoration(String hint, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white54),
      prefixIcon: Icon(icon, color: Colors.white70),
      suffixIcon: suffix,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 32),
                const Center(child: EcomAuditLogo(size: 92)),
                const SizedBox(height: 14),
                const Text(
                  'Ecom Audit',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  widget.store.cloudConfigured
                      ? _forgot
                            ? 'Forgot Password'
                            : _signUp
                            ? 'Register'
                            : 'Login'
                      : _signUp
                      ? 'Create Account'
                      : 'Welcome Back',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.store.cloudConfigured
                      ? _forgot
                            ? _otpSent
                                  ? 'Verify OTP and set a new password'
                                  : 'Enter username/email to receive OTP'
                            : _otpSent
                            ? 'Enter the OTP code sent to your email'
                            : _signUp
                            ? 'Register your account'
                            : 'Login with username/email and password'
                      : _signUp
                      ? 'Create your account on this device'
                      : 'Sign in to continue',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 20),
                if (_signUp) ...[
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration('Full Name', Icons.person_outline),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Name is required'
                        : null,
                  ),
                  const SizedBox(height: 14),
                ],
                if (_signUp && widget.store.cloudConfigured) ...[
                  TextFormField(
                    controller: _username,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration(
                      'Username',
                      Icons.account_circle_outlined,
                    ),
                    validator: (v) => (v == null || v.trim().length < 3)
                        ? 'Username is required'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _businessName,
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration(
                      'Business Name',
                      Icons.storefront_outlined,
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Business name is required'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration(
                      'Mobile Number',
                      Icons.phone_outlined,
                    ),
                    validator: (v) => (v == null || v.trim().length < 10)
                        ? 'Enter your mobile number'
                        : null,
                  ),
                  const SizedBox(height: 14),
                ],
                if (widget.store.cloudConfigured && !_signUp && !_otpSent) ...[
                  TextFormField(
                    controller: _identifier,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration(
                      'Username or Email',
                      Icons.person_outline,
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Username or email is required'
                        : null,
                  ),
                  const SizedBox(height: 14),
                ],
                if (!widget.store.cloudConfigured || _signUp)
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration(
                      'Email Address',
                      Icons.alternate_email,
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Email address is required';
                      }
                      if (!v.contains('@') || !v.contains('.')) {
                        return 'Enter a valid email';
                      }
                      return null;
                    },
                  ),
                const SizedBox(height: 14),
                if (widget.store.cloudConfigured && _otpSent) ...[
                  TextFormField(
                    controller: _otp,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      letterSpacing: 6,
                    ),
                    decoration: _decoration('6-digit OTP', Icons.pin_outlined),
                    validator: (v) => (v == null || v.trim().length < 6)
                        ? 'Enter the 6-digit OTP code'
                        : null,
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _otpSent = false;
                            _otp.clear();
                            _error = null;
                          }),
                    child: const Text('Use a different email / resend OTP'),
                  ),
                ],
                if ((!_otpSent && !_forgot) || (_forgot && _otpSent)) ...[
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration(
                      _forgot ? 'New Password' : 'Password',
                      Icons.lock_outline,
                      suffix: IconButton(
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: Colors.white70,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Password is required';
                      if ((_signUp || _forgot) && v.length < 6) {
                        return 'Password must be at least 6 characters';
                      }
                      return null;
                    },
                  ),
                  if (_signUp || (_forgot && _otpSent)) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _confirmPassword,
                      obscureText: _obscure,
                      style: const TextStyle(color: Colors.white),
                      decoration: _decoration(
                        'Confirm Password',
                        Icons.lock_outline,
                      ),
                      validator: (v) =>
                          v != _password.text ? 'Passwords do not match' : null,
                    ),
                  ],
                ],
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ],
                if (!_signUp && !widget.store.cloudConfigured)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Forgot Password'),
                          content: const Text(
                            'This account is stored only on this device, so there is no email password reset. Keep your password safe.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('OK'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text(
                        'Forgot Password?',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                if (widget.store.cloudConfigured && !_signUp && !_otpSent)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _forgot = !_forgot;
                              _error = null;
                              _password.clear();
                              _confirmPassword.clear();
                            }),
                      child: Text(
                        _forgot ? 'Back to Login' : 'Forgot Password?',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          widget.store.cloudConfigured
                              ? (_forgot
                                    ? _otpSent
                                          ? 'Verify OTP & Change Password'
                                          : 'Send OTP'
                                    : _otpSent
                                    ? 'Verify OTP'
                                    : _signUp
                                    ? 'Register'
                                    : 'Login')
                              : _signUp
                              ? 'Sign Up'
                              : 'Login',
                        ),
                ),
                const SizedBox(height: 18),
                Text(
                  widget.store.cloudConfigured
                      ? 'Your details are saved securely in your account. Courier credentials stay on this device.'
                      : 'Your account and business data stay on this device.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 18),
                if (!_otpSent && !_forgot)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _signUp
                            ? 'Already have an account? '
                            : "Don't have an account? ",
                        style: const TextStyle(color: Colors.white70),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _signUp = !_signUp;
                                _error = null;
                              }),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          _signUp ? 'Login' : 'Register',
                          style: const TextStyle(
                            color: AppColors.primaryLight,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
