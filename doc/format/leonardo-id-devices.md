# Leonardo ID device authorization v1

The public identity, registry authority and device are three separate keys.
The profile fingerprint is SHA-256 of the raw Ed25519 public key from a
[verified public card](leonardo-id-v1.md). An owner pins the authority public
key independently of the downloaded registry. Only that authority signs
changes to the roster. A recovered profile does not include that authority
or a device key. A change of profile key needs an explicit new binding.

## Signed registry

Use the following fields in order. All lengths are in bytes. Use unsigned
big-endian integers and raw Ed25519 public keys. Sign everything except the
final signature. The total size is 146 to 4,370 bytes.

| Field | Bytes | Value |
| --- | ---: | --- |
| Domain | 8 | ASCII `LIDREG`, version 0x01, algorithm 0x01 |
| Profile | 32 | Raw fingerprint, not its hex text |
| Authority | 32 | Independently pinned verification key |
| Revision | 8 | Positive, monotonically increasing revision |
| Count | 2 | At most 128 entries including revoked keys |
| Entries | 33 each | Device public key followed by 0x01 active or 0x02 revoked |
| Signature | 64 | Authority signature over the canonical payload |

Sort entries by raw device public key in strictly increasing byte order.
Reject duplicates and keys reused across roles. A revoked device remains
listed indefinitely. Reenrollment requires a fresh device key. Do not
discard revocations to reclaim space when the limit is reached.

Keep the last verified registry in private, per-profile storage. Reject
older revisions, divergent payloads at the same revision, missing previously
seen entries and reactivation of revoked keys. Compare signed payloads,
not signature bytes. A signature can differ across valid encodings of the
same update. Never choose between competing writes by arrival time.
The publisher must serialize updates or enforce a conditional write against
the last authoritative revision. Client checks cannot resolve independent
forks on two devices or recover a deleted local checkpoint.

## One operation

The caller supplies a 32-byte digest of the intended operation. The signing
adapter must bind it to the exact action and immutable signing context.
A transport must read the authoritative current record for each operation.
No cached entry, successful previous operation or local timestamp suffices.
The authority does not have to sign every request.

1. Generate a fresh 32-byte nonce. The request starts with ASCII `LIDFRE`
   and bytes 0x01, 0x01. Append the profile fingerprint, authority key,
   nonce, operation digest and device key, each 32 bytes.
2. Require the exact request context in the transport response. Verify
   the supplied registry against both pins and the stored revision.
   An echo correlates calls. It does not prove a network read. The adapter
   must return unavailable when it cannot guarantee a fresh source.
3. For an active device, sign ASCII `LIDOPR` and bytes 0x01, 0x01 followed
   by the same five fields and SHA-256 of the canonical registry payload.
   Verify the signature under the named device key.
4. Fetch again with a distinct nonce after obtaining the proof. A change
   requires the caller to start over. Record newer revocations even when
   they prevent the current operation.
5. Recheck the stored state after asynchronous work. Run the authorized
   operation only if its registry still matches. Avoid network calls and
   reentry into the same file lock in the protected operation.

A missing fresh response defers a new operation. Local history remains
readable for offline review. A historical signature does not establish
present authorization. A revocation made after the last remote read may
race an operation. Neither globally atomic revocation nor a live CloudKit
adapter is provided by this wire contract.

## Independent Node.js vectors

Test-only Ed25519 seeds contain 32 successive byte values starting at
0x00 for the profile, 0x20 for the authority, 0x40 for device A and 0x60
for B. Revision 1 enrolls A. Revision 2 revokes A and enrolls B. Each line
is a complete Base64-encoded signed registry.

```text
TElEUkVHAQFWR1qnVGNHTAKF312/K8q3PaZRNYg56bd0gbLqsQdwjCmsuuFBvMrwsi4alNNNC8c2HlJtC/4SyJeUvJMilm3XAAAAAAAAAAEAASVDuS/xCVURR2rcg2nbbdyTNmWhGXjdoUBO4QZsqVWdAYacufCsrsxM7R3EC06YA0YyCC5ehKNaHNl3dlwiivp+GYM0IDfcjOR0asYjjwm2tsB//MulCpv2TleikO8YJQM=
TElEUkVHAQFWR1qnVGNHTAKF312/K8q3PaZRNYg56bd0gbLqsQdwjCmsuuFBvMrwsi4alNNNC8c2HlJtC/4SyJeUvJMilm3XAAAAAAAAAAIAAhdFU7RW3d/GkI7KscEB/mqyHiuqBhd5W31DpjSCmT/VASVDuS/xCVURR2rcg2nbbdyTNmWhGXjdoUBO4QZsqVWdAtl7fEgLGHDXg/cZhr87rV/UDz+tF8RzdFl+Ed5LM+v9Xp1n/E0KyFcHN3vnGBY6u3kvHlVEJkduMLA6hevJMAQ=
```

## Guided document signing

For the Leonardo ID protected path, supply a previously trusted association
between the expected profile fingerprint, the assigned signer profile UUID
and the exact signing credential public key. An incoming document cannot
establish this association by itself. The signing credential is separate
from the identity, authority and device keys. Permission to use a device
does not satisfy document review, credential trust or signature-chain checks.

The operation digest is SHA-256 over the following concatenation.

1. ASCII `LIDSGN`, byte 0x01 and byte 0x01.
2. The 32-byte document signing credential public key.
3. The exact canonical bytes of the existing Leonardo signing proof,
   including the session, position, signer profile, identity commitment,
   sealed snapshot, reviewed locations, chain predecessor, index and time.

Prepare the proof before requesting device approval. Only sign inside the
final authorization check. Return the updated session and detached document
signature together. An unavailable source or device produces no signed
session. Denial, cancellation and integrity errors leave the input unchanged.
The host must still confirm that the document, profile binding and session
have not changed before persisting the result.

This is an opt-in Core path. Existing local documents continue to use their
original signing contract. A client handling a protected request must never
fall back to the local signing method after a failed check. The detached
signature format is unchanged and does not attest remotely to authorization
of the device. A recipient can verify the historical signature offline.

## Local key custody

Keep the recoverable profile key, registry authority and device proof key
in separate Keychain services. None of these items requests Keychain
synchronization. The existing profile recovery format exports only the
profile key and public card. The authority and device handles expose their
public keys and role-specific operations. Neither role is restored by
importing a card or recovering a profile.

Provision the authority on the designated administration device. Verify
its public key independently before associating another device with the
registry. A device requests enrollment with a separate public key. Creating
that key grants no membership. After revocation, use a fresh device key
and a new explicit enrollment. Retain the revoked entry in the registry.

Reopening must match the pinned public values. A locked store, a missing
key or inconsistent material is an error. Never quietly generate a new
authority in those cases. A lost authority requires a separate, explicitly
confirmed trust reset. Rotating or recovering a profile does not perform
that reset.

Local registry issuance is serialized against the last stored signed
revision. Uploading the result and resolving remote write conflicts are
separate responsibilities. A successful local revocation is not proof
that a remote device has received it. The consuming application must
require explicit owner consent for administration and preserve the trusted
registry location and pins independently of incoming documents.

### Host responsibilities

Use one canonical, application-owned registry file for each authority and
profile. Never accept the location from an invitation or a document.
The lock serializes changes to that file only. A copy of an earlier signed
registry at a different location is not distinguishable from the original
by signature verification alone. Reopening a copied or rolled-back store
can therefore create a competing branch. The host must preserve the store
and its location across launches. Do not bind a key to an absolute iOS
container path.

Create the authority once with an empty registry at revision 1. Retain the
reference and expected public key. Reopen on subsequent launches. Require
an existing matching registry before issuing changes. Generate a distinct
local device reference for each new enrollment and retain its expected
public key and authority. The administration key signs registry updates,
the device key proves possession for a single operation and the document
credential signs the document. These permissions are independent.

## Private registry transport

The Apple adapter targets devices signed in to the same iCloud account.
It carries a signed device registry only. It is independent of invitations,
email, shared documents and cross-account delivery. A Windows client can
implement the fresh-read contract against another trusted transport. It
must use the same signed bytes and pinned keys and must not silently
switch to another registry when the primary service is unavailable.

The host selects the container and provisions the profile fingerprint and
authority pin through a trusted channel. Never derive them from incoming
requests. The record reveals a stable identifier, public device keys,
membership states and revision history through updates to the service.
The signature authenticates the registry contents but does not encrypt
them. No private keys, recovery codes, names, document digests or operation
challenges belong in the record.

Treat local issuance and remote publication as separate outcomes. A lost
connection after a write leaves the result uncertain. Read back the signed
record and compare it with the intended revision before proceeding. Never
resolve competing histories by blindly overwriting the remote roster.
A disconnected administration device cannot immediately revoke access on
another device. An unavailable remote read must block protected signing,
even if the local copy previously allowed the device.

### Recovering an interrupted publication

Retain the intended signed bytes and the digest of the previously accepted
payload before sending. Only an empty first revision has no predecessor.
After an ambiguous result, reconcile with a direct read using those same
inputs. An exact payload match confirms publication at the time of the
read. A matching predecessor permits an explicit conditional retry. An
absent record permits only a new bootstrap attempt for an empty initial
registry. A competing branch or a missing established record requires
review. Keep the outcome pending if the transport is unavailable.

Reconciliation never writes and never authorizes a document operation.
A retry must repeat all publication checks because the record can change
after reconciliation. The host must preserve pending inputs across restarts
and avoid discarding intermediate revisions before publication is confirmed.

### Signed app validation still required

Before enabling this path, inspect the signed Mac and Little Leonardo
entitlements and provisioning for the same container and environment.
Verify an empty bootstrap, enrollment, signing and revocation across
Mac, iPhone and iPad. Disconnect a reader, switch accounts and race two
publishers to check denial and conflict handling. Verify that no operation
context is uploaded. Test cross-account invitations separately with two
independent accounts. Offline adapter tests do not establish any of these
deployment properties.

### Checking the signed pair

Use the actual Mac bundle and the Little Leonardo app extracted from the
signed archive or IPA. Set the container to the identifier assigned to
both App IDs in Apple Developer. Run the check separately for each
environment used in testing.

```sh
python3 scripts/check-leonardo-id-cloudkit.py \
  --mac-app "$MAC_APP" --ios-app "$IOS_APP" \
  --container "$CLOUDKIT_CONTAINER" --environment Development
```

For distribution, repeat with Production and the intended distribution
artifacts. A successful check only establishes static signing prerequisites.
Record the build identities and environment alongside the device results.
Never commit profiles, certificates, account identifiers or entitlement
dumps as evidence. Leave the feature disabled in ad hoc builds that lack
the required entitlements.

For signature requests, append `--require-push mobile` to check the iPhone
and iPad app, or `--require-push both` when the Mac also needs push delivery.
Require matching APNs environments in the signed executable and embedded
profile. The default check covers CloudKit only. Even a passing push check
does not establish subscription creation, alert permission, delivery, or
successful signature verification. Test those separately on physical devices.
