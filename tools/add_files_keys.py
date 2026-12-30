#!/usr/bin/env python3
"""Add the two Info.plist keys that make an app's Documents folder appear in
the Files app under "On My iPhone" > <app name>.

Usage:
    python3 tools/add_files_keys.py input.ipa output.ipa

The script copies the IPA and sets these keys in Payload/<App>.app/Info.plist:
    UIFileSharingEnabled = true
    LSSupportsOpeningDocumentsInPlace = true

iOS reads these keys at install time, so you must install the patched IPA
again. Re-sign it after this step (for example in LCSign or FlareStore).
The app binary itself is not changed by this script.
"""

import argparse
import os
import plistlib
import sys
import zipfile

KEYS = {
    "UIFileSharingEnabled": True,
    "LSSupportsOpeningDocumentsInPlace": True,
}


def find_info_plist(names):
    matches = [
        n for n in names
        if n.startswith("Payload/")
        and n.endswith(".app/Info.plist")
        and n.count("/") == 2
    ]
    if not matches:
        raise SystemExit("Error: no Payload/<App>.app/Info.plist found in this IPA.")
    if len(matches) > 1:
        raise SystemExit("Error: more than one app bundle found: " + ", ".join(matches))
    return matches[0]


def patch_info_plist(data):
    try:
        plist = plistlib.loads(data)
    except Exception as exc:
        raise SystemExit(f"Error: cannot read Info.plist: {exc}")
    if not isinstance(plist, dict):
        raise SystemExit("Error: Info.plist is not a dictionary.")
    changed = False
    for key, value in KEYS.items():
        if plist.get(key) is not value:
            plist[key] = value
            changed = True
    # Binary plist is what Xcode puts in IPAs and what iOS expects.
    out = plistlib.dumps(plist, fmt=plistlib.FMT_BINARY, sort_keys=False)
    return out, plist, changed


def main():
    parser = argparse.ArgumentParser(
        description="Add UIFileSharingEnabled and LSSupportsOpeningDocumentsInPlace to an IPA."
    )
    parser.add_argument("input_ipa", help="Source IPA")
    parser.add_argument("output_ipa", help="Patched IPA to write (can be a new file)")
    args = parser.parse_args()

    src = os.path.abspath(args.input_ipa)
    dst = os.path.abspath(args.output_ipa)
    if not os.path.isfile(src):
        raise SystemExit(f"Error: input file not found: {src}")
    if src == dst:
        raise SystemExit("Error: output path must be different from input path.")

    tmp = dst + ".tmp"
    with zipfile.ZipFile(src, "r") as zin:
        info_path = find_info_plist(zin.namelist())
        app_name = os.path.basename(info_path)[: -len("/Info.plist")]
        bundle_name = None
        changed = False
        with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as zout:
            for item in zin.infolist():
                data = zin.read(item.filename)
                if item.filename == info_path:
                    data, plist, changed = patch_info_plist(data)
                    bundle_name = plist.get("CFBundleDisplayName") or plist.get("CFBundleName")
                new_item = zipfile.ZipInfo(item.filename, date_time=item.date_time)
                new_item.compress_type = item.compress_type
                new_item.external_attr = item.external_attr
                new_item.internal_attr = item.internal_attr
                new_item.create_system = item.create_system
                zout.writestr(new_item, data)

    os.replace(tmp, dst)
    label = bundle_name or app_name
    state = "added" if changed else "already set"
    print(f"Patched {info_path} in {os.path.basename(dst)}")
    print(f"  App name: {label}")
    print(f"  UIFileSharingEnabled = true ({state})")
    print(f"  LSSupportsOpeningDocumentsInPlace = true ({state})")
    print("Next: inject AppFolder.dylib if needed, then re-sign and install the IPA.")


if __name__ == "__main__":
    sys.exit(main())
