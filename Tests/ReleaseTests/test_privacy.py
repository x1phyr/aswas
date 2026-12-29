"""Exercise the release checker on raw binary data and compressed archives."""

import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

CHECKER = Path(__file__).resolve().parents[2] / "Scripts/check-privacy.py"


class ReleasePrivacyTests(unittest.TestCase):
    def test_clean_and_contaminated_packages(self):
        sample_path = "/Users/" + "example/project/temp.o"
        cases = [
            ("aswas", b"\0clean binary", True),
            ("aswas", b"\x00\xff" + sample_path.encode(), False),
            ("aswas", sample_path.encode("utf-16-le"), False),
            ("asset", sample_path.encode("utf-16-be"), False),
            ("asset", b"/var/folders/test/build/module.o", False),
            (".env.local", b"placeholder", False),
            ("identity.p12", b"placeholder", False),
            ("secret.p8", b"placeholder", False),
            (".DS_Store", b"metadata", False),
            ("._aswas", b"extended attributes", False),
            ("__MACOSX", b"metadata", False),
        ]
        for filename, data, allowed in cases:
            with self.subTest(filename=filename, allowed=allowed), tempfile.TemporaryDirectory() as tmp:
                bundle = Path(tmp) / "aswas.app"
                bundle.mkdir()
                binary = bundle / filename
                binary.write_bytes(data)
                archive = Path(tmp) / "aswas.zip"
                with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as out:
                    out.write(binary, "aswas.app/" + filename)
                for artifact in (bundle, archive):
                    result = subprocess.run(
                        [sys.executable, CHECKER, artifact], capture_output=True, text=True
                    )
                    self.assertEqual(result.returncode == 0, allowed, result.stderr)
                    self.assertNotIn(sample_path, result.stderr)
