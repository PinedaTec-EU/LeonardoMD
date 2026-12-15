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
