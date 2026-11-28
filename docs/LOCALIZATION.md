# Localization

MelodyLearn supports `en`, `ru`, `it`, `fr`, `de`, and `es`.
It selects the first supported language in the operating system's preferred
languages, matching regional variants by language (`fr-CA` → `fr`, for example).
If none match, it uses English. macOS also exposes these languages in its
per-application language settings; relaunch after changing the app's language.

Application messages are centralized in `lib/app/l10n_messages.dart` and exposed
through named getters and methods in `lib/app/l10n.dart`. Every catalog must have
the same keys and named placeholders. Parameters are substituted in one pass,
so filenames and device names containing braces remain unchanged. Musical note
letters, imported score titles, composer names, file formats and device names
retain their original spelling. Major/minor labels are translated.

`MelodyLearnApp` registers Flutter's Material, Cupertino and Widgets localization
delegates and uses the same locale resolution as the application messages.
Native macOS menu translations are in `macos/Runner/{language}.lproj/MainMenu.strings`,
registered under the MainMenu variant group in the Xcode project. English uses
the Base XIB. Bundle languages are declared in `macos/Runner/Info.plist`.

When adding or changing a message, update all six catalogs and its named API.
When changing a native menu, update its `objectID.title` entry in every strings
file. Run `flutter analyze`, `flutter test`, and a macOS release build. The
localization tests check catalog completeness, placeholders, system language
selection, Flutter delegates, and the practice screen, settings, score picker
and focus mode in all six languages at 800×600 and 1031×827.
