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
| `.deb` (jailbroken only) | Adds the two Info.plist keys to one installed app on a jailbroken iPhone, after install, with a backup. Does not create folders or files. See [Jailbroken iPhone (deb)](#jailbroken-iphone-deb) | `/var/jb/Applications/<App>.app/Info.plist` (rootless) or `/Applications/<App>.app/Info.plist` (rootful) |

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

Deb package (jailbroken iPhone, rootless `iphoneos-arm64`):

https://github.com/batmanut801-sketch/appfolder-dylib/releases/latest/download/com.frank.appfolder_1.0.0_iphoneos-arm64.deb

## Jailbroken iPhone (deb)

The `.deb` does the Info.plist part on a jailbroken iPhone. **Architecture:
`iphoneos-arm64` (rootless).** Files go under `/var/jb`. The script also looks
in `/Applications` for rootful layouts, but the package is built for rootless
(Sileo/Zebra on iOS 15+ rootless jailbreaks).

What it installs:

| Path | Purpose |
| --- | --- |
| `/var/jb/usr/bin/appfolder` | Command that adds the two keys to ONE app's Info.plist |
| `/var/jb/usr/lib/appfolder/plist_edit.py` | Fallback helper used when `PlistBuddy` is not present |
| `/var/jb/etc/appfolder.conf` | Optional config with `APP=<AppName>` (kept as a config file) |

Install: open the `.deb` in Sileo or Zebra, or run as root:

```sh
dpkg -i com.frank.appfolder_1.0.0_iphoneos-arm64.deb
```

Usage (run as root, for example in a root shell):

```sh
appfolder Netcap
```

Or set the target in the config and run without an argument:

```sh
# edit /var/jb/etc/appfolder.conf and set: APP=Netcap
appfolder
```

Or pass the target to the installer with an env var (postinst uses it,
the package never picks an app by itself):

```sh
APPFOLDER_APP=Netcap dpkg -i com.frank.appfolder_1.0.0_iphoneos-arm64.deb
```

What it does:

- Finds `/var/jb/Applications/<App>.app/Info.plist` (rootless) or
  `/Applications/<App>.app/Info.plist` (rootful). Only that app is edited.
- Saves the original once as `Info.plist.bak`.
- Sets `UIFileSharingEnabled = true` and
  `LSSupportsOpeningDocumentsInPlace = true`. Other keys are not changed.
- Uses `PlistBuddy` when present (`/var/jb/usr/libexec/PlistBuddy` or
  `/usr/libexec/PlistBuddy`), otherwise the bundled Python helper (`python3`).
- Does not stop or restart the app. Quit and relaunch the app to load the new
  keys. No respring is needed unless the folder still does not show in Files.

Limits:

- Works only on a jailbroken device with write access to that app's bundle.
  Apps on a read-only volume cannot be patched this way.
- Rootless apps live in `/var/jb/Applications`. App Store apps in
  `/private/var/containers/Bundle/Application/...` are not in the search path,
  and their containers are not writable.
- For unsigned or sideloaded IPAs, the deb does not help. Add the keys before
  signing with `tools/add_files_keys.py` (see [Info.plist keys](#infoplst-keys)).
- The deb only edits Info.plist. It does not create the folder or
  `sample.txt`. Use `AppFolder.dylib` (or the app itself) for that.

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

The dylib job checks the binary with `file`, `lipo`, `otool` and `nm`, tests the
Info.plist helper script, uploads the artifact `AppFolder-dylib`, and publishes
the release `dylib-1` with the asset `AppFolder.dylib`. A new run replaces the
asset on the same release.

The deb jobs:

- `build-deb` runs on `macos-15-intel`. It builds
  `com.frank.appfolder_1.0.0_iphoneos-arm64.deb` from `deb/` with
  `tools/make_deb.py` (Python standard library only, so no `dpkg-deb` or
  Homebrew is needed. The Homebrew `dpkg` formula has no bottle for x86_64
  macOS 15 and builds from source, which is slow). It then runs
  `tools/test_deb.sh` on the runner: the deb is unpacked, the unpacked
  `postinst` and `appfolder` run against a fake `/Applications` tree with the
  real macOS `PlistBuddy` and with the Python helper, and the test checks that
  only the two keys changed, that `Info.plist.bak` matches the original, and
  that an unknown app or missing target changes nothing.
- `verify-deb` runs on `ubuntu-latest`. It unpacks the same artifact with the
  real `dpkg-deb` (`--info`, `--contents`, `-x`, `-e`) and runs the same
  `tools/test_deb.sh` checks.
- `publish-deb` publishes the release `deb-1` with the asset
  `com.frank.appfolder_1.0.0_iphoneos-arm64.deb`. A new run replaces the asset
  on the same release.

The deb is deterministic (fixed mtimes, root/root owners, md5sums included).

Local deb build and test (needs only Python 3; `dpkg-deb` is optional):

```sh
python3 tools/make_deb.py build
sh tools/test_deb.sh build/com.frank.appfolder_1.0.0_iphoneos-arm64.deb
```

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
| `tools/make_deb.py` | Builds the `.deb` from `deb/` with Python only |
| `tools/test_deb.sh` | Tests the `.deb` and postinst against a fake app tree |
| `Makefile` | Local build and verify targets |
| `deb/DEBIAN/control` | Deb package metadata (`iphoneos-arm64`) |
| `deb/DEBIAN/postinst` | Optional patch on install, only with a set target |
| `deb/var/jb/usr/bin/appfolder` | Command that patches one app's Info.plist |
| `deb/var/jb/usr/lib/appfolder/plist_edit.py` | Fallback helper when PlistBuddy is missing |
| `deb/var/jb/etc/appfolder.conf` | Optional `APP=<AppName>` config |
| `.github/workflows/build.yml` | Build, verify and release the dylib and the deb |

## License

MIT. See [LICENSE](LICENSE).

## Support

I'm here helping the community and would appreciate your help. Venmo me at https://venmo.com/u/Frank-Contreras-80
