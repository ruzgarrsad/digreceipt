import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../auth/services/auth_service.dart';
import '../auth/services/demo_session.dart';
import '../receipt/presentation/providers/receipt_provider.dart';
import 'notification_service.dart';
import 'settings_provider.dart';

/// Ana sayfada soldan açılan ayarlar menüsü.
class SettingsDrawer extends ConsumerWidget {
  const SettingsDrawer({super.key});

  void _toast(BuildContext context, String text, {Color? color}) =>
      _show(ScaffoldMessenger.of(context), text, color: color);

  static void _show(
    ScaffoldMessengerState messenger,
    String text, {
    Color? color,
  }) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  }

  Future<void> _toggleNotifications(
    BuildContext context,
    WidgetRef ref,
    bool enable,
  ) async {
    final controller = ref.read(settingsProvider.notifier);
    if (!enable) {
      controller.setNotificationsEnabled(false);
      return;
    }
    if (!NotificationService.isSupported) {
      controller.setNotificationsEnabled(true);
      return;
    }
    final granted = await NotificationService.requestPermission();
    if (!context.mounted) return;
    controller.setNotificationsEnabled(granted);
    if (!granted) {
      _toast(
        context,
        'Bildirim izni verilmedi. Telefonun Ayarlar > Uygulamalar > DigReceipt '
        '> Bildirimler bölümünden açabilirsiniz.',
        color: Colors.red,
      );
    }
  }

  Future<void> _sync(BuildContext context, WidgetRef ref) async {
    // Menü kapanınca bu context gider; mesajları ana sayfa gösterir.
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(receiptProvider.notifier);
    Navigator.pop(context);
    try {
      await notifier.syncWithCloud();
      _show(messenger, 'Fişler bulutla senkronize edildi.', color: AppColors.primary);
    } catch (e) {
      _show(messenger, 'Senkronizasyon başarısız: $e', color: Colors.red);
    }
  }

  Future<void> _resetPassword(
    BuildContext context,
    WidgetRef ref,
    String email,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final auth = ref.read(authServiceProvider);
    Navigator.pop(context);
    try {
      await auth.sendPasswordReset(email);
      _show(
        messenger,
        '$email adresine şifre sıfırlama bağlantısı gönderildi.',
        color: AppColors.primary,
      );
    } on AuthFailure catch (e) {
      _show(messenger, e.message, color: Colors.red);
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final demoActive = ref.read(demoSessionProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(
              demoActive ? 'Demo hesaptan çıkılsın mı?' : 'Çıkış yapılsın mı?',
            ),
            content: Text(
              demoActive
                  ? 'Fişleriniz bu cihazda kalır; demo hesabıyla tekrar '
                      'girdiğinizde yine görünür.'
                  : 'Fişleriniz bu cihazda kalır; tekrar giriş yaptığınızda '
                      'buluttan eşitlenir.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Vazgeç'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  'Çıkış yap',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
    );
    if (confirmed != true || !context.mounted) return;
    final auth = ref.read(authServiceProvider);
    final demo = ref.read(demoSessionProvider.notifier);
    final isDemo = ref.read(demoSessionProvider);
    Navigator.pop(context);
    if (isDemo) {
      demo.end();
    } else {
      await auth.signOut();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(authServiceProvider);
    final isDemo = ref.watch(demoSessionProvider);
    final user = isDemo ? null : ref.watch(authStateProvider).valueOrNull;
    final colors = Theme.of(context).colorScheme;

    final name = isDemo ? DemoSession.displayName : user?.displayName?.trim();
    final email = isDemo ? DemoSession.email : (user?.email ?? '');
    final title = (name != null && name.isNotEmpty) ? name : email;
    final initial = title.isNotEmpty ? title[0].toUpperCase() : '?';

    final themeLabel = switch (themeMode) {
      ThemeMode.light => 'Açık',
      ThemeMode.dark => 'Koyu',
      ThemeMode.system => 'Sistem',
    };

    return Drawer(
      child: Column(
        children: [
          _Header(
            initial: initial,
            title: title,
            email: email,
            badge: isDemo ? 'Demo · yalnızca bu cihaz' : null,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                const _SectionTitle('Bildirimler'),
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_outlined),
                  title: const Text('Bildirimlere izin ver'),
                  subtitle: Text(
                    settings.notificationsEnabled ? 'Açık' : 'Hiç bildirim gelmez',
                  ),
                  value: settings.notificationsEnabled,
                  onChanged: (v) => _toggleNotifications(context, ref, v),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.receipt_long_outlined),
                  title: const Text('Fiş kaydedildiğinde'),
                  value: settings.notifyOnSave,
                  onChanged:
                      settings.notificationsEnabled
                          ? controller.setNotifyOnSave
                          : null,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.auto_awesome_outlined),
                  title: const Text('AI kategoriyi belirlediğinde'),
                  value: settings.notifyOnCategorized,
                  onChanged:
                      settings.notificationsEnabled
                          ? controller.setNotifyOnCategorized
                          : null,
                ),
                const Divider(height: 24),
                const _SectionTitle('Fişler ve AI'),
                SwitchListTile(
                  secondary: const Icon(Icons.category_outlined),
                  title: const Text('Otomatik AI kategorileme'),
                  subtitle: const Text('Yeni fişlerin kategorisini AI belirler'),
                  value: settings.autoCategorize,
                  onChanged: controller.setAutoCategorize,
                ),
                if (isDemo)
                  ListTile(
                    leading: const Icon(Icons.cloud_off_outlined),
                    title: const Text('Bulut yedekleme kapalı'),
                    subtitle: const Text(
                      'Demo hesapta fişler yalnızca bu cihazda saklanır',
                    ),
                    enabled: false,
                  )
                else ...[
                  SwitchListTile(
                    secondary: const Icon(Icons.cloud_sync_outlined),
                    title: const Text('Açılışta bulutla eşitle'),
                    value: settings.syncOnStartup,
                    onChanged: controller.setSyncOnStartup,
                  ),
                  ListTile(
                    leading: const Icon(Icons.sync),
                    title: const Text('Şimdi senkronize et'),
                    onTap: () => _sync(context, ref),
                  ),
                ],
                const Divider(height: 24),
                const _SectionTitle('Görünüm'),
                ListTile(
                  leading: Icon(
                    Theme.of(context).brightness == Brightness.dark
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                  ),
                  title: const Text('Tema'),
                  trailing: Text(
                    themeLabel,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  onTap: () => showThemePicker(context, ref),
                ),
                const Divider(height: 24),
                const _SectionTitle('Hesap'),
                if (!isDemo && auth.usesPassword && email.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.lock_reset),
                    title: const Text('Şifremi değiştir'),
                    subtitle: const Text('E-postanıza sıfırlama bağlantısı gelir'),
                    onTap: () => _resetPassword(context, ref, email),
                  ),
                ListTile(
                  leading: const Icon(Icons.logout, color: Colors.red),
                  title: Text(
                    isDemo ? 'Demo hesaptan çık' : 'Çıkış yap',
                    style: const TextStyle(color: Colors.red),
                  ),
                  onTap: () => _signOut(context, ref),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'DigReceipt',
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.initial,
    required this.title,
    required this.email,
    this.badge,
  });

  final String initial;
  final String title;
  final String email;
  final String? badge;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.fromLTRB(
      20,
      MediaQuery.paddingOf(context).top + 24,
      20,
      20,
    ),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.primary, Color(0xFF064e3b)],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: AppColors.accent,
          child: Text(
            initial,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          title.isEmpty ? 'Hesabım' : title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        if (email.isNotEmpty && email != title) ...[
          const SizedBox(height: 2),
          Text(
            email,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        ],
        if (badge != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              badge!,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}
