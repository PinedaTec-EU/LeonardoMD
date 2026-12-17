# Leonardo ID public card v1

The same bytes travel in a file or a binary QR payload. A decoder must reject
unknown versions and algorithms, invalid lengths, extra bytes and invalid
signatures before returning a card. Maximum size is 491 bytes. There is no
Apple account, URL lookup, private key or trust flag in the payload.

| Field in wire order | Encoding |
| --- | --- |
| Magic | Seven ASCII bytes `LIDCARD` |
| Version | One byte 0x01 |
| Algorithm | One byte 0x01 for Ed25519 |
| Public key | 32 raw bytes |
| Display name | Two-byte unsigned big-endian byte count followed by 1–128 UTF-8 bytes |
| Contact email | Same length prefix, zero for absent or up to 254 ASCII bytes |
| Signature | 64 raw Ed25519 bytes over every preceding byte, without prehash |

Require NFC names with no surrounding whitespace, control, format, illegal or
newline characters. Reject invalid UTF-8. Preserve case. Email consists of a
1–64 byte local part (ASCII letters, digits and `._%+-`, no leading, trailing
or consecutive dots), one @ and at least two dot-separated domain labels.
Each label contains 1–63 ASCII letters, digits or hyphens, with no leading or
trailing hyphen.

Use all 64 lowercase hex characters of SHA-256 over the raw public key for
key comparisons. The first 12 hex digits grouped as `LID-XXXX-XXXX-XXXX`
are a display hint only. A changed key changes this fingerprint. A persistent
profile spanning key rotation needs a separate authenticated binding.

A valid signature binds the claims to a key. It does not establish mailbox
ownership, legal identity, freshness or permission to send requests. Anyone
with a copy can read and redistribute the contact fields. Obtain consent
before sharing and keep trust decisions separate from card import.

## Cross-platform fixture

This fixture was signed with Node.js. Compare the unsigned bytes exactly and
verify the supplied signature. A signer may produce a different valid signature
for the same bytes. Never use signature equality to identify contacts.

Test-only seed is the sequence of 32 bytes from 0x00 through 0x1f inclusive.
Use `Leonardo Test` and `leo@example.com`. Concatenate the following two
hex lines after decoding them separately (signed payload, then signature).

```text
4c494443415244010103a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8000d4c656f6e6172646f2054657374000f6c656f406578616d706c652e636f6d
bc6682aa4d0745da374f6866918670865e11eecb1b31882e7cee39a88c2925b842e1f32007bcb113ee139c3702357d2ed17a02b3757046a7819e66c6971b9e07
```

Expected fingerprint is `56475aa75463474c0285df5dbf2bcab73da651358839e9b77481b2eab107708c`.
The display hint is `LID-5647-5AA7-5463`.
