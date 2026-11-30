# Soundfont and asset policy

The built-in piano uses Frank Wen's FluidR3 GM, from version 3.1 of
[`fluid-soundfont`](https://deb.debian.org/debian/pool/main/f/fluid-soundfont/fluid-soundfont_3.1.orig.tar.gz).
Its [MIT license and contributor credits](../assets/licenses/FluidR3-GM.txt)
ship with the app.

`assets/soundfonts/FluidR3_GM.tar.xz` stores the bank losslessly in Git. The
Xcode **Embed FluidR3 GM** phase extracts it with the macOS system tar, verifies
its SHA-256, and places the 148,398,306-byte SF2 in `Contents/Resources` before
code signing. The native sampler opens that file directly. The SHA-256 of the
upstream `FluidR3_GM.sf2` is
`74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0`.

The SF2 picker accepts additional instruments from the user's Mac. Local
`*.sf2` files in `assets/soundfonts/` are ignored by Git.

The vendored MIDI plugin contains native dependencies required by the build;
do not exclude or remove those binaries as if they were optional soundfonts.

The bundled Satie scores are compressed MusicXML adaptations of the Mutopia
LilyPond editions. Evin Robertson dedicated the engraving of *Gymnopédie No. 1*
to the public domain. Knute Snortum's *Gnossienne No. 1* and the bundled
MusicXML adaptation use CC BY-SA 4.0. Each file includes its source and rights
in the MusicXML metadata. On macOS, **MelodyLearn → About MelodyLearn →
Credits and licenses** opens the bundled notices for the scores, soundfont,
fonts and software dependencies. [Gymnopédie source](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=37) ·
[Gnossienne source](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=2035)

The scores under `musicfiles/` and rendering goldens under `test/goldens/`
are used in regression tests. Generated `build/`, Pods, and Flutter caches are
ignored. Version `pubspec.lock` for repeatable application builds.

Application icon sizes in `macos/Runner/Assets.xcassets/AppIcon.appiconset` are
compiled by Xcode into the app bundle. The macOS app delegate also assigns the
bundled ICNS to the running application's Dock icon, and hosted native tests
verify it against that resource.
