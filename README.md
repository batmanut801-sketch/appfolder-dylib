# AppFolder

Unsigned arm64 iOS dylib that creates a folder for a sideloaded app, so the app
has a Documents folder even before it writes any file. Inject it when you sign
an IPA with LCSign or FlareStore. No jailbreak and no private APIs.

**Important:** the dylib only creates the folder. iOS shows an app's Documents
folder in the Files app under **On My iPhone > (the app)** only when the app's
Info.plist has these two keys:

- `UIFileSharingEnabled` = `true`
- `LSSupportsOpeningDocumentsInPlace` = `true`

iOS reads those keys at install time. So the IPA must have the keys **before**
you sign and install it. This repo includes a helper script,
`tools/add_files_keys.py`, that adds them to an IPA's Info.plist. See
[Info.plist keys](#infoplst-keys) below.

## What it does

| Step | What it does | Where |
| --- | --- | --- |
| Documents folder | Creates the app's Documents folder if it is missing | `<sandbox>/Documents` |
| Subfolder | Creates a subfolder named after the app's display name (`CFBundleDisplayName`, then `CFBundleName`). If no usable name exists, it uses `Files` | `<sandbox>/Documents/<AppName>` |
| Marker file | Creates `sample.txt` inside the subfolder if it is missing, so the folder is not empty | `<sandbox>/Documents/<AppName>/sample.txt` |
| Log | Logs `[AppFolder] loaded ...` and each step it took with `NSLog` (prefix `[AppFolder]`) and appends the lines to a log file | `<sandbox>/Documents/AppFolder.log` |

Example Console lines:

```
[AppFolder] loaded bundle=com.example.app
[AppFolder] Documents ready (/var/mobile/Containers/Data/Application/.../Documents)
[AppFolder] folder created at (.../Documents/Netcap)
[AppFolder] marker created at (.../Documents/Netcap/sample.txt)
```

It runs once, in a constructor when the dylib loads. It does not hook or change
any app behavior. It only uses public Foundation APIs (`NSFileManager`,
`NSBundle`, `NSSearchPathForDirectoriesInDomains`, `NSLog`).

## Download

Get `AppFolder.dylib` from the latest release:

https://github.com/batmanut801-sketch/appfolder-dylib/releases/latest/download/AppFolder.dylib

The file is unsigned. Your signing certificate signs it together with the app.

## Info.plist keys

A dylib cannot change this part. The Files app asks the system for apps that
declared file sharing in their Info.plist, and the system reads that at install
time. So to see the folder in Files:

1. Get a decrypted IPA of the app.
2. Add the two keys to `Payload/<App>.app/Info.plist` with the helper script:

   ```sh
   python3 tools/add_files_keys.py MyApp.ipa MyApp-files.ipa
   ```

   The script copies the IPA, sets `UIFileSharingEnabled` and
   `LSSupportsOpeningDocumentsInPlace` to `true`, and keeps the other keys.
   The output IPA can be any new file name.
3. Inject `AppFolder.dylib` into `MyApp-files.ipa` with LCSign or FlareStore.
4. Sign and install `MyApp-files.ipa`.

If the keys are missing, the dylib still creates the folder, the marker file
and the log inside the app's sandbox. The app just does not show that folder in
the Files app. You can still read `AppFolder.log` in the device log.

## Install with LCSign

1. Download `AppFolder.dylib` and the IPA you want to sign.
2. Run `tools/add_files_keys.py` on the IPA first if it does not have the two
   Info.plist keys.
3. Open LCSign and pick the patched IPA.
4. Go to the dylib / injected library option in the signing settings.
5. Add `AppFolder.dylib` as a dylib.
6. Sign the IPA and install it.
7. Open the app once. Then open the Files app and look under
   **On My iPhone > (the app)**. You should see the app-named folder with
   `sample.txt` inside.

## Install with FlareStore

1. Download `AppFolder.dylib` and the IPA you want to sign.
2. Run `tools/add_files_keys.py` on the IPA first if it does not have the two
   Info.plist keys.
3. In FlareStore, select the patched IPA.
4. Open the dylib / injected library option before you sign.
5. Add `AppFolder.dylib` to the list of injected libraries.
6. Sign and install the app.
7. Open the app once, then check **On My iPhone > (the app)** in the Files app.

The option name can differ a little between signer versions. Look for "dylib",
"inject", "tweak" or "injected library".

## How to test it

1. Patch, inject, sign and install the IPA.
2. Open the app once.
3. Open the Files app, tap **Browse**, then **On My iPhone**. Open the folder
   with the app's name. You should see the app-named subfolder and `sample.txt`.
4. Optional: connect the phone and check the log:

   ```sh
   idevicesyslog | grep AppFolder
   ```

   You should see `[AppFolder] loaded ...` and the lines for what it created.
   The same lines are in `Documents/AppFolder.log` inside the app's folder.

## Limits

- The dylib cannot make the folder appear in the Files app by itself. That
  needs the two Info.plist keys and a new install.
- Directions the app uses in code (for example a fixed path) are not changed.
  The dylib only creates the standard Documents folder and a subfolder in it.
- The dylib runs at app launch. It does nothing after that.
- It writes only inside the app's own sandbox.
- Tested target is iOS 15 or later on arm64. It is not built for the simulator
  or for 32-bit devices.

## How it was built

GitHub Actions workflow: `.github/workflows/build.yml`. Runner:
`macos-15-intel`. Compiler:

```sh
xcrun --sdk iphoneos clang -arch arm64 \
  -miphoneos-version-min=15.0 \
  -dynamiclib -fobjc-arc -O2 \
  -framework Foundation \
  -install_name @executable_path/AppFolder.dylib \
  Sources/AppFolder.m -o build/AppFolder.dylib
```

The workflow checks the binary with `file`, `lipo`, `otool` and `nm`, tests the
Info.plist helper script, uploads the artifact `AppFolder-dylib`, and publishes
the release `dylib-1` with the asset `AppFolder.dylib`. A new run replaces the
asset on the same release.

Local build on a Mac with Xcode:

```sh
make         # build/AppFolder.dylib
make verify  # file, lipo, otool, nm checks
```

## Source layout

| File | Purpose |
| --- | --- |
| `Sources/AppFolder.m` | Constructor, folder and marker creation, logging |
| `tools/add_files_keys.py` | Adds the two Info.plist keys to an IPA |
| `Makefile` | Local build and verify targets |
| `.github/workflows/build.yml` | Build, verify and release |

## License

MIT. See [LICENSE](LICENSE).

## Support

I'm here helping the community and would appreciate your help. Venmo me at https://venmo.com/u/Frank-Contreras-80
