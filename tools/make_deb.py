#!/usr/bin/env python3
"""Build the AppFolder .deb from deb/ using only the Python standard library.

This avoids a dependency on dpkg-deb or Homebrew (the Homebrew dpkg formula has
no bottle for x86_64 macOS 15, so it builds from source and is slow).

Usage:
    python3 tools/make_deb.py [output_dir]

Output:
    <output_dir>/<Package>_<Version>_<Architecture>.deb  (default: build/)
"""

import gzip
import hashlib
import io
import os
import stat
import sys
import tarfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEB_DIR = os.path.join(ROOT, "deb")
MTIME = 0


def read_control():
    path = os.path.join(DEB_DIR, "DEBIAN", "control")
    fields = {}
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            if ":" in line and line[0] not in " \t":
                key, value = line.split(":", 1)
                fields[key.strip()] = value.strip()
    for key in ("Package", "Version", "Architecture"):
        if not fields.get(key):
            raise SystemExit(f"Error: missing {key} in deb/DEBIAN/control")
    return fields


def tar_gz(entries):
    """entries: list of (arcname, data, mode, is_dir)."""
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w", format=tarfile.GNU_FORMAT) as tar:
        for arcname, data, mode, is_dir in entries:
            info = tarfile.TarInfo(arcname)
            info.uid = 0
            info.gid = 0
            info.uname = "root"
            info.gname = "root"
            info.mtime = MTIME
            info.mode = mode
            if is_dir:
                info.type = tarfile.DIRTYPE
                tar.addfile(info)
            else:
                info.size = len(data)
                tar.addfile(info, io.BytesIO(data))
    out = io.BytesIO()
    with gzip.GzipFile(filename="", mode="wb", fileobj=out, mtime=MTIME) as gz:
        gz.write(buf.getvalue())
    return out.getvalue()


def data_entries():
    entries = [("./", b"", 0o755, True)]
    md5lines = []

    for dirpath, dirnames, filenames in os.walk(DEB_DIR):
        dirnames[:] = sorted(d for d in dirnames if d != "DEBIAN")
        for name in dirnames:
            full = os.path.join(dirpath, name)
            rel = os.path.relpath(full, DEB_DIR).replace(os.sep, "/")
            entries.append(("./" + rel + "/", b"", 0o755, True))
        for name in sorted(filenames):
            full = os.path.join(dirpath, name)
            rel = os.path.relpath(full, DEB_DIR).replace(os.sep, "/")
            if rel == "DEBIAN" or rel.startswith("DEBIAN/"):
                continue
            with open(full, "rb") as handle:
                data = handle.read()
            mode = 0o755 if rel == "var/jb/usr/bin/appfolder" else 0o644
            entries.append(("./" + rel, data, mode, False))
            md5lines.append(hashlib.md5(data).hexdigest() + "  " + rel + "\n")
    return entries, "".join(md5lines).encode("utf-8")


def control_entries(md5sums):
    entries = [("./", b"", 0o755, True)]
    names = {"control": 0o644, "conffiles": 0o644, "postinst": 0o755, "preinst": 0o755,
             "prerm": 0o755, "postrm": 0o755}
    for name in sorted(names):
        full = os.path.join(DEB_DIR, "DEBIAN", name)
        if not os.path.isfile(full):
            continue
        with open(full, "rb") as handle:
            data = handle.read()
        entries.append(("./" + name, data, names[name], False))
    if md5sums:
        entries.append(("./md5sums", md5sums, 0o644, False))
    return entries


def ar_member(name, data):
    header = "{:<16}{:<12}{:<6}{:<6}{:<8}{:<10}`\n".format(
        name, MTIME, 0, 0, "100644", len(data)
    )
    out = header.encode("ascii") + data
    if len(data) % 2:
        out += b"\n"
    return out


def build(out_dir):
    fields = read_control()
    pkg, version, arch = fields["Package"], fields["Version"], fields["Architecture"]
    data, md5sums = data_entries()
    control = control_entries(md5sums)
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, f"{pkg}_{version}_{arch}.deb")
    blob = b"!<arch>\n"
    blob += ar_member("debian-binary", b"2.0\n")
    blob += ar_member("control.tar.gz", tar_gz(control))
    blob += ar_member("data.tar.gz", tar_gz(data))
    with open(out_path, "wb") as handle:
        handle.write(blob)
    os.chmod(out_path, 0o644)
    print(out_path)
    return out_path


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build")
    build(out_dir)


if __name__ == "__main__":
    sys.exit(main())
