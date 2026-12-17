# Private signing turns

[CloudKit feasibility](https://github.com/PinedaTec-EU/LeonardoMD/issues/658)
is separate from [visible alerts](https://github.com/PinedaTec-EU/LeonardoMD/issues/659).
These are LeonardoCore primitives for a single private account.

- LeonardoSigningDelivery selects the first pending assigned position. The
  sender retains the original session, exact signed invitation and current
  authoritative document. Verify the response before replacing local state.
  A stale local session, wrong position, untrusted key, modified document or
  replay cannot advance the local session.
- LeonardoSigningInvitation signs a domain-separated message including
  the sender public key and original request bytes. A trusted sender must be
  configured separately from a document credential. Blocking takes priority.
  Never log the invitation or place its bytes in an alert.
- LeonardoSigningCloudMailbox uses the private database. The record name
  reveals the random session ID and turn index. The encrypted request and
  reply fields are capped at 384 KiB each. Preserve the change tag for the
  conditional reply. Reconcile failed writes before retrying.
- The query subscription requests silent refresh only. Hosts must register,
  reconcile paged results on launch and reconnect, authorize the current
  device and sender again, deduplicate alerts and retain protected local
  evidence. Cross-account sharing, delivery and physical acceptance are open.
