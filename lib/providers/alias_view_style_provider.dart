import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'alias_view_style_provider.g.dart';

/// Alias list display mode.
enum AliasViewStyle { tab, list }

@Riverpod(keepAlive: true)
class AliasViewStyleSetting extends _$AliasViewStyleSetting {
  static const String _prefsKey = 'alias_view_style';

  @override
  AliasViewStyle build() => AliasViewStyle.tab;

  /// Load persisted preference from SharedPreferences.
  Future<void> loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_prefsKey);
    state = _parse(value);
  }

  /// Update the view style and persist.
  Future<void> setStyle(AliasViewStyle style) async {
    state = style;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, style.name);
  }

  AliasViewStyle _parse(String? value) {
    if (value == null) return AliasViewStyle.tab;
    return AliasViewStyle.values.byName(value);
  }
}
