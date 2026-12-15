# Local Leonardo ID profiles

A local profile associates a personal or professional context with one
[public card](leonardo-id-v1.md). Store the public metadata in an app-owned
private location outside documents, shared project folders and exports.
The full key fingerprint identifies a local key binding. Do not select by
display name, email or the shortened display code.

- Creating a profile requires explicit user intent. It does not activate it.
- Select an active profile explicitly. Clearing the selection is valid.
- Public card claims are self-asserted. Local profile selection authorizes
  neither trust in a sender nor automatic signing of a document.
- Keep private material in protected storage under an identity-specific
  reference. Never put it in the metadata file, invitations, Wallet or QR.
- A missing or mismatched key must not cause automatic regeneration. Keep
  the original public evidence available and do not silently switch profiles.

## Device boundary

This local binding cannot prove that a new device belongs to the same person.
Restoring metadata alone must never enroll that device. Recovery, authorized
device enrollment, revocation freshness and continuity across key rotation
require explicit protocols before shipping a multi-device profile UI.

## Portable recovery v1

An explicit export creates one encrypted backup of one profile and a separate
random recovery code. A client must keep them apart. Anyone with both can
use the same identity. Never put the code in logs, the filename, an invitation,
the backup itself or automatic clipboard history. The caller must require
explicit user authorization before exposing either value. This Core API
does not provide an authentication screen.

The code encodes a fresh uniformly random 32-byte key as 64 lowercase ASCII
hex digits. Decode pairs of digits directly to bytes. Do not treat the
characters as a password or use their UTF-8 bytes as the AES key.

| Offset | Bytes | Value |
| --- | ---: | --- |
| 0 | 8 | ASCII `LIDBACK` followed by 0x01, also the complete AES-GCM additional authenticated data |
| 8 | 12 | Fresh random nonce |
| 20 | variable | AES-256-GCM ciphertext |
| End minus 16 | 16 | Authentication tag |

Reject files outside 179–560 bytes before decoding. Authenticate before
interpreting the plaintext. It contains a single kind byte (0 personal or
1 professional), the 32-byte Ed25519 seed and the exact signed public card
through the last byte. Verify the card and the correspondence of its public
key to the seed. Compare the full fingerprint with the expected identity
before treating a restored profile as a known contact.

Restoration may add a distinct profile or repair a missing key for an exact
match of the stored card and kind. It must not overwrite a key, change the
selection, change trust, restore document signing credentials or authorize
a device. Losing the code makes this backup unusable. Generating another
backup does not invalidate previous copies. Recovery duplicates key material
and cannot disable a lost device. Device revocation requires a separate
authority and freshness policy before exposing this workflow in the app.

### Independent interoperability vector

Use the signed public card and synthetic seed from the public card fixture.
The professional profile uses kind 1. For this test only use byte 0xab repeated
32 times as the key and nonce 0102030405060708090a0b0c in hex. Node.js
AES-256-GCM produces this 206-byte file, shown as Base64 for readability.

```text
TElEQkFDSwEBAgMEBQYHCAkKCwxDOVCYx2tA6A/LO4Lw7xmE7AVWYSs5MkSSaxor/WkknKMMHCtG0IYW/8QvyMPeJui6hblYGgcMzXpyKv3pkv775pBey9MCzPkUaOFLGUmw4Bt04xG6leUATyvNsT6OR3EsBBKPmLU/pqxc5BcjD38SS90FRpv7VJyEoSYqwwLPnfg0LAS3ik4ZNgdy2HI0Lrm0/WSX/kjBLzrUPcn6AOO228P16//A94ZH0HJZiXPHhs0fr2RFhTdT6/8=
```

## Planned key rotation evidence v1

A planned transition requires both signing keys. It connects two exact
public cards and lets a verifier retain every historical card. It cannot
establish control after compromise or loss of the old key.

| Field in wire order | Encoding |
| --- | --- |
| Domain and version | ASCII `LIDROT`, byte 0x01 for v1 and byte 0x01 for Ed25519 |
| Previous card | Unsigned big-endian two-byte count and exact signed card bytes |
| Successor card | Same encoding, with a different public key |
| Previous key signature | 64 raw bytes |
| Successor key signature | 64 raw bytes |

Both keys sign the same prefix through the end of the successor card,
including lengths and header. Neither signature covers the other. Verify
both cards and both signatures. Reject truncation, trailing bytes, unknown
versions and algorithms. A transition occupies 360–1,122 bytes.

Pin verification to a previously retained full card. Never derive that
anchor from the incoming history alone. Accept at most 32 ordered transitions.
Each previous card must equal the preceding retained card byte for byte,
including its signature. Reject repeated keys and preserve earlier cards
for checking older evidence. Never silently transfer sender trust or
interpret a successful check as proof of the most recent state. Two
separately valid branches can exist. A client seeing competing successors
must suspend automatic selection and obtain independent confirmation.
An offline verifier cannot discover withheld transitions or revocations.

### Independent rotation vector

The first card is the public card fixture. The second uses the same name
and email and a synthetic seed of byte values 0x20 through 0x3f inclusive.
The Node.js vector is 414 bytes with SHA-256
`af71d2b170a7ee0f5bb0e0d7153561e31aa8af7b9a57f6d55d72ec1ca8874515`.
Implementations verify the signatures instead of assuming unique signature bytes.

```text
TElEUk9UAQEAiUxJRENBUkQBAQOhB7/zzhC+HXDdGOdLwJln5NYwm6UNXx3chmQSVTG4AA1MZW9uYXJkbyBUZXN0AA9sZW9AZXhhbXBsZS5jb228ZoKqTQdF2jdPaGaRhnCGXhHuyxsxiC587jmojCkluELh8yAHvLET7hOcNwI1fS7RegKzdXBGp4GeZsaXG54HAIlMSURDQVJEAQEprLrhQbzK8LIuGpTTTQvHNh5SbQv+EsiXlLyTIpZt1wANTGVvbmFyZG8gVGVzdAAPbGVvQGV4YW1wbGUuY29t9dSsCjiOg4xcVs2fW+RKy6yo6sAqYzVzmpyM/3h394z/Sdfp3PNYRqnc3TvENN0/MtUexoi1pCH6VKwQFK39DxPXRcwVSEBi7rH4woJTpxqOXVOcUexWQ4kF4Y7bjB2mcxu5v9PSb+py5wzQNzbyiL0VYL49Go37XUJUFk1uLQFRyqr2xbe7oOSxrRFPZRVhiSz1Opgxv2fTmmTpfJPTgI50AUce3Y8mLt+C5JtmDrCvHcFJLVq4XWZY51WwNCYP
```

## Local rotation lifecycle

The caller selects the current full fingerprint to rotate. Rotation requires
access to the current private key. The store generates a fresh key, preserves
the profile kind, display name and contact address, and signs the transition
with both keys. A successful write replaces the current binding and appends
the proof in one metadata update. If this profile was active, explicitly
select the successor before use. Another profile's selection is unchanged.

Retired private keys remain protected. The profile store uses only public
cards and transition signatures for historical verification. It does not
look up retired keys to sign, export or select a retired profile. A known
retired fingerprint cannot be restored as a new profile in the same store,
even when the retired key is missing.

The recovery v1 file carries only the exported version of the profile.
Create a fresh backup after rotation. Restoring to a blank device does not
bring over the history, establish freshness or invalidate an older backup.
The local metadata alone cannot detect rollback to a complete earlier valid
snapshot. A verifier must retain its own trusted anchor and last known
state separately before relying on continuity across devices.

Each local record requires its original card, ordered public transitions,
current card, kind and key reference. The store verifies that the chain ends
at the exact stored current card and prevents reuse of a public key anywhere
in another profile's history. Total local metadata is bounded to 256 KiB.
The unreleased local schema has no migration path for earlier development
snapshots. The public card and encrypted backup formats are unaffected.
