# Soundfont and asset policy

The only bundled soundfont is `assets/soundfonts/TimGM.sf2`, declared explicitly
in `pubspec.yaml`. Other local SF2 files are optional instruments selected through
the app's SF2 picker and are ignored by Git. They are not deleted by this policy.

Do not replace the explicit asset entry with the whole soundfonts directory:
that local directory currently contains around 1.4 GB of instruments. Before
bundling another font, check its distribution license and measure the release
bundle size. Keep the license/attribution alongside the asset.

The vendored MIDI plugin contains native dependencies required by the build;
do not exclude or remove those binaries as if they were optional soundfonts.

Reference scores under `musicfiles/` and rendering goldens under `test/goldens/`
are retained for regression testing. Generated `build/`, Pods, and Flutter caches
are ignored. `pubspec.lock` should be versioned for repeatable application builds.

Application icon sizes in `macos/Runner/Assets.xcassets/AppIcon.appiconset` are
compiled by Xcode into the app bundle. The macOS app delegate also assigns the
bundled ICNS to the running application's Dock icon, and hosted native tests
verify it against that resource.
