#!/usr/bin/env python3
"""Read-only validation of signed LeonardoID CloudKit candidate applications."""
import argparse
import datetime as dt
import plistlib
from pathlib import Path
import subprocess
import sys


class ValidationError(Exception):
    pass


def require(condition, message):
    if not condition:
        raise ValidationError(message)


def command(arguments):
    result = subprocess.run(arguments, capture_output=True, check=False)
    require(result.returncode == 0, "Signing inspection command failed")
    return result.stdout


def explicit_list(value, expected):
    return isinstance(value, list) and expected in value and all(
        isinstance(item, str) and '*' not in item for item in value)


def validate(bundle_id, entitlements, profile, expected_id, container, environment, now=None):
    """Validate already-decoded artifacts; never return profile or credential data."""
    require(bundle_id == expected_id, "Unexpected application bundle identifier")
    require(isinstance(entitlements, dict) and isinstance(profile, dict), "Invalid signing metadata")
    allowed = profile.get('Entitlements', {})
    require(isinstance(allowed, dict), "Invalid profile entitlements")
    team = entitlements.get('com.apple.developer.team-identifier')
    require(isinstance(team, str) and bool(team) and '*' not in team, "Missing explicit signing team")
    require(profile.get('TeamIdentifier') == [team], "Profile team mismatch")
    require(allowed.get('com.apple.developer.team-identifier') == team, "Entitlement team mismatch")
    for values in (entitlements, allowed):
        app_ids = [values[key] for key in ('application-identifier', 'com.apple.application-identifier') if key in values]
        require(bool(app_ids) and all(value == team + '.' + expected_id for value in app_ids), 'Application identifier mismatch')
        require(explicit_list(values.get('com.apple.developer.icloud-container-identifiers'), container), "Explicit CloudKit container missing")
    services = 'com.apple.developer.icloud-services'
    require(explicit_list(entitlements.get(services), 'CloudKit'), "CloudKit service missing")
    # Apple can grant all services in a profile. The app must still request CloudKit.
    grant = allowed.get(services)
    require(grant == '*' or explicit_list(grant, 'CloudKit'), "Profile does not authorize CloudKit")
    require(entitlements.get('com.apple.developer.icloud-container-environment') == environment, "Signed CloudKit environment mismatch")
    authorized = allowed.get('com.apple.developer.icloud-container-environment')
    require(authorized == environment or explicit_list(authorized, environment), "Profile CloudKit environment mismatch")
    expiry = profile.get('ExpirationDate')
    require(isinstance(expiry, dt.datetime), "Missing profile expiration")
    if expiry.tzinfo is None:
        expiry = expiry.replace(tzinfo=dt.timezone.utc)
    require(expiry > (now or dt.datetime.now(dt.timezone.utc)), "Provisioning profile expired")
    return team


def validate_push(entitlements, profile, platform, environment):
    key = {'macOS': 'com.apple.developer.aps-environment', 'iOS': 'aps-environment'}[platform]
    expected = environment.lower()
    require(profile['Entitlements'].get(key) == expected, 'Profile APNs environment missing or incorrect')
    require(entitlements.get(key) == expected, 'Signed APNs environment missing or incorrect')


def inspect(app, expected_id, container, environment, platform, require_push=False):
    contents = app / 'Contents'
    mac = platform == 'macOS'
    require(contents.is_dir() == mac, 'Unexpected application bundle layout')
    root = contents if mac else app
    profile_path = root / ('embedded.provisionprofile' if mac else 'embedded.mobileprovision')
    require(profile_path.is_file(), "Embedded provisioning profile missing")
    command(['/usr/bin/codesign', '--verify', '--deep', '--strict', str(app)])
    entitlements = plistlib.loads(command(['/usr/bin/codesign', '--display', '--entitlements', ':-', str(app)]))
    profile = plistlib.loads(command(['/usr/bin/security', 'cms', '-D', '-i', str(profile_path)]))
    with (root / 'Info.plist').open('rb') as stream:
        info = plistlib.load(stream)
    require(isinstance(info, dict) and info.get('CFBundlePackageType') == 'APPL', 'Invalid application Info.plist')
    team = validate(info.get('CFBundleIdentifier'), entitlements, profile, expected_id, container, environment)
    if require_push:
        validate_push(entitlements, profile, platform, environment)
    return team


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--mac-app', required=True, type=Path)
    parser.add_argument('--ios-app', required=True, type=Path)
    parser.add_argument('--container', required=True)
    parser.add_argument('--environment', required=True, choices=['Development', 'Production'])
    parser.add_argument('--require-push', choices=['mobile', 'both'],
                        help='Also verify APNs grants for Little Leonardo or both signed apps')
    args = parser.parse_args()
    platform = 'configuration'
    try:
        require(args.container.startswith('iCloud.') and '*' not in args.container and len(args.container) > 7, "An explicit iCloud container is required")
        platform = 'macOS'
        mac_team = inspect(args.mac_app, 'eu.pinedatec.LeonardoMD', args.container, args.environment, platform,
                           require_push=args.require_push == 'both')
        platform = 'iOS'
        ios_team = inspect(args.ios_app, 'eu.pinedatec.LittleLeonardo', args.container, args.environment, platform,
                           require_push=args.require_push is not None)
        require(mac_team == ios_team, "Applications belong to different teams")
    except ValidationError as error:
        print(f'FAIL ({platform}): {error}', file=sys.stderr)
        return 1
    except (OSError, ValueError, TypeError, plistlib.InvalidFileException):
        print('FAIL: signed CloudKit candidate validation failed', file=sys.stderr)
        return 1
    print('PASS: both signed applications authorize the requested CloudKit configuration')
    if args.require_push:
        print(f'PASS: static APNs grants ({args.require_push}), delivery untested')
    return 0


if __name__ == '__main__':
    sys.exit(main())
