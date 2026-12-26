"""Run the native HID++ parser against a synthetic receiver on macOS."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(sys.platform == 'darwin', 'Requires macOS IOKit headers')
class DirectProtocolTests(unittest.TestCase):
    def test_mocked_receiver_and_recovery(self):
        with tempfile.TemporaryDirectory() as out:
            exe = Path(out) / 'protocol-tests'
            subprocess.run(['xcrun', 'clang', '-std=c11', '-D_DARWIN_C_SOURCE', '-Wall',
                            '-Wextra', '-Wno-unused-function', '-framework', 'IOKit',
                            '-framework', 'CoreFoundation', str(ROOT / 'tests/PulseHIDTests.c'),
                            '-o', str(exe)], check=True)
            subprocess.run([str(exe)], check=True, timeout=10)
