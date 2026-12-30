#!/bin/sh
# Test the AppFolder .deb against a fake /Applications tree.
#
# Usage: sh tools/test_deb.sh path/to/com.frank.appfolder_1.0.0_iphoneos-arm64.deb
#
# Unpacks with dpkg-deb when it is installed. If not (macOS runner), unpacks
# with a small Python ar/tar reader instead. Set APPFOLDER_NO_DPKG=1 to force
# the Python unpacker even when dpkg-deb is present.
set -eu

DEB="${1:?usage: test_deb.sh <file.deb>}"
[ -f "$DEB" ] || { echo "deb not found: $DEB" >&2; exit 1; }

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/root" "$T/ctrl"

if [ "${APPFOLDER_NO_DPKG:-0}" != "1" ] && command -v dpkg-deb >/dev/null 2>&1; then
  echo "--- unpacking with dpkg-deb ---"
  dpkg-deb --info "$DEB"
  dpkg-deb --contents "$DEB"
  dpkg-deb -x "$DEB" "$T/root"
  dpkg-deb -e "$DEB" "$T/ctrl"
else
  echo "--- unpacking with Python ar/tar reader (no dpkg-deb) ---"
  python3 - "$DEB" "$T" <<'PYEOF'
import io, os, sys, tarfile

deb, dest = sys.argv[1], sys.argv[2]
data = open(deb, "rb").read()
assert data[:8] == b"!<arch>\n", "not an ar archive"
pos = 8
members = {}
while pos < len(data):
    header = data[pos:pos + 60]
    pos += 60
    name = header[:16].decode("ascii").strip().rstrip("/")
    size = int(header[48:58].decode("ascii").strip())
    members[name] = data[pos:pos + size]
    pos += size + (size % 2)
assert set(members) == {"debian-binary", "control.tar.gz", "data.tar.gz"}, set(members)
assert members["debian-binary"] == b"2.0\n", members["debian-binary"]

for member, out_dir in (("control.tar.gz", os.path.join(dest, "ctrl")),
                        ("data.tar.gz", os.path.join(dest, "root"))):
    with tarfile.open(fileobj=io.BytesIO(members[member]), mode="r:gz") as tar:
        for m in tar.getmembers():
            target = os.path.normpath(os.path.join(out_dir, m.name))
            assert target == out_dir or target.startswith(out_dir + os.sep), m.name
            if m.isdir():
                os.makedirs(target, exist_ok=True)
            elif m.isfile():
                os.makedirs(os.path.dirname(target), exist_ok=True)
                with open(target, "wb") as out:
                    out.write(tar.extractfile(m).read())
                os.chmod(target, m.mode)
            else:
                raise SystemExit("unexpected tar member: " + m.name)

control = open(os.path.join(dest, "ctrl", "control"), encoding="utf-8").read()
for field in ("Package: com.frank.appfolder", "Version: 1.0.0",
              "Architecture: iphoneos-arm64", "Depends: firmware (>= 14.0)",
              "Maintainer:", "Description:"):
    assert field in control, field
print("ar/tar structure OK")
PYEOF
fi

echo "--- checking unpacked files ---"
test -x "$T/root/var/jb/usr/bin/appfolder"
test -x "$T/ctrl/postinst"
test -f "$T/root/var/jb/usr/lib/appfolder/plist_edit.py"
test -f "$T/root/var/jb/etc/appfolder.conf"

mkdir -p "$T/fake/Applications/Demo.app"
python3 - "$T/fake/Applications/Demo.app/Info.plist" <<'PYEOF'
import plistlib, sys
plistlib.dump({
    "CFBundleDisplayName": "Demo",
    "CFBundleIdentifier": "com.example.demo",
    "CFBundleShortVersionString": "1.2",
    "Nested": {"A": 1, "B": ["x", "y"]},
}, open(sys.argv[1], "wb"), fmt=plistlib.FMT_BINARY)
PYEOF
cp "$T/fake/Applications/Demo.app/Info.plist" "$T/orig.plist"

export APPFOLDER_APP_PATHS="$T/fake/Applications"
export APPFOLDER_BIN="$T/root/var/jb/usr/bin/appfolder"

echo "--- postinst with no target must not edit anything ---"
"$T/ctrl/postinst" configure
cmp "$T/orig.plist" "$T/fake/Applications/Demo.app/Info.plist"
test ! -e "$T/fake/Applications/Demo.app/Info.plist.bak"

echo "--- postinst with APPFOLDER_APP=Demo ---"
OUT="$(APPFOLDER_APP=Demo "$T/ctrl/postinst" configure)"
printf '%s\n' "$OUT"
test -f "$T/fake/Applications/Demo.app/Info.plist.bak"
cmp "$T/orig.plist" "$T/fake/Applications/Demo.app/Info.plist.bak"
if [ -x /usr/libexec/PlistBuddy ]; then
  printf '%s\n' "$OUT" | grep -q 'Method: PlistBuddy' || {
    echo "expected the macOS PlistBuddy path to be used" >&2
    exit 1
  }
fi

echo "--- appfolder Other with PlistBuddy forced off (Python helper) ---"
mkdir -p "$T/fake/Applications/Other.app"
cp "$T/orig.plist" "$T/fake/Applications/Other.app/Info.plist"
OUT="$(APPFOLDER_PLISTBUDDY=none "$T/root/var/jb/usr/bin/appfolder" Other)"
printf '%s\n' "$OUT"
printf '%s\n' "$OUT" | grep -q 'Method: Python helper'
test -f "$T/fake/Applications/Other.app/Info.plist.bak"

echo "--- appfolder with unknown app must fail and edit nothing ---"
mkdir -p "$T/fake/Applications/Keep.app"
cp "$T/orig.plist" "$T/fake/Applications/Keep.app/Info.plist"
if "$T/root/var/jb/usr/bin/appfolder" NoSuchApp; then
  echo "expected failure for unknown app" >&2
  exit 1
fi
cmp "$T/orig.plist" "$T/fake/Applications/Keep.app/Info.plist"
test ! -e "$T/fake/Applications/Keep.app/Info.plist.bak"

echo "--- appfolder with no target must show usage and not edit ---"
if "$T/root/var/jb/usr/bin/appfolder" >/dev/null 2>&1; then
  echo "expected usage exit code" >&2
  exit 1
fi
test ! -e "$T/fake/Applications/Keep.app/Info.plist.bak"

echo "--- verifying only the two keys changed and backups match ---"
python3 - "$T" <<'PYEOF'
import os, plistlib, sys
t = sys.argv[1]
orig = plistlib.load(open(os.path.join(t, "orig.plist"), "rb"))
for app in ("Demo.app", "Other.app"):
    p = os.path.join(t, "fake", "Applications", app, "Info.plist")
    new = plistlib.load(open(p, "rb"))
    assert new["UIFileSharingEnabled"] is True, app
    assert new["LSSupportsOpeningDocumentsInPlace"] is True, app
    added = set(new) - set(orig)
    assert added == {"UIFileSharingEnabled", "LSSupportsOpeningDocumentsInPlace"}, (app, added)
    for key, value in orig.items():
        assert new[key] == value, (app, key)
    bak = plistlib.load(open(p + ".bak", "rb"))
    assert bak == orig, app
    print(app + " OK: only the two keys added, backup matches original")
PYEOF

echo "ALL DEB TESTS PASSED"
