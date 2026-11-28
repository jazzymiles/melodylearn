import 'package:flutter/material.dart';

/// Display choices live for the lifetime of the studio, including open dialogs.
class StudioPreferences extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;
  bool _focusMode = false;
  bool _keyboardVisible = true;

  ThemeMode get themeMode => _themeMode;
  bool get focusMode => _focusMode;
  bool get keyboardVisible => _keyboardVisible;

  void setThemeMode(ThemeMode value) {
    if (_themeMode == value) return;
    _themeMode = value;
    notifyListeners();
  }

  void setFocusMode(bool value) {
    if (_focusMode == value) return;
    _focusMode = value;
    notifyListeners();
  }

  void setKeyboardVisible(bool value) {
    if (_keyboardVisible == value) return;
    _keyboardVisible = value;
    notifyListeners();
  }
}

class StudioScope extends InheritedNotifier<StudioPreferences> {
  const StudioScope({
    super.key,
    required StudioPreferences preferences,
    required super.child,
  }) : super(notifier: preferences);

  static StudioPreferences of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<StudioScope>();
    assert(scope != null, 'StudioScope must wrap the studio.');
    return scope!.notifier!;
  }
}
