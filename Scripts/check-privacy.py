"""Check the bytes of a staged app or its ZIP, including Mach-O symbol tables."""

import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PREFIXES = ("/Users/", "/var/folders/", str(ROOT) + "/", str(Path.home()) + "/")
PATTERNS = {
    prefix.encode(encoding)
    for prefix in PREFIXES
    for encoding in ("utf-8", "utf-16-le", "utf-16-be")
}
PRIVATE_SUFFIXES = (
    ".p8", ".p12", ".pem", ".key", ".pfx", ".keychain", ".keychain-db",
    ".mobileprovision", ".provisionprofile", ".certsigningrequest",
)


def check(name, data):
    if any(part.startswith("._") or part in {".DS_Store", "__MACOSX"} for part in Path(name).parts):
        sys.exit("Refusing to package macOS metadata files.")
    if (
        name.lower().endswith(PRIVATE_SUFFIXES)
        or Path(name).name.startswith(".env")
        or ".dSYM/" in name
        or b"-----BEGIN PRIVATE KEY-----" in data
    ):
        sys.exit("Refusing to package signing material, environment files or debug symbols.")
    filename = ("/" + name.lstrip("/")).encode()
    if any(pattern in data or pattern in filename for pattern in PATTERNS):
        sys.exit("Local build path found in the package. Packaging stopped.")


def main(target):
    if target.is_dir():
        for path in target.rglob("*"):
            if path.is_symlink():
                sys.exit("Unexpected symlink in app bundle.")
            if path.is_file():
                check(path.relative_to(target).as_posix(), path.read_bytes())
    else:
        with zipfile.ZipFile(target) as archive:
            for member in archive.infolist():
                check(member.filename, archive.read(member))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: check-privacy.py APP_OR_ZIP")
    main(Path(sys.argv[1]))
