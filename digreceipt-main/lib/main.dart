import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'features/ai/presentation/assistant_page.dart';
import 'features/ai/services/gemini_service.dart';
import 'features/ai/services/receipt_assistant.dart';
import 'features/ai/services/receipt_categorizer.dart';
import 'features/auth/presentation/pages/auth_gate.dart';
import 'features/auth/services/demo_session.dart';
import 'features/receipt/data/receipt_repository.dart';
import 'features/receipt/presentation/providers/receipt_provider.dart';
import 'features/settings/notification_service.dart';
import 'features/settings/settings_provider.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await _initFirebase();
  final results = await Future.wait([_openRepository(), _initAi()]);
  // Hive, fiş deposu açılırken başlatılır; tema ayarı ondan sonra okunur
  final themeController = await ThemeModeController.load();
  final settingsController = await SettingsController.load();
  final demoSession = await DemoSession.load();
  await NotificationService.init();

  runApp(
    // ProviderScope, Riverpod state'lerinin çalışması için uygulamayı sarmalar
    ProviderScope(
      overrides: [
        themeModeProvider.overrideWith((ref) => themeController),
        settingsProvider.overrideWith((ref) => settingsController),
        demoSessionProvider.overrideWith((ref) => demoSession),
        receiptRepositoryProvider.overrideWithValue(
          results[0] as ReceiptRepository,
        ),
        receiptCategorizerProvider.overrideWithValue(
          results[1] as ReceiptCategorizer,
        ),
        receiptAssistantProvider.overrideWithValue(
          results[1] is GeminiCategorizer
              ? GeminiAssistant()
              : UnavailableAssistant('Firebase yapılandırılmadı'),
        ),
      ],
      child: const DigReceiptApp(),
    ),
  );
}

Future<void> _initFirebase() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    if (kDebugMode) debugPrint('Firebase başlatılamadı: $e');
  }
}

Future<ReceiptRepository> _openRepository() async {
  try {
    return await EncryptedReceiptRepository.open();
  } catch (e) {
    if (kDebugMode) debugPrint('Şifreli depolama açılamadı: $e');
    return InMemoryReceiptRepository();
  }
}

Future<ReceiptCategorizer> _initAi() async {
  try {
    if (Firebase.apps.isEmpty) {
      throw StateError('Firebase yapılandırılmadı');
    }
    // App Check: Gemini isteklerinin gerçek uygulamadan geldiğini kanıtlar.
    // Geliştirirken "debug" sağlayıcı kullanılır (KURULUM.md, adım 5).
    // Debug jetonu koda yazılmaz; Git'e girmeyen bir dosyadan verilir:
    // flutter run --dart-define-from-file=app_check_debug.json
    const debugTokenValue = String.fromEnvironment('APP_CHECK_DEBUG_TOKEN');
    const debugToken = debugTokenValue == '' ? null : debugTokenValue;
    await FirebaseAppCheck.instance.activate(
      providerAndroid:
          kDebugMode
              ? const AndroidDebugProvider(debugToken: debugToken)
              : const AndroidPlayIntegrityProvider(),
      providerApple:
          kDebugMode
              ? const AppleDebugProvider(debugToken: debugToken)
              : const AppleAppAttestWithDeviceCheckFallbackProvider(),
      // Tarayıcı: geliştirmede debug jetonu, yayında reCAPTCHA Enterprise
      providerWeb:
          kDebugMode
              ? WebDebugProvider(debugToken: debugToken)
              : ReCaptchaEnterpriseProvider(
                const String.fromEnvironment('RECAPTCHA_SITE_KEY'),
              ),
    );
    return GeminiCategorizer();
  } catch (e) {
    if (kDebugMode) debugPrint('AI devre dışı: $e');
    return UnavailableCategorizer('Firebase yapılandırılmadı: $e');
  }
}

class DigReceiptApp extends ConsumerWidget {
  const DigReceiptApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'DigReceipt',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      home: const AuthGate(),
    );
  }
}
