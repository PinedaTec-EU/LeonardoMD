"""Offline publication ordering, idempotency and failure boundaries."""
import base64
import importlib.util
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("beta", ROOT / "scripts/publish-beta.py")
beta = importlib.util.module_from_spec(spec)
spec.loader.exec_module(beta)
public = beta.public
SHA = "a" * 40
TAG = "v0.5.2614"


class DistributionTests(unittest.TestCase):
    def exercise(self, *, publish=True, failure=False, retry=False, changed=False):
        calls = []
        blob = b"new" if retry else b"old"

        def api(path):
            if path.endswith("/commits/" + TAG):
                return {"sha": SHA}
            if path.endswith("/releases/latest"):
                return {"id": 2 if changed else 1}
            self.assertEqual(path, beta.FEED + "?ref=update-feeds")
            return {"content": base64.b64encode(b"new").decode()}

        def write(args, **kwargs):
            self.assertEqual(args[-3], "repos/" + beta.FEED)
            request = json.loads(kwargs["input"])
            self.assertEqual(request["sha"], "expected-revision")
            self.assertEqual(base64.b64decode(request["content"]), b"new")
            calls.append("legacy")

        def mirror(directory, tag, channel, enabled):
            self.assertEqual((tag, channel, enabled), (TAG, "beta", True))
            calls.append("public")
            if failure:
                raise ValueError("readback failed")

        def source(tag, channel, paths, notes, *, repo, target):
            self.assertEqual((tag, channel, repo, target), (TAG, "beta", beta.SOURCE, SHA))
            calls.append("source")

        package = (["zip", "notes", "feed"], {"build": "2614", "archiveSHA256": "fixture"})
        with (TemporaryDirectory() as temp, patch.object(beta, "verify_source"),
              patch.object(beta, "verify_package", return_value=package),
              patch.object(beta, "legacy_feed", return_value=(1, "expected-revision", blob, b"new")),
              patch.object(public, "publish_assets", side_effect=source),
              patch.object(public, "mirror", side_effect=mirror),
              patch.object(beta, "api", side_effect=api),
              patch.object(beta.subprocess, "run", side_effect=write)):
            if failure or changed:
                with self.assertRaises(ValueError):
                    beta.deliver(Path(temp), TAG, SHA, publish)
            else:
                beta.deliver(Path(temp), TAG, SHA, publish)
        return calls

    def test_delivery_updates_legacy_only_after_verified_publication(self):
        self.assertEqual(self.exercise(), ["source", "public", "legacy"])
        self.assertEqual(self.exercise(publish=False), [])
        self.assertEqual(self.exercise(retry=True), ["source", "public"])

    def test_readback_failure_or_race_preserves_legacy(self):
        self.assertEqual(self.exercise(failure=True), ["source", "public"])
        self.assertEqual(self.exercise(changed=True), ["source", "public"])

    def test_source_promotion_is_not_available(self):
        with self.assertRaisesRegex(ValueError, "central promoter"):
            public.publish_assets(TAG, "stable", [], None, repo=beta.SOURCE)

    def test_existing_asset_is_never_overwritten(self):
        with TemporaryDirectory() as folder:
            archive = Path(folder) / "app.zip"
            archive.write_bytes(b"fixture")
            view = {"isDraft": False, "isPrerelease": True,
                    "assets": [{"name": archive.name, "digest": "sha256:other"}]}
            with patch.object(public, "run", side_effect=[json.dumps([{"tagName": TAG}]),
                                                          json.dumps(view)]) as run:
                with self.assertRaisesRegex(ValueError, "Immutable"):
                    public.publish_assets(TAG, "beta", [archive], None)
                self.assertEqual(run.call_count, 2)

    def test_inherited_archive_only_from_expected_public_location(self):
        item = ET.Element("item", {public.feeds.LEONARDO + "channel": "stable"})
        ET.SubElement(item, public.feeds.SPARKLE + "version").text = "2613"
        ET.SubElement(item, public.feeds.SPARKLE + "shortVersionString").text = "0.5.2613"
        enclosure = ET.SubElement(item, "enclosure", url="https://example.com/archive.zip", length="3")
        enclosure.set(public.feeds.SPARKLE + "edSignature", "fixture")
        root = ET.Element("rss")
        ET.SubElement(root, "channel").append(item)
        with TemporaryDirectory() as folder, patch.object(public, "run") as run:
            with self.assertRaisesRegex(ValueError, "inherited archive"):
                public.verify_carried(Path(folder), root, TAG)
            run.assert_not_called()
            name = "LeonardoMD-0.5.2613.zip"
            enclosure.set("url", f"https://github.com/{public.PUBLIC}/releases/download/v0.5.2613/{name}")
            (Path(folder) / name).write_bytes(b"zip")
            public.verify_carried(Path(folder), root, TAG)
            self.assertEqual(run.call_count, 2)
            self.assertIn("--verify", run.call_args.args)
            self.assertEqual(run.call_args.args[-1], "fixture")

    def test_no_accidental_unsigned_or_stable_publish(self):
        for channel, notarize in (("beta", "0"), ("stable", "1")):
            result = subprocess.run(["bash", "scripts/prepare-release.sh", "--publish-beta", SHA],
                                    cwd=ROOT, capture_output=True, text=True,
                                    env={"LEONARDO_CHANNEL": channel, "LEONARDO_NOTARIZE": notarize})
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("requires a clean exact beta", result.stderr)
