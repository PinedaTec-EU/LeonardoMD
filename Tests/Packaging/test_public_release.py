import base64
import importlib.util
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
import xml.etree.ElementTree as ET

spec = importlib.util.spec_from_file_location("public_release", Path(__file__).resolve().parents[2]
                                              / "scripts/publish-public-release.py")
publisher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publisher)


class PublicReleaseTests(unittest.TestCase):
    def feed(self, build, channel, filename=None):
        version = f"0.5.{build}"
        signature = base64.b64encode(bytes(64)).decode()
        filename = filename or f"LeonardoMD-{version}.zip"
        marker = "<sparkle:channel>beta</sparkle:channel>" if channel == "beta" else ""
        with TemporaryDirectory() as temp:
            path = Path(temp) / "appcast.xml"
            path.write_text(f"""<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"
                xmlns:leonardo="https://pinedatec.eu/xml-namespaces/leonardo">
                <channel><item leonardo:channel="{channel}">{marker}
                <sparkle:version>{build}</sparkle:version>
                <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
                <enclosure length="22" sparkle:edSignature="{signature}"
                url="https://github.com/PinedaTec-EU/LeonardoMD/releases/download/v{version}/{filename}"/>
                </item></channel></rss>""")
            return publisher.relocate(path, "v" + version, channel)

    def test_public_enclosure_preserves_signature_and_stable_channel(self):
        tree = self.feed(2613, "stable")
        item = tree.find("./channel/item")
        self.assertIsNone(item.find(publisher.feeds.SPARKLE + "channel"))
        enclosure = item.find("enclosure")
        self.assertEqual(enclosure.get("url"),
                         "https://github.com/PinedaTec-EU/LeonardoMD.app/releases/download/v0.5.2613/LeonardoMD-0.5.2613.zip")
        self.assertEqual(enclosure.get(publisher.feeds.SPARKLE + "edSignature"), base64.b64encode(bytes(64)).decode())
        self.assertEqual(enclosure.get("length"), "22")

    def test_wrong_archive_rejected(self):
        with self.assertRaises(ValueError):
            self.feed(2613, "stable", "other.zip")

    def test_beta_keeps_stable_anchor_and_rejects_stale_builds(self):
        stable = ET.tostring(self.feed(2613, "stable").getroot())
        combined = publisher.subscriptions(stable, self.feed(2614, "beta"), "beta")
        self.assertEqual([i.get(publisher.feeds.LEONARDO + "channel") for i in combined.findall("./channel/item")],
                         ["beta", "stable"])
        for build in (2612, 2613):
            with self.assertRaises(ValueError):
                publisher.subscriptions(stable, self.feed(build, "beta"), "beta")

    def test_promoting_older_candidate_preserves_a_newer_beta(self):
        older = ET.tostring(self.feed(2613, "stable").getroot())
        previous = publisher.subscriptions(older, self.feed(2615, "beta"), "beta")
        result = publisher.subscriptions(older, self.feed(2614, "stable"), "stable",
                                         ET.tostring(previous.getroot()))
        self.assertEqual([i.text for i in result.iter(publisher.feeds.SPARKLE + "version")], ["2615", "2614"])
        with self.assertRaises(ValueError):
            publisher.subscriptions(older, self.feed(2612, "stable"), "stable", older)
