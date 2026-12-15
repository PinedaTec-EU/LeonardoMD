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
