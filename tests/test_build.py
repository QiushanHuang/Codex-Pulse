import tempfile
import unittest
from pathlib import Path
from scripts import build_macos


class RuntimeTests(unittest.TestCase):
    def test_skips_executable_that_cannot_run_python(self):
        with tempfile.TemporaryDirectory() as directory:
            broken = Path(directory) / 'python3'
            broken.write_text('#!/bin/sh\necho "Xcode license not accepted" >&2\nexit 69\n')
            broken.chmod(0o755)
            import sys
            self.assertEqual(build_macos.select_python([str(broken), sys.executable]), sys.executable)

    def test_rejects_when_no_runtime_works(self):
        with self.assertRaisesRegex(RuntimeError, 'Python'):
            build_macos.select_python(['/does/not/exist'])

class SigningDefaultTests(unittest.TestCase):
    def test_uses_available_certificate_instead_of_changing_ad_hoc_identity_each_update(self):
        identity={'sha1':'A'*40,'name':'Apple Development: Example (TEST)'}
        select=getattr(build_macos,'select_signing_identity',lambda **_: {'sha1':'-','name':'Ad hoc'})
        chosen=select(available=[identity])
        self.assertEqual(chosen['sha1'],identity['sha1'], 'local builds must keep a certificate-backed identity')


class PublicBundleTests(unittest.TestCase):
    def test_app_and_widget_versions_and_ids_must_match(self):
        import plistlib
        from scripts import package_release as release
        template = plistlib.loads((release.ROOT / 'macos/WidgetInfo.plist').read_bytes())
        for widget in (False, True):
            valid = dict(template, CFBundleIdentifier='local.qiushan.CodexPulse' + ('.Widget' if widget else ''))
            release.validate_bundle(valid, widget=widget)
            for field in ['CFBundleVersion', 'CFBundleShortVersionString', 'CFBundleIdentifier']:
                with self.subTest(widget=widget, field=field), self.assertRaises(SystemExit):
                    release.validate_bundle(dict(valid, **{field:'mismatch'}), widget=widget)

    def test_only_native_helper_can_be_redistributed(self):
        from scripts import package_release as release
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            folder = app / 'Contents/Helpers'
            folder.mkdir(parents=True)
            helper = folder / 'PulseHID'
            helper.write_bytes(b'fixture')
            with self.assertRaises(SystemExit):
                release.validate_helpers(app, {})
            helper.chmod(0o755)
            release.validate_helpers(app, {})
            with self.assertRaises(SystemExit):
                release.validate_helpers(app, {'PulseAntigravityCLI': '../Helpers/agy'})
            optional = folder / 'agy'
            optional.write_bytes(b'optional')
            with self.assertRaises(SystemExit):
                release.validate_helpers(app, {})
            optional.rename(app / 'optional')
            helper.rename(app / 'native')
            helper.symlink_to(app / 'native')
            with self.assertRaises(SystemExit):
                release.validate_helpers(app, {})
