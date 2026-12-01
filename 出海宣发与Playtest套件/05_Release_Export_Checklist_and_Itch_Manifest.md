# Release desk · Godot 4.4.1 / itch.io

Build the six-scene native project on a macOS release host. The Web export below runs that same Godot demo. The separate 51-room WhaleForge campaign has its own distribution path. [Project settings](../Godot4_鲸魂曲原型工程/project.godot) · [Game controls and save behaviour](../Godot4_鲸魂曲原型工程/README.md)

## Release manifest

| itch channel | Source sent to butler | Player launch / host configuration |
| --- | --- | --- |
| osx-universal | macos/WhaleRequiem.zip | One Universal 2 .app bundle, with its executable mode preserved inside the ZIP. Tag macOS and test Gatekeeper on a downloaded copy. |
| windows-x64 | windows/ | Launch WhaleRequiem.exe with WhaleRequiem.pck beside it. Tag Windows. Keep any native libraries that the exporter places in the directory. |
| html5 | web/ | index.html at the root alongside index.js, index.wasm, index.pck and every emitted asset. Choose project kind HTML, mark **This file will be played in the browser**, enable click-to-play, allow fullscreen. |

Versioned payloads live below releases/VERSION in this kit. Each completed set contains sha256.json covering all files that enter the three channels. Compare this manifest when promoting the same build. For a manual itch upload, zip the **contents** of web/ or windows/ at the archive root. Butler accepts a directory or ZIP for the corresponding channel. [butler manual](https://itch.io/docs/butler/pushing.html) · [itch.io HTML5 packaging](https://itch.io/docs/creators/html5)

## Presets and host setup

Use a stable 4.4.1 editor binary and its matching standard export templates (Editor → Manage Export Templates). The script needs Bash, rsync and Python 3.9+ on the build host. The [preset template](export_presets.cfg) provides runnable local QA defaults. Its preset names match the command-line exporter exactly. [Godot CLI](https://docs.godotengine.org/en/4.4/tutorials/editor/command_line_tutorial.html)

| Section | Parameters and rationale |
| --- | --- |
| All | export_filter=all_resources, include_filter=*.json,*.txt. Game code reads the UI, audio manifest, sprite metadata and animation/collision data at runtime. Preserve the font license too. Tests, reference boards and design documents are excluded. |
| macOS | Universal architecture; replace org.example.whalerequiem with the team's bundle ID. Set short_version and monotonically increasing application/version. Built-in ad-hoc signing is the local QA default. Configure Developer ID signing, hardened runtime and notarization for public distribution. Verify the stapled candidate after download. [Godot macOS export](https://docs.godotengine.org/en/4.4/tutorials/export/exporting_for_macos.html) |
| Windows Desktop | x86_64, separate PCK, modify_resources=false for a reproducible unsigned QA candidate. Select the team’s Windows signing options/branding in a release preset when available. Validate the downloaded executable and resource pack together. [Godot Windows export](https://docs.godotengine.org/en/4.4/tutorials/export/exporting_for_windows.html) |
| Web | Existing GL Compatibility renderer, thread_support=false, extensions_support=false, focus on start. This permits a single-threaded embed without cross-origin isolation. Preserve filename case and all loader sidecars. Check first click for audio and keyboard focus. [Godot Web export](https://docs.godotengine.org/en/4.4/tutorials/export/exporting_for_web.html) |

For a signed candidate, make a private copy of the template, set identity/team/version and notarization in the macOS preset, and pass its path via PRESETS_FILE. Keep signing secrets in the release host's keychain or the exporter's environment. Set a release version matching the recorded build tag. The script copies the game into a fresh staging directory under the kit, imports there, exports all three platforms, validates structure, and publishes the complete set locally as one directory. On failure it drops staging and preserves previous versions.

## Operator commands

Run from this kit. Default mode prints all three fully quoted upload commands locally. It works without templates, butler, an account or a network connection.

```sh
./itch_butler_release.sh
./itch_butler_release.sh --dry-run demo-0.1.0-rc1 studio/whale-requiem
```

Build on the release host after installing the matching templates. To use release-specific settings, export PRESETS_FILE pointing to the team's private preset before running the command.

```sh
export GODOT_BIN="$HOME/Applications/Godot-4.4.1.app/Contents/MacOS/Godot"
./itch_butler_release.sh --build demo-0.1.0-rc1
python3 -m http.server 8080 --bind 127.0.0.1 --directory releases/demo-0.1.0-rc1/web
```

After host and device QA, an authorized operator signs in to butler and substitutes the actual account/game. The following command uploads to the three named channels. Check project visibility first. The script verifies every payload hash before the first upload. If the network fails between channels, rerun the same command for the same version; butler compares against each channel independently. To restore the previous release, push the retained earlier version and retest the download. [butler channel behaviour](https://itch.io/docs/butler/pushing.html)

```sh
./itch_butler_release.sh --push demo-0.1.0-rc1 actual-account/actual-game
```

## Submission sign-off · 25 checks

Build ____　operator ____　UTC date ____　review link ____　evidence folder ____ . Leave boxes open until someone has checked the candidate named here.

- [ ] 01 · Record immutable build tag, source revision, editor version and template version.
- [ ] 02 · Confirm the signed-in submission account, target edition, deadline/time zone and eligibility in the official portal.
- [ ] 03 · Replace studio, credits, email, territory and store/contact placeholders with approved values.
- [ ] 04 · Confirm font license, music and art rights, generated-art disclosure and approved credit wording for the target form.
- [ ] 05 · Run the kit validator and archive its pass output alongside the build tag.
- [ ] 06 · Compare exported build settings with all three approved presets and confirm GL Compatibility.
- [ ] 07 · Verify macOS bundle ID, displayed version, universal executable and distribution signing identity.
- [ ] 08 · Assess the unzipped downloaded Mac bundle with codesign and spctl, then launch it on a clean Mac.
- [ ] 09 · Open the Windows download on a clean x64 PC with its adjacent PCK and all exporter DLLs present.
- [ ] 10 · Serve the Web export over HTTP locally, then HTTPS at itch; inspect the console for missing/case-mismatched files and WASM errors.
- [ ] 11 · Test the itch iframe in two desktop browser engines, first-click audio, keyboard focus, fullscreen and exit.
- [ ] 12 · From a fresh profile, start in English, toggle 中文 and check that prompts, glyphs and end screen render correctly.
- [ ] 13 · Confirm keyboard/mouse controls on each platform, including right-edge aim, Shift grip and R reset.
- [ ] 14 · Finish the six-act Godot route on the candidate and record platform, result and build hash.
- [ ] 15 · Check one hard recoil, one muted soft hit, one rough grip and one slick slip against visible wall textures.
- [ ] 16 · Breach the deep pool, switch the wind valve, hang from the rough roof and release the first heavy anchor.
- [ ] 17 · Stand on the mirror bridge, verify three reflected skeletons, and fracture the core.
- [ ] 18 · Pass through the ghost body, take one head hit, witness all three holds, free the final anchor and shoot the teeth.
- [ ] 19 · Spend health, eat an orange, activate an altar, restart the application and use Continue to verify persisted state.
- [ ] 20 · Listen to all six music transitions, hard snap, breach, K17 and whale roar; inspect stutter and missing sounds.
- [ ] 21 · Check platform tags, Web embed flag, archive roots, download sizes and all three SHA-256 payload sets.
- [ ] 22 · Preview the capsule and cover in their actual slots. Fill every additional asset slot requested by the live store portal. [Steam graphic slots](https://partner.steamgames.com/doc/store/assets)
- [ ] 23 · Review the encoded 60 s trailer, 00:38 mute, readable English end card and working CTA destinations.
- [ ] 24 · From a signed-out browser test press assets, judge access/keys and playable demo. Supply separate gameplay documentation for IndieCade. [Submission requirements](https://www.indiecade.com/submissions/)
- [ ] 25 · Have a second person compare submitted metadata and screenshots to the delivered build, check the Steam demo release/Next Fest opt-in where applicable, and record the submission receipt. [Next Fest](https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest)
