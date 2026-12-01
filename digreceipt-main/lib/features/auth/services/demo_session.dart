import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

/// Firebase gerektirmeyen yerel demo hesabı.
///
/// Demo modunda giriş yapılmış bir Firebase kullanıcısı yoktur; fişler
/// yalnızca bu cihazda (şifreli Hive deposunda) tutulur ve buluta gitmez.
/// Seçim cihazda saklanır, uygulama yeniden açılınca demo devam eder.
final demoSessionProvider = StateNotifierProvider<DemoSession, bool>(
  (ref) => DemoSession(),
);

class DemoSession extends StateNotifier<bool> {
  DemoSession({bool initial = false, Box<String>? box})
    : _box = box,
      super(initial);

  static const _boxName = 'settings';
  static const _key = 'demoMode';

  static const displayName = 'Demo Kullanıcı';
  static const email = 'demo@digreceipt.app';

  final Box<String>? _box;

  /// Kayıtlı demo durumunu okur. Hive daha önce başlatılmış olmalıdır.
  static Future<DemoSession> load() async {
    try {
      final box = await Hive.openBox<String>(_boxName);
      return DemoSession(initial: box.get(_key) == 'true', box: box);
    } catch (e) {
      if (kDebugMode) debugPrint('Demo durumu okunamadı: $e');
      return DemoSession();
    }
  }

  void start() => _set(true);

  void end() => _set(false);

  void _set(bool value) {
    state = value;
    _box?.put(_key, value.toString());
  }
}
