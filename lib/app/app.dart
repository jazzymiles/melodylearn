import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../features/practice/practice_controller.dart';
import '../features/practice/practice_screen.dart';
import '../services/studio_storage.dart';
import 'design_tokens.dart';
import 'l10n.dart';
import 'studio_preferences.dart';

class MelodyLearnApp extends StatefulWidget {
  const MelodyLearnApp({super.key, this.home, this.storage});
  final Widget? home;
  final StudioStorage? storage;

  @override
  State<MelodyLearnApp> createState() => _MelodyLearnAppState();
}

class _MelodyLearnAppState extends State<MelodyLearnApp>
    with WidgetsBindingObserver {
  final preferences = StudioPreferences();
  PracticeController? _managedController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.home == null) {
      final storage =
          widget.storage ??
          (Platform.environment.containsKey('FLUTTER_TEST')
              ? null
              : StudioStorage.defaultMacOS());
      _managedController = PracticeController(
        storage: storage,
        preferences: preferences,
      )..initialize();
    }
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _managedController?.dispose();
    preferences.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StudioScope(
    preferences: preferences,
    child: ListenableBuilder(
      listenable: preferences,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'MelodyLearn',
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        localeListResolutionCallback: L10n.resolveLocales,
        themeMode: preferences.themeMode,
        theme: _studioTheme(AppPalette.light, Brightness.light),
        darkTheme: _studioTheme(AppPalette.dark, Brightness.dark),
        home: widget.home ?? MelodyLearnHome(controller: _managedController),
      ),
    ),
  );
}

ThemeData _studioTheme(AppPalette colors, Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    brightness: brightness,
    seedColor: colors.primary,
    primary: colors.primary,
    onPrimary: colors.primaryForeground,
    primaryContainer: colors.primaryTint,
    onPrimaryContainer: colors.primary,
    surface: colors.surface,
    onSurface: colors.text,
    onSurfaceVariant: colors.textMuted,
    outline: colors.border,
    outlineVariant: colors.border,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Arial',
  );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadii.control),
  );
  return base.copyWith(
    scaffoldBackgroundColor: colors.background,
    dividerColor: colors.border,
    iconTheme: IconThemeData(color: colors.textMuted, size: 19),
    textTheme: base.textTheme
        .apply(bodyColor: colors.text, displayColor: colors.text)
        .copyWith(
          bodyMedium: TextStyle(color: colors.text, fontSize: 13, height: 1.45),
          bodySmall: TextStyle(
            color: colors.textMuted,
            fontSize: 11,
            height: 1.45,
          ),
          titleLarge: TextStyle(
            color: colors.text,
            fontSize: 23,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.5,
          ),
          titleMedium: TextStyle(
            color: colors.text,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        )
        .apply(fontFamily: 'Arial'),
    visualDensity: VisualDensity.compact,
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.surface),
        side: BorderSide(color: colors.border),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.surface),
        side: BorderSide(color: colors.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(40, 40),
        shape: shape,
        textStyle: const TextStyle(
          fontFamily: 'Arial',
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.text,
        side: BorderSide(color: colors.border),
        minimumSize: const Size(40, 40),
        shape: shape,
        textStyle: const TextStyle(
          fontFamily: 'Arial',
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.text,
        minimumSize: const Size(40, 40),
        shape: shape,
        textStyle: const TextStyle(
          fontFamily: 'Arial',
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        shape: shape,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.controlFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.control),
        borderSide: BorderSide(color: colors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.control),
        borderSide: BorderSide(color: colors.border),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: colors.primary,
      thumbColor: colors.primary,
      inactiveTrackColor: colors.border,
      overlayColor: colors.primary.withValues(alpha: 0.08),
      trackHeight: 3,
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.transparent
            : colors.border,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? colors.primary
            : colors.border,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? colors.primaryForeground
            : colors.surface,
      ),
    ),
  );
}
