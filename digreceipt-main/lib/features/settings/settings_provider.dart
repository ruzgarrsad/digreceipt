import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

/// Kullanıcının uygulama ayarları. Cihazda (Hive "settings" kutusu) saklanır.
@immutable
class AppSettings {
  const AppSettings({
    this.notificationsEnabled = true,
    this.notifyOnSave = true,
    this.notifyOnCategorized = true,
    this.autoCategorize = true,
    this.syncOnStartup = true,
  });

  /// Ana anahtar: kapalıysa hiçbir bildirim gösterilmez.
  final bool notificationsEnabled;

  /// Yeni fiş kaydedildiğinde bildirim.
  final bool notifyOnSave;

  /// AI fişin kategorisini belirlediğinde bildirim.
  final bool notifyOnCategorized;

  /// Yeni fişler AI ile otomatik kategorize edilsin mi.
  final bool autoCategorize;

  /// Uygulama açılırken fişler bulutla eşitlensin mi.
  final bool syncOnStartup;

  bool get shouldNotifyOnSave => notificationsEnabled && notifyOnSave;
  bool get shouldNotifyOnCategorized =>
      notificationsEnabled && notifyOnCategorized;

  AppSettings copyWith({
    bool? notificationsEnabled,
    bool? notifyOnSave,
    bool? notifyOnCategorized,
    bool? autoCategorize,
    bool? syncOnStartup,
  }) => AppSettings(
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    notifyOnSave: notifyOnSave ?? this.notifyOnSave,
    notifyOnCategorized: notifyOnCategorized ?? this.notifyOnCategorized,
    autoCategorize: autoCategorize ?? this.autoCategorize,
    syncOnStartup: syncOnStartup ?? this.syncOnStartup,
  );
}

final settingsProvider = StateNotifierProvider<SettingsController, AppSettings>(
  (ref) => SettingsController(),
);

class SettingsController extends StateNotifier<AppSettings> {
  SettingsController({AppSettings initial = const AppSettings(), Box<String>? box})
    : _box = box,
      super(initial);

  static const _boxName = 'settings';
  static const _notifications = 'notificationsEnabled';
  static const _notifyOnSave = 'notifyOnSave';
  static const _notifyOnCategorized = 'notifyOnCategorized';
  static const _autoCategorize = 'autoCategorize';
  static const _syncOnStartup = 'syncOnStartup';

  final Box<String>? _box;

  /// Kayıtlı ayarları okur. Hive daha önce başlatılmış olmalıdır.
  static Future<SettingsController> load() async {
    try {
      final box = await Hive.openBox<String>(_boxName);
      bool read(String key) => box.get(key) != 'false';
      return SettingsController(
        box: box,
        initial: AppSettings(
          notificationsEnabled: read(_notifications),
          notifyOnSave: read(_notifyOnSave),
          notifyOnCategorized: read(_notifyOnCategorized),
          autoCategorize: read(_autoCategorize),
          syncOnStartup: read(_syncOnStartup),
        ),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('Ayarlar okunamadı: $e');
      return SettingsController();
    }
  }

  void setNotificationsEnabled(bool value) =>
      _update(state.copyWith(notificationsEnabled: value), _notifications, value);

  void setNotifyOnSave(bool value) =>
      _update(state.copyWith(notifyOnSave: value), _notifyOnSave, value);

  void setNotifyOnCategorized(bool value) => _update(
    state.copyWith(notifyOnCategorized: value),
    _notifyOnCategorized,
    value,
  );

  void setAutoCategorize(bool value) =>
      _update(state.copyWith(autoCategorize: value), _autoCategorize, value);

  void setSyncOnStartup(bool value) =>
      _update(state.copyWith(syncOnStartup: value), _syncOnStartup, value);

  void _update(AppSettings next, String key, bool value) {
    state = next;
    _box?.put(key, value.toString());
  }
}
