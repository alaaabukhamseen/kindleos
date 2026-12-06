#!/usr/bin/env python3
"""Signs KindleOS updates with your secret update key.

The Kindle only installs an update whose signature matches the key stored on it. The key is made on this
computer (never uploaded to GitHub or to your website), and a copy is put on the Kindle when you run
install_to_kindle.sh. So even if your website or your GitHub account were hacked, nobody could send your
Kindle code that it would accept.

  sign_update.py --ensure-key            create the key if it does not exist yet; print where it is
  sign_update.py sign dist/kindleos-0.2.1.zip [--notes "What is new"]
                                         write dist/kindleos-0.2.1.json (what the Kindle checks)

The key file is ~/.config/kindleos/update.key (change with KINDLEOS_KEY_FILE). Keep a backup. If you lose it you
can still reinstall over SSH with install_to_kindle.sh, which makes a new key.
"""
import argparse
import hashlib
import hmac
import json
import os
import re
import secrets
import sys
import zipfile
from pathlib import Path

MAX_ZIP = 5 * 1024 * 1024  # the Kindle refuses bigger updates
KEY_RE = re.compile(r"^[0-9a-f]{64}$")
NAME_RE = re.compile(r"^kindleos-(\d+\.\d+\.\d+)\.zip$")


def key_path():
    return Path(os.environ.get("KINDLEOS_KEY_FILE") or "~/.config/kindleos/update.key").expanduser()


def read_key(path):
    text = path.read_text().strip()
    if not KEY_RE.match(text):
        sys.exit(f"{path} is not a valid update key (it should be 64 characters 0-9 a-f). Not touching it.")
    return text


def ensure_key():
    path = key_path()
    if path.exists():
        read_key(path)
        return path
    path.parent.mkdir(parents=True, exist_ok=True)
    os.chmod(path.parent, 0o700)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(secrets.token_hex(32) + "\n")
    return path


def mac(key, version, sha256, size):
    """Must stay identical to updatecore.mac_message in the Kindle plugin."""
    message = f"kindleos-update-v1\n{version}\n{sha256}\n{size}"
    return hmac.new(key.encode(), message.encode(), hashlib.sha256).hexdigest()


def sign(zip_path, notes, force):
    zip_path = Path(zip_path)
    m = NAME_RE.match(zip_path.name)
    if not m:
        sys.exit("The file must be named kindleos-X.Y.Z.zip, for example kindleos-0.2.1.zip")
    version = m.group(1)
    data = zip_path.read_bytes()
    if len(data) > MAX_ZIP:
        sys.exit("The zip is bigger than 5 MB; the Kindle would refuse it.")
    try:
        with zipfile.ZipFile(zip_path) as z:
            inside = z.read(f"kindleos-{version}/kindleos.koplugin/kindleos/version.lua").decode()
    except (KeyError, zipfile.BadZipFile):
        sys.exit("This does not look like an KindleOS release zip (no kindleos.koplugin/kindleos/version.lua inside).")
    if f'"{version}"' not in inside:
        sys.exit(f"The zip is named {version} but the plugin inside says something else. Rebuild it with make_release.sh.")
    key_file = key_path()
    if not key_file.exists():
        sys.exit(f"No update key at {key_file}. Run: sign_update.py --ensure-key (and install KindleOS once so the Kindle gets it).")
    key = read_key(key_file)
    sha = hashlib.sha256(data).hexdigest()
    doc = {
        "version": version,
        "file": zip_path.name,
        "sha256": sha,
        "size": len(data),
        "notes": (notes or "")[:500],
        "mac": mac(key, version, sha, len(data)),
    }
    out = zip_path.with_suffix(".json")
    if out.exists() and not force:
        sys.exit(f"{out} already exists. I never overwrite; delete it or use --force.")
    out.write_text(json.dumps(doc, indent=2) + "\n")
    return out, doc


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ensure-key", action="store_true")
    sub = ap.add_subparsers(dest="cmd")
    s = sub.add_parser("sign")
    s.add_argument("zip")
    s.add_argument("--notes", default="")
    s.add_argument("--force", action="store_true")
    a = ap.parse_args(argv)
    if a.ensure_key:
        print(ensure_key())
    elif a.cmd == "sign":
        out, doc = sign(a.zip, a.notes, a.force)
        print(f"Signed: {out}  (version {doc['version']}, {doc['size']} bytes)")
        print("Tip: ./publish_update.sh does the build, this signing and the GitHub release for you in one command.")
    else:
        ap.print_help()


if __name__ == "__main__":
    main()
