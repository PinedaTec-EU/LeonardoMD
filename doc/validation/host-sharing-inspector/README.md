# Host permissions native QA

[Issue #627](https://github.com/PinedaTec-EU/LeonardoMD/issues/627) and [PR #630](https://github.com/PinedaTec-EU/LeonardoMD/pull/630).

The source was `6c32c523b5e5bbf48e1441f89a73c37b8f426f79`. The app ran in a fresh macOS process, PID 70145, started from the QA bundle built by `LEONARDO_SOURCE_PR=630 ./launch.sh --qa`. The evidence-only checkout change records its build in the PR ledger. The app opened the synthetic project as its first test window. The QA process quit normally through the app menu. PID exit was verified. No device sessions were opened.

- [Edit sharing](edit-permissions-en.png). Created a share with a read-only folder and an excluded nested folder, reopened it through Edit sharing and confirmed those saved selections. Changed the exclusion back to inheritance and saved. Removed only the synthetic share after the check.
- [English Help](help-chapter-14-en.png) and [Spanish Help](help-chapter-14-es.png). Opened each through the app Help menu, navigated to chapter 14 via the outline, and visually verified the updated permissions paragraph. The opened working copies matched the candidate bundle bytes. EN SHA-256 `abebbb99ada390b5e0611cf91455a9ff19c59480491c3b0bf0ea7f6f6b0b81c0`. ES SHA-256 `e58ffff027f490827a5cc03ca4faca692088b300d196330b831d5523282c3bef`.

The ad-hoc QA bundle's registered Sync helper was offline. The local synthetic selection persisted, but the paired-host/client runtime path could not be verified using that bundle. The UI reported the unavailable service after the write. No real device was paired or existing share edited.
