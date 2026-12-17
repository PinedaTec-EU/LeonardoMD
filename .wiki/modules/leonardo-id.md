# Leonardo ID

[Local profiles](../../doc/format/leonardo-id-local-profiles.md) and
[device authorization](../../doc/format/leonardo-id-devices.md) specify the
formats. Start in `Sources/LeonardoCore`.

- `LeonardoIDProfileStore` manages local personal and professional profiles
  and explicit selection. Public cards bind claims to a key. They do not
  establish civil identity or grant sender trust. Keep private keys in the
  injected protected storage. Recovery restores a profile key, never device
  or roster authority. Dual-signed transitions preserve historical verification.
- `LeonardoIDRoleCustody` separates device and registry authority keys.
  Signed enrollment and revocation are checked against pinned authority and
  retained history. Restoring an old copy of all local state can also roll
  back its high-water mark. Recovery alone cannot revoke a lost device.
- `LeonardoIDCloudRegistry` transports a signed roster, not documents.
  Its CloudKit adapter uses the private database and conditional writes.
  Reconcile ambiguous results by reading again before deciding to retry.
  The host must provide the trusted registry location, pins and an authoritative
  fresh read for protected signing. Cached or unavailable state cannot
  establish current signing permission.
- `LeonardoIDGuidedSigning` binds the signing operation to device policy.
  Host UI, real device revocation, production provisioning and cross-account
  delivery remain separate. The static CloudKit checker can verify APNs grants
  with `--require-push both`. This cannot establish runtime delivery.
