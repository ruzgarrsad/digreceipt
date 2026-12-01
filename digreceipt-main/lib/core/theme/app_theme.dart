import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import '../constants/app_colors.dart';

/// Kullanıcının seçtiği tema (Sistem / Açık / Koyu). Seçim cihazda saklanır.
final themeModeProvider = StateNotifierProvider<ThemeModeController, ThemeMode>(
  (ref) => ThemeModeController(),
);

class ThemeModeController extends StateNotifier<ThemeMode> {
  ThemeModeController({ThemeMode initial = ThemeMode.system, Box<String>? box})
    : _box = box,
      super(initial);

  static const _boxName = 'settings';
  static const _key = 'themeMode';

  final Box<String>? _box;

  /// Kayıtlı tema seçimini okur. Hive daha önce başlatılmış olmalıdır.
  static Future<ThemeModeController> load() async {
    try {
      final box = await Hive.openBox<String>(_boxName);
      final saved = ThemeMode.values.where((m) => m.name == box.get(_key));
      return ThemeModeController(
        initial: saved.isEmpty ? ThemeMode.system : saved.first,
        box: box,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('Tema ayarı okunamadı: $e');
      return ThemeModeController();
    }
  }

  void set(ThemeMode mode) {
    state = mode;
    _box?.put(_key, mode.name);
  }
}

class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: brightness,
    ).copyWith(
      primary: isDark ? AppColors.accent : AppColors.primary,
      onPrimary: isDark ? const Color(0xFF032b22) : Colors.white,
      surface: isDark ? const Color(0xFF151b23) : Colors.white,
      onSurface: isDark ? const Color(0xFFe6edf3) : AppColors.textMain,
      onSurfaceVariant: isDark ? const Color(0xFF94a3b8) : AppColors.textLight,
      surfaceContainerLowest:
          isDark ? const Color(0xFF0d1117) : AppColors.background,
      surfaceContainerHigh:
          isDark ? const Color(0xFF1f2731) : const Color(0xFFf1f5f9),
      outlineVariant:
          isDark ? const Color(0xFF2d3743) : const Color(0xFFe2e8f0),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: scheme.surfaceContainerLowest,
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? scheme.surface : AppColors.primary,
        foregroundColor: isDark ? scheme.onSurface : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: isDark ? scheme.onSurface : Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: scheme.surface,
        selectedColor: AppColors.accent.withValues(alpha: isDark ? 0.25 : 0.18),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Tema seçimi için alt sayfa.
Future<void> showThemePicker(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder:
        (context) => Consumer(
          builder: (context, ref, _) {
            final mode = ref.watch(themeModeProvider);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Görünüm',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_outlined),
                            label: Text('Açık'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_outlined),
                            label: Text('Koyu'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.system,
                            icon: Icon(Icons.brightness_auto_outlined),
                            label: Text('Sistem'),
                          ),
                        ],
                        selected: {mode},
                        showSelectedIcon: false,
                        onSelectionChanged:
                            (s) => ref
                                .read(themeModeProvider.notifier)
                                .set(s.first),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
  );
}
