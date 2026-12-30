#!/usr/bin/env python3
"""Fallback helper for the AppFolder deb when PlistBuddy is not present.

Sets only these keys in one Info.plist:
    UIFileSharingEnabled = true
    LSSupportsOpeningDocumentsInPlace = true
It keeps all other keys and keeps the file mode.
Usage: python3 plist_edit.py /path/to/App.app/Info.plist
"""

import os
import plistlib
import stat
import sys

KEYS = ("UIFileSharingEnabled", "LSSupportsOpeningDocumentsInPlace")


def main():
    if len(sys.argv) != 2:
        raise SystemExit("Usage: plist_edit.py <Info.plist>")
    path = sys.argv[1]
    with open(path, "rb") as handle:
        plist = plistlib.load(handle)
    if not isinstance(plist, dict):
        raise SystemExit("Error: Info.plist is not a dictionary.")
    for key in KEYS:
        plist[key] = True
    data = plistlib.dumps(plist, fmt=plistlib.FMT_BINARY, sort_keys=False)
    mode = stat.S_IMODE(os.stat(path).st_mode)
    tmp = path + ".appfolder.tmp"
    with open(tmp, "wb") as handle:
        handle.write(data)
    os.chmod(tmp, mode)
    os.replace(tmp, path)
    print("Set UIFileSharingEnabled and LSSupportsOpeningDocumentsInPlace in " + path)


if __name__ == "__main__":
    sys.exit(main())
