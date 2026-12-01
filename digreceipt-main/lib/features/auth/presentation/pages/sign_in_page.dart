import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../receipt/data/sample_receipts.dart';
import '../../../receipt/presentation/providers/receipt_provider.dart';
import '../../services/auth_service.dart';
import '../../services/demo_session.dart';

enum _AuthMode { signIn, register }

class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key, this.configurationError});

  final Object? configurationError;

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  _AuthMode _mode = _AuthMode.signIn;
  bool _emailBusy = false;
  bool _googleBusy = false;
  bool _obscurePassword = true;
  String? _errorMessage;
  String? _infoMessage;

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  bool get _busy => _emailBusy || _googleBusy;

  @override
  void dispose() {
    _intro.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _setMode(_AuthMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _errorMessage = null;
      _infoMessage = null;
    });
    _formKey.currentState?.reset();
  }

  Future<void> _submitEmail() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _emailBusy = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    final service = ref.read(authServiceProvider);
    try {
      // Başarılı girişte AuthGate bu sayfayı kendisi kapatır.
      if (_mode == _AuthMode.signIn) {
        await service.signInWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
        );
      } else {
        await service.registerWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
          displayName: _nameController.text,
        );
      }
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'İşlem tamamlanamadı. Tekrar deneyin.');
      }
    } finally {
      if (mounted) setState(() => _emailBusy = false);
    }
  }

  Future<void> _forgotPassword() async {
    if (_busy) return;
    final email = _emailController.text.trim();
    if (!_looksLikeEmail(email)) {
      setState(() {
        _infoMessage = null;
        _errorMessage =
            'Şifre sıfırlama bağlantısı için önce e-posta adresinizi yazın.';
      });
      return;
    }
    setState(() {
      _emailBusy = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      await ref.read(authServiceProvider).sendPasswordReset(email);
      if (mounted) {
        setState(
          () =>
              _infoMessage =
                  '$email adresine şifre sıfırlama bağlantısı gönderildi. '
                  'Gelen kutunuzu (ve spam klasörünü) kontrol edin.',
        );
      }
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _emailBusy = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_busy) return;
    setState(() {
      _googleBusy = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      await ref.read(authServiceProvider).signInWithGoogle();
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Giriş yapılamadı. Lütfen tekrar deneyin.',
        );
      }
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  /// Firebase'e bağlanmadan yerel demo hesabıyla girer. Liste boşsa birkaç
  /// örnek fiş eklenir ki uygulama hemen denenebilsin.
  Future<void> _startDemo() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final receipts = ref.read(receiptProvider.notifier);
    ref.read(demoSessionProvider.notifier).start();
    // AuthGate bu sayfayı kapatır; fişler arka planda eklenir.
    await receipts.addStarterReceipts(demoStarterReceipts());
  }

  Animation<double> _interval(double begin, double end) => CurvedAnimation(
    parent: _intro,
    curve: Interval(begin, end, curve: Curves.easeOutCubic),
  );

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(authServiceProvider);
    final configurationError =
        widget.configurationError != null || !service.isConfigured;

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primary, Color(0xFF064e3b), AppColors.secondary],
            stops: [0, 0.45, 1],
          ),
        ),
        child: Stack(
          children: [
            const _BackgroundDecor(),
            SafeArea(
              child: LayoutBuilder(
                builder:
                    (context, constraints) => SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 32,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight - 64,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _Reveal(
                                  animation: _interval(0, 0.6),
                                  child: const _Hero(),
                                ),
                                const SizedBox(height: 32),
                                _Reveal(
                                  animation: _interval(0.25, 0.85),
                                  child: _buildCard(
                                    context,
                                    configurationError: configurationError,
                                    googleSupported:
                                        service.isPlatformSupported,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                _Reveal(
                                  animation: _interval(0.5, 1),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.lock_outline,
                                        size: 14,
                                        color: Colors.white.withValues(
                                          alpha: 0.7,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'Fişleriniz cihazınızda AES-256 ile '
                                          'şifrelenir.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.white.withValues(
                                              alpha: 0.7,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(
    BuildContext context, {
    required bool configurationError,
    required bool googleSupported,
  }) {
    final colors = Theme.of(context).colorScheme;
    final isRegister = _mode == _AuthMode.register;
    final enabled = !configurationError && !_busy;

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 40,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<_AuthMode>(
              segments: const [
                ButtonSegment(
                  value: _AuthMode.signIn,
                  icon: Icon(Icons.login),
                  label: Text('Giriş yap'),
                ),
                ButtonSegment(
                  value: _AuthMode.register,
                  icon: Icon(Icons.person_add_alt_1_outlined),
                  label: Text('Kayıt ol'),
                ),
              ],
              selected: {_mode},
              showSelectedIcon: false,
              onSelectionChanged: _busy ? null : (s) => _setMode(s.first),
            ),
            const SizedBox(height: 20),
            Text(
              isRegister ? 'Hesap oluşturun' : 'Tekrar hoş geldiniz',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              isRegister
                  ? 'Fişleriniz hesabınıza bağlanır ve tüm cihazlarınızda '
                      'eşitlenir.'
                  : 'E-posta ve şifrenizle giriş yapın.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: colors.onSurfaceVariant,
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              child: Column(
                children: [
                  if (configurationError) ...[
                    const SizedBox(height: 16),
                    const _Notice(
                      icon: Icons.settings_outlined,
                      color: Color(0xFFb45309),
                      message:
                          'Firebase başlatılamadı. Firebase ayarlarını kontrol '
                          'edip uygulamayı yeniden başlatın.',
                    ),
                  ],
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    _Notice(
                      icon: Icons.error_outline,
                      color: const Color(0xFFdc2626),
                      message: _errorMessage!,
                      onDismiss: () => setState(() => _errorMessage = null),
                    ),
                  ],
                  if (_infoMessage != null) ...[
                    const SizedBox(height: 16),
                    _Notice(
                      icon: Icons.mark_email_read_outlined,
                      color: const Color(0xFF059669),
                      message: _infoMessage!,
                      onDismiss: () => setState(() => _infoMessage = null),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              child:
                  isRegister
                      ? Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextFormField(
                          controller: _nameController,
                          enabled: enabled,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.name],
                          decoration: _inputDecoration(
                            context,
                            label: 'Ad Soyad (isteğe bağlı)',
                            icon: Icons.person_outline,
                          ),
                        ),
                      )
                      : const SizedBox(width: double.infinity),
            ),
            TextFormField(
              controller: _emailController,
              enabled: enabled,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              decoration: _inputDecoration(
                context,
                label: 'E-posta',
                icon: Icons.alternate_email,
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return 'E-posta adresinizi girin.';
                if (!_looksLikeEmail(email)) return 'Geçerli bir e-posta girin.';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passwordController,
              enabled: enabled,
              obscureText: _obscurePassword,
              textInputAction:
                  isRegister ? TextInputAction.next : TextInputAction.done,
              autofillHints: [
                isRegister ? AutofillHints.newPassword : AutofillHints.password,
              ],
              onFieldSubmitted: isRegister ? null : (_) => _submitEmail(),
              decoration: _inputDecoration(
                context,
                label: 'Şifre',
                icon: Icons.lock_outline,
              ).copyWith(
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Şifreyi göster' : 'Şifreyi gizle',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed:
                      () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              validator: (value) {
                final password = value ?? '';
                if (password.isEmpty) return 'Şifrenizi girin.';
                if (isRegister && password.length < 6) {
                  return 'Şifre en az 6 karakter olmalı.';
                }
                return null;
              },
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              child:
                  isRegister
                      ? Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: TextFormField(
                          controller: _confirmController,
                          enabled: enabled,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submitEmail(),
                          decoration: _inputDecoration(
                            context,
                            label: 'Şifre (tekrar)',
                            icon: Icons.lock_reset,
                          ),
                          validator:
                              (value) =>
                                  value != _passwordController.text
                                      ? 'Şifreler eşleşmiyor.'
                                      : null,
                        ),
                      )
                      : Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: enabled ? _forgotPassword : null,
                          child: const Text('Şifremi unuttum'),
                        ),
                      ),
            ),
            SizedBox(height: isRegister ? 20 : 8),
            _PrimaryButton(
              loading: _emailBusy,
              onPressed: enabled ? _submitEmail : null,
              label: isRegister ? 'Hesap oluştur' : 'Giriş yap',
            ),
            if (googleSupported) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'veya',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),
              const SizedBox(height: 18),
              _GoogleButton(
                loading: _googleBusy,
                onPressed: enabled ? _signInWithGoogle : null,
              ),
            ],
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _busy ? null : _startDemo,
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('Demo hesapla dene'),
              style: TextButton.styleFrom(
                foregroundColor: colors.primary,
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              'Hesap gerekmez · Fişler yalnızca bu cihazda kalır',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Text(
              'Devam ederek fişlerinizin hesabınıza özel olarak saklanmasını '
              'kabul etmiş olursunuz.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String label,
    required IconData icon,
  }) {
    final colors = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
      filled: true,
      fillColor: colors.surfaceContainerHigh.withValues(alpha: 0.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(colors.outlineVariant),
      enabledBorder: border(colors.outlineVariant),
      focusedBorder: border(colors.primary, 1.6),
      errorBorder: border(const Color(0xFFdc2626)),
      focusedErrorBorder: border(const Color(0xFFdc2626), 1.6),
    );
  }
}

bool _looksLikeEmail(String value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());

/// Logo, uygulama adı ve kısa tanıtım.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.accent, Color(0xFF059669)],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.accent.withValues(alpha: 0.45),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: const Icon(Icons.receipt_long, size: 42, color: Colors.white),
      ),
      const SizedBox(height: 20),
      const Text(
        'DigReceipt',
        style: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: Colors.white,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Kâğıt fişlere veda edin. Dokunun, kaydedin, düzenli kalın.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 15,
          height: 1.4,
          color: Colors.white.withValues(alpha: 0.82),
        ),
      ),
      const SizedBox(height: 18),
      const Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          _FeatureChip(icon: Icons.nfc, label: 'NFC ile fiş'),
          _FeatureChip(icon: Icons.auto_awesome, label: 'AI kategoriler'),
          _FeatureChip(icon: Icons.cloud_done_outlined, label: 'Bulut yedek'),
        ],
      ),
    ],
  );
}

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.accent),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ],
    ),
  );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.loading,
    required this.onPressed,
    required this.label,
  });

  final bool loading;
  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final foreground = isDark ? AppColors.secondary : Colors.white;
    return SizedBox(
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: isDark ? AppColors.accent : AppColors.secondary,
          foregroundColor: foreground,
          disabledBackgroundColor: colors.surfaceContainerHigh,
          disabledForegroundColor: colors.onSurfaceVariant,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child:
              loading
                  ? SizedBox(
                    key: const ValueKey('loading'),
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: colors.onSurfaceVariant,
                    ),
                  )
                  : Text(label, key: ValueKey(label)),
        ),
      ),
    );
  }
}

class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.loading, required this.onPressed});

  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.onSurface,
          side: BorderSide(color: colors.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFe2e8f0)),
                ),
                child: const Text(
                  'G',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF4285F4),
                    height: 1,
                  ),
                ),
              ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                loading ? 'Bağlanıyor...' : 'Google ile devam et',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.message,
    required this.color,
    this.onDismiss,
  });

  final IconData icon;
  final String message;
  final Color color;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: 0.25)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 13, height: 1.4),
            ),
          ),
        ),
        if (onDismiss != null)
          InkResponse(
            onTap: onDismiss,
            radius: 18,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(Icons.close, size: 18, color: color),
            ),
          ),
      ],
    ),
  );
}

/// Arka plandaki yumuşak dekoratif daireler.
class _BackgroundDecor extends StatelessWidget {
  const _BackgroundDecor();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      children: [
        Positioned(
          top: -120,
          right: -80,
          child: _Blob(
            size: 320,
            color: AppColors.accent.withValues(alpha: 0.18),
          ),
        ),
        Positioned(
          bottom: -140,
          left: -100,
          child: _Blob(size: 360, color: Colors.white.withValues(alpha: 0.06)),
        ),
      ],
    ),
  );
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

/// Aşağıdan yukarı kayarak beliren giriş animasyonu.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: animation,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.08),
        end: Offset.zero,
      ).animate(animation),
      child: child,
    ),
  );
}
