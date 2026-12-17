#!/usr/bin/env python3
"""Mirror a verified source release into the artifact-only repository on the maintainer Mac."""
import argparse
import base64
import hashlib
import importlib.util
import json
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SOURCE = "PinedaTec-EU/LeonardoMD"
PUBLIC = SOURCE + ".app"
TOOLS = ROOT / ".build/artifacts/sparkle/Sparkle/bin"
ACCOUNT = "LeonardoMD-stable"


def module(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / (name + ".py"))
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


proofs = module("publish-release-maturity")
feeds = module("verify-release-appcast")


def run(*args, cwd=None):
    return subprocess.check_output(args, cwd=cwd, text=True).strip()


def api(path):
    return json.loads(run("gh", "api", "repos/" + path))


def digest(path):
    return "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest()


def relocate(feed, tag, channel):
    feeds.verify(feed, channel)
    tree = ET.parse(feed)
    items = tree.findall("./channel/item")
    if len(items) != 1 or len(items[0].findall("enclosure")) != 1:
        raise ValueError("Expected one release and one enclosure")
    item = items[0]
    archive = f"LeonardoMD-{tag[1:]}.zip"
    enclosure = item.find("enclosure")
    if (item.findtext(feeds.SPARKLE + "version") != tag.split(".")[-1]
            or item.findtext(feeds.SPARKLE + "shortVersionString") != tag[1:]
            or enclosure.get("url") != feeds.PREFIX + tag + "/" + archive):
        raise ValueError("Source feed does not match the requested release")
    enclosure.set("url", f"https://github.com/{PUBLIC}/releases/download/{tag}/{archive}")
    return tree


def verify_proof(directory, tag, payload):
    record = api(f"{SOURCE}/contents/maturity/{tag}.json?ref=update-feeds")
    raw = base64.b64decode(record["content"])
    proof = json.loads(raw)
    signed = directory / "payload"
    signed.write_bytes(base64.b64decode(proof["payload"], validate=True))
    if json.loads(signed.read_bytes()) != payload:
        raise ValueError("Stable proof does not identify this package")
    run(TOOLS / "sign_update", "--account", ACCOUNT, "--verify", signed, proof["signature"])
    return raw


def subscriptions(stable, incoming, channel, previous=None):
    if channel == "stable":
        # A selected older beta may be promoted while a newer beta remains available.
        if previous:
            candidate = incoming.find("./channel/item")
            build = int(candidate.findtext(feeds.SPARKLE + "version"))
            for entry in ET.fromstring(previous).findall("./channel/item"):
                if int(entry.findtext(feeds.SPARKLE + "version")) <= build:
                    continue
                if (entry.get(feeds.LEONARDO + "channel") != "beta"
                        or entry.findtext(feeds.SPARKLE + "channel") != "beta"):
                    raise ValueError("Refusing to roll back public stable")
                container = incoming.find("channel")
                container.insert(list(container).index(candidate), entry)
        return incoming
    current = ET.fromstring(stable).find("./channel/item")
    if current.get(feeds.LEONARDO + "channel") != "stable":
        raise ValueError("Missing public stable anchor")
    if int(current.findtext(feeds.SPARKLE + "version")) >= int(
            incoming.findtext("./channel/item/" + feeds.SPARKLE + "version")):
        raise ValueError("Beta must be newer than public stable")
    incoming.find("channel").append(current)
    return incoming


def publish_assets(tag, channel, paths, notes, *, repo=PUBLIC, target="main"):
    if repo not in (SOURCE, PUBLIC) or (repo == SOURCE and channel != "beta"):
        raise ValueError("Source stable promotion belongs to the central promoter")
    # A beta has beta-appcast.xml only. Promotion adds appcast.xml without replacing bytes.
    releases = json.loads(run("gh", "release", "list", "-R", repo, "--limit", "100",
                              "--json", "tagName,isDraft,isPrerelease"))
    prior = next((r for r in releases if r["tagName"] == tag), None)
    if not prior:
        run("gh", "release", "create", tag, "-R", repo, "--draft", "--target", target,
            "--title", "LeonardoMD " + tag[1:], "--notes-file", notes)
    remote = json.loads(run("gh", "release", "view", tag, "-R", repo,
                            "--json", "assets,isDraft,isPrerelease"))
    if repo == SOURCE and run("gh", "release", "view", tag, "-R", repo, "--json",
                              "targetCommitish", "--jq", ".targetCommitish") != target:
        raise ValueError("Existing source release targets another commit")
    if not remote["isDraft"] and not remote["isPrerelease"] and channel == "beta":
        raise ValueError("Cannot demote a public stable release")
    existing = {a["name"]: a["digest"] for a in remote["assets"]}
    allowed = {p.name for p in paths}
    if repo == PUBLIC and channel == "stable":
        allowed.add("beta-appcast.xml")
    if existing.keys() - allowed:
        raise ValueError("Unexpected release asset inventory")
    for path in paths:
        if path.name in existing and existing[path.name] != digest(path):
            raise ValueError("Immutable public asset mismatch: " + path.name)
    for path in paths:
        if path.name not in existing:
            run("gh", "release", "upload", tag, "-R", repo, path)
    uploaded = json.loads(run("gh", "release", "view", tag, "-R", repo, "--json", "assets"))
    hashes = {a["name"]: a["digest"] for a in uploaded["assets"]}
    if hashes.keys() - allowed or any(hashes.get(p.name) != digest(p) for p in paths):
        raise ValueError("Uploaded assets do not match")
    if remote["isDraft"] or (remote["isPrerelease"] and channel == "stable"):
        flags = ["--latest", "--prerelease=false"] if channel == "stable" else ["--prerelease"]
        run("gh", "release", "edit", tag, "-R", repo, "--draft=false",
            "--title", "LeonardoMD " + tag[1:] + (" Beta" if channel == "beta" else ""), *flags)


def verify_identity(tag, info):
    key = plistlib.loads((ROOT / "scripts/Info.plist").read_bytes())["LeonardoUpdatePublicKey"]
    if (info.get("SUPublicEDKey") != key or info.get("LeonardoUpdatePublicKey") != key
            or info.get("CFBundleIdentifier") != "eu.pinedatec.LeonardoMD"
            or run(TOOLS / "generate_keys", "--account", ACCOUNT, "-p") != key):
        raise ValueError("Unexpected signing identity")
    if tag != "v0.5.2613":
        expected = {"SUFeedURL": f"https://github.com/{PUBLIC}/releases/latest/download/appcast.xml",
                    "LeonardoStableFeedURL": f"https://github.com/{PUBLIC}/releases/latest/download/appcast.xml",
                    "LeonardoBetaFeedURL": f"https://raw.githubusercontent.com/{PUBLIC}/update-feeds/beta/appcast.xml"}
        if any(info.get(k) != v for k, v in expected.items()):
            raise ValueError("Bridge package must use public endpoints on both channels")


def verify_carried(directory, tree, tag, candidate=None):
    """Only reuse canonical enclosures verified against the pinned Sparkle account."""
    seen = {tag.split(".")[-1]}
    for item in tree.findall("./channel/item"):
        version = item.findtext(feeds.SPARKLE + "shortVersionString", "")
        if item is candidate:
            continue
        if version == tag[1:]:
            raise ValueError("Duplicate candidate in inherited subscription")
        if not re.fullmatch(r"[0-9]+[.][0-9]+[.][1-9][0-9]*", version):
            raise ValueError("Invalid inherited version")
        build = version.split(".")[-1]
        if build in seen or item.findtext(feeds.SPARKLE + "version") != build:
            raise ValueError("Conflicting inherited build")
        seen.add(build)
        channel = item.get(feeds.LEONARDO + "channel")
        if channel not in {"stable", "beta"}:
            raise ValueError("Invalid inherited channel")
        feeds.validate_sparkle_channel(item, channel)
        archive = directory / f"LeonardoMD-{version}.zip"
        url = f"https://github.com/{PUBLIC}/releases/download/v{version}/{archive.name}"
        enclosure = item.find("enclosure")
        if len(item.findall("enclosure")) != 1 or enclosure.get("url") != url:
            raise ValueError("Unexpected inherited archive")
        run("curl", "-qfsSL", "--proto", "=https", "--retry", "3", "--max-time", "180",
            "--output", archive, url)
        if archive.stat().st_size != int(enclosure.attrib["length"]):
            raise ValueError("Inherited archive length mismatch")
        run(TOOLS / "sign_update", "--account", ACCOUNT, "--verify", archive,
            enclosure.attrib[feeds.SPARKLE + "edSignature"])


def mirror(directory, tag, channel, publish):
    version = tag[1:]
    release = api(f"{SOURCE}/releases/tags/{tag}")
    if release["draft"] or release["prerelease"] != (channel == "beta"):
        raise ValueError("Source channel mismatch")
    if channel == "stable" and api(SOURCE + "/releases/latest")["id"] != release["id"]:
        raise ValueError("Only mirror the current stable release")
    archive = directory / f"LeonardoMD-{version}.zip"
    notes = archive.with_suffix(".md")
    feed = directory / "appcast.xml"
    source = {a["name"]: a["digest"] for a in release["assets"]}
    for file in (archive, notes, feed):
        run("gh", "release", "download", tag, "-R", SOURCE, "-p", file.name, "-D", directory)
        if digest(file) != source[file.name]:
            raise ValueError("Source digest mismatch")
    payload, info = proofs.publication(archive, version)
    verify_identity(tag, info)
    tree = relocate(feed, tag, channel)
    module("verify-update-archive").verify(feed, directory, TOOLS / "sign_update", ACCOUNT)
    public_feed = directory / ("beta-appcast.xml" if channel == "beta" else "appcast.xml")
    tree.write(public_feed, encoding="utf-8", xml_declaration=True)
    checkout = directory / "public"
    run("gh", "repo", "clone", PUBLIC, checkout, "--", "--quiet")
    def git(*args):
        return run("git", *args, cwd=checkout)
    if git("status", "--porcelain"):
        raise ValueError("Unexpected checkout state")
    if "origin/update-feeds" in git("branch", "-r").split():
        git("switch", "update-feeds")
        git("pull", "--ff-only")
    else:
        git("switch", "--orphan", "update-feeds")
    stable = checkout / "stable/appcast.xml"
    combined = checkout / "beta/appcast.xml"
    previous = combined.read_bytes() if combined.exists() else None
    if previous and channel == "beta":
        highest = max(int(n.text) for n in ET.parse(combined).iter(feeds.SPARKLE + "version"))
        if highest > int(payload["build"]):
            raise ValueError("Refusing to roll back a newer public channel")
    if channel == "stable":
        proof = checkout / f"maturity/{tag}.json"
        data = verify_proof(directory, tag, payload)
        if proof.exists() and proof.read_bytes() != data:
            raise ValueError("Maturity assertion already exists with different bytes")
        proof.parent.mkdir(exist_ok=True)
        proof.write_bytes(data)
        stable.parent.mkdir(exist_ok=True)
        stable.write_bytes(public_feed.read_bytes())
    combined.parent.mkdir(exist_ok=True)
    candidate = tree.find("./channel/item")
    combined_tree = subscriptions(stable.read_bytes(), tree, channel, previous)
    verify_carried(directory, combined_tree, tag, candidate)
    combined_tree.write(combined, encoding="utf-8", xml_declaration=True)
    print(tag, channel, digest(archive), "publish:", publish)
    if not publish:
        return
    if api(f"{SOURCE}/releases/tags/{tag}")["updated_at"] != release["updated_at"]:
        raise ValueError("Source changed during verification")
    publish_assets(tag, channel, [archive, notes, public_feed], notes)
    base = f"https://github.com/{PUBLIC}/releases"
    readback(f"{base}/download/{tag}/{archive.name}", archive)
    if channel == "stable":
        readback(f"{base}/latest/download/appcast.xml", public_feed)
    git("add", "beta/appcast.xml")
    if channel == "stable":
        git("add", "stable/appcast.xml", "maturity/" + tag + ".json")
    if git("status", "--porcelain"):
        git("commit", "-m", f"Publish {channel} updates for {tag}")
        git("push", "origin", "HEAD:refs/heads/update-feeds")


    raw = f"https://raw.githubusercontent.com/{PUBLIC}/update-feeds"
    readback(f"{raw}/beta/appcast.xml", combined)
    if channel == "stable":
        readback(f"{raw}/maturity/{tag}.json", proof)


def readback(url, expected):
    # No gh credentials or local curl configuration. CDN staleness must fail closed.
    public = subprocess.check_output(["curl", "-qfsSL", "--proto", "=https", "--retry", "3",
                                      "--max-time", "180", url])
    if public != expected.read_bytes():
        raise ValueError(f"Anonymous readback failed for {url}. Check CDN propagation and retry.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag")
    parser.add_argument("channel", choices=["stable", "beta"])
    parser.add_argument("--publish", action="store_true")
    args = parser.parse_args()
    if not re.fullmatch(r"v\d+\.\d+\.[1-9]\d*", args.tag):
        parser.error("Expected an exact release tag")
    with tempfile.TemporaryDirectory() as temp:
        mirror(Path(temp), args.tag, args.channel, args.publish)
