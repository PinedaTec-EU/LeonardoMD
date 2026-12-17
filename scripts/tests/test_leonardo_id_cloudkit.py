import copy
import datetime as dt
import importlib.util
import plistlib
import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[1] / 'check-leonardo-id-cloudkit.py'
spec = importlib.util.spec_from_file_location('cloudkit_check', SCRIPT)
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)


class CloudKitValidationTests(unittest.TestCase):
    def setUp(self):
        self.bundle = 'eu.pinedatec.LeonardoMD'
        self.container = 'iCloud.eu.pinedatec.Leonardo'
        self.now = dt.datetime(2026, 1, 1, tzinfo=dt.timezone.utc)
        self.entitlements = {
            'com.apple.developer.team-identifier': 'TEAM123',
            'application-identifier': 'TEAM123.' + self.bundle,
            'com.apple.developer.icloud-services': ['CloudKit'],
            'com.apple.developer.icloud-container-identifiers': [self.container],
            'com.apple.developer.icloud-container-environment': 'Development',
        }
        self.profile = {
            'TeamIdentifier': ['TEAM123'],
            'ExpirationDate': self.now + dt.timedelta(days=1),
            'Entitlements': copy.deepcopy(self.entitlements),
        }

    def validate(self):
        return check.validate(self.bundle, self.entitlements, self.profile,
                              'eu.pinedatec.LeonardoMD', self.container,
                              'Development', self.now)

    def test_push_requires_exact_platform_grants_in_both_sources(self):
        for platform, key in [('macOS', 'com.apple.developer.aps-environment'), ('iOS', 'aps-environment')]:
            for environment in ('Development', 'Production'):
                signed = {key: environment.lower()}
                profile = {'Entitlements': signed.copy()}
                check.validate_push(signed, profile, platform, environment)
                other = 'iOS' if platform == 'macOS' else 'macOS'
                with self.assertRaises(check.ValidationError):
                    check.validate_push(signed, profile, other, environment)
                for source in (signed, profile['Entitlements']):
                    for value in (None, '*', environment, ['production'],
                                  'development' if environment == 'Production' else 'production'):
                        with self.subTest(platform=platform, value=value), patch.dict(source, {key: value}):
                            with self.assertRaises(check.ValidationError):
                                check.validate_push(signed, profile, platform, environment)

    def test_push_selection(self):
        args = ['check', '--mac-app', 'Mac.app', '--ios-app', 'Mobile.app',
                '--container', self.container, '--environment', 'Development']
        for option, expected in [([], [False, False]), (['--require-push', 'mobile'], [False, True]),
                                 (['--require-push', 'both'], [True, True])]:
            with patch('sys.argv', args + option), patch.object(check, 'inspect', return_value='TEAM') as inspect:
                self.assertEqual(check.main(), 0)
                self.assertEqual([call.kwargs['require_push'] for call in inspect.call_args_list], expected)

    def test_valid(self):
        self.assertEqual(self.validate(), 'TEAM123')

    def test_scalar_service_wildcard_only_in_profile(self):
        services = 'com.apple.developer.icloud-services'
        self.profile['Entitlements'][services] = '*'
        self.assertEqual(self.validate(), 'TEAM123')
        for value in ('*', ['*'], ['CloudDocuments']):
            with self.subTest(value=value), patch.dict(self.entitlements, {services: value}):
                with self.assertRaises(check.ValidationError):
                    self.validate()
        self.profile['Entitlements']['com.apple.developer.icloud-container-identifiers'] = ['iCloud.*']
        with self.assertRaises(check.ValidationError):
            self.validate()

    def test_missing_or_unapproved_entitlements(self):
        for key in list(self.entitlements):
            with self.subTest(key=key):
                original = self.entitlements.pop(key)
                with self.assertRaises(check.ValidationError):
                    self.validate()
                self.entitlements[key] = original

    def test_expired_wrong_team_bundle_container_and_environment(self):
        cases = [
            ('ExpirationDate', self.now),
            ('TeamIdentifier', ['OTHER']),
        ]
        for key, value in cases:
            with self.subTest(key=key):
                original = self.profile[key]
                self.profile[key] = value
                with self.assertRaises(check.ValidationError):
                    self.validate()
                self.profile[key] = original
        for key, value in [
            ('application-identifier', 'TEAM123.*'),
            ('com.apple.developer.icloud-container-identifiers', ['iCloud.*']),
            ('com.apple.developer.icloud-container-environment', 'Production'),
            ('com.apple.developer.icloud-services', ['CloudDocuments']),
        ]:
            with self.subTest(key=key):
                original = self.profile['Entitlements'][key]
                self.profile['Entitlements'][key] = value
                with self.assertRaises(check.ValidationError):
                    self.validate()
                self.profile['Entitlements'][key] = original
        self.bundle = 'eu.pinedatec.LittleLeonardo'
        with self.assertRaises(check.ValidationError):
            self.validate()

    def test_signed_bundle_layouts_and_profile_environment_list(self):
        for platform, bundle, key, filename in [
            ('macOS', self.bundle, 'com.apple.application-identifier', 'embedded.provisionprofile'),
            ('iOS', 'eu.pinedatec.LittleLeonardo', 'application-identifier', 'embedded.mobileprovision'),
        ]:
            with self.subTest(platform=platform), tempfile.TemporaryDirectory() as directory:
                app = Path(directory) / 'Candidate.app'
                root = app / 'Contents' if platform == 'macOS' else app
                root.mkdir(parents=True)
                (root / filename).touch()
                (root / 'Info.plist').write_bytes(plistlib.dumps({
                    'CFBundlePackageType': 'APPL', 'CFBundleIdentifier': bundle
                }))
                signed = self.entitlements.copy()
                del signed['application-identifier']
                signed[key] = 'TEAM123.' + bundle
                profile = copy.deepcopy(self.profile)
                profile['ExpirationDate'] = dt.datetime(2099, 1, 1)
                profile['Entitlements'] = signed.copy()
                profile['Entitlements']['com.apple.developer.icloud-container-environment'] = ['Development', 'Production']
                outputs = [b'', plistlib.dumps(signed), plistlib.dumps(profile)]
                with patch.object(check, 'command', side_effect=outputs) as command:
                    self.assertEqual(check.inspect(app, bundle, self.container, 'Development', platform), 'TEAM123')
                    self.assertIn('--verify', command.call_args_list[0].args[0])
                    self.assertIn(str(root / filename), command.call_args_list[2].args[0])

    def test_command_failure_does_not_expose_output(self):
        import subprocess
        result = subprocess.CompletedProcess([], 1, b'private data', b'sensitive')
        with patch.object(check.subprocess, 'run', return_value=result):
            with self.assertRaises(check.ValidationError) as failure:
                check.command(['codesign'])
        self.assertNotIn('private', str(failure.exception))
        self.assertNotIn('sensitive', str(failure.exception))


if __name__ == '__main__':
    unittest.main()
