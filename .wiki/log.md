# Changes

- 2026-12-17 · [PR #663](https://github.com/PinedaTec-EU/LeonardoMD/pull/663) documents [profile recovery, role custody and device authorization](modules/leonardo-id.md).

- 2026-11-29: [#618](https://github.com/PinedaTec-EU/LeonardoMD/issues/618) presents missing local documents with their filename, clipboard recovery for the original path, and Finder access to the original folder when present. Unrelated errors keep their existing presentation. Bilingual Guide v170 documents both recovery actions.

- 2026-11-26: [#475](https://github.com/PinedaTec-EU/LeonardoMD/issues/475) preview follow-up selects only an installed real Python 3.9+ runtime from supported macOS paths, never invokes the `/usr/bin/python3` developer-tools shim, and reports an actionable preview-only recovery while ordinary Sync continues. The loopback registration boundary rejects managed `DesktopPeers`/`MobileSync` cache paths, including revoked remote content, and now rejects canonical local resources that resolve into those roots from an ordinary document. Bilingual Help advances to Guide v152. The local candidate builds and packages the helper; focused `BundledUserGuideTests` (4), `SyncHelperHostTests` (7), plugin tests (51) and guide package tests (3) pass. Native GUI acceptance remains intentionally outside this no-GUI handoff.

- 2026-11-26: [#474](https://github.com/PinedaTec-EU/LeonardoMD/issues/474) / draft [PR #610](https://github.com/PinedaTec-EU/LeonardoMD/pull/610) correction: the Sync preview endpoint now lives in a dedicated owner-only `Preview` directory beneath Application Support, so a normal existing 0755 `LeonardoMD` directory is not rejected or rewritten. The endpoint credential remains 0600 and an insecure 0755 preview leaf is rejected. The unused Swift `previewEndpointURL` duplicate was removed; the bundled worker and installed plugin continue to share the Python service path. No GUI was used.

- 2026-11-24: [#588](https://github.com/PinedaTec-EU/LeonardoMD/issues/588) uses Leonardo Classic for the initial session and preferences without a palette. Explicit preferences retain their saved palette. Bilingual Help v137 documents the default.

- 2026-11-22: [#517](https://github.com/PinedaTec-EU/LeonardoMD/issues/517) judge-blocker follow-up: macOS guided-signing actions now bind to the selected signer position, guard asynchronous target publication against selection races, advance through repeated occurrences, and give rubric-only profiles a transient declared-identity profile ID. Core treats unassigned rubric fields as ordinary required/optional data, compares complete rendered locations for readiness, and restores `readyToSign` after `resume` plus `begin` when the last location was already confirmed. Focused recorder validation passes 15 Core + 9 App tests; PR #520 build delta is 76. Packaged macOS/iOS QA remains owned by the parent task.

- 2026-11-21: [#517](https://github.com/PinedaTec-EU/LeonardoMD/issues/517) correction/import follow-up: signed-sidecar history may retain multiple semantic revisions at one local path, while the exact document identity and revision remain single-writer. Import selects only that exact revision and preserves older audit sessions; the protected store compares the target session inside its file-lock transaction so progress from another open document is retained. A focused persistence regression covers historical revisions and same-revision forks.

- 2026-11-21: [#517](https://github.com/PinedaTec-EU/LeonardoMD/issues/517) follow-up: Little Leonardo signing copies now include a read-only full Markdown preview with exact occurrence-keyed navigation and fail-closed action gating; signed rubric overlays are shown only after independent proof verification. macOS and iOS panels disclose optional fields that remain blank before sealing. Public Keychain trust reads cannot open authentication UI (including legacy macOS login-keychain interaction), and the state is restored immediately after each read. Bilingual Help advances to v110 (EN `abfbf8b822de4f0c1af2fbdb8e2fb456b37b08751599ac4833c1b2b3f9ae7ed4`; ES `a7fe6c65fdb1aafc5010fe61991f58eda720321cadce120e62dc31afc480fad5`). Focused Swift tests pass 32/32; recorded macOS/iOS build deltas are 34/35.

- 2026-11-21: [#517](https://github.com/PinedaTec-EU/LeonardoMD/issues/517) adds the MDLF v2 guided-signing contract and protected sidecar foundation. The native and plugin validators select matching v1/v2 schemas; the session tracks exact source-order occurrences, per-position rubric reuse, late first assignment only for still-pending positions, salted identity commitments, external trust and chained detached proofs. Persistence uses locked CAS transactions, size/type checks before reads and 0600 atomic publication. Focused Swift verification is pending a source PR/ledger entry; plugin tests pass 39/39.

- 2026-11-21: Follow-up for [#517](https://github.com/PinedaTec-EU/LeonardoMD/issues/517), [#522](https://github.com/PinedaTec-EU/LeonardoMD/issues/522) and [#523](https://github.com/PinedaTec-EU/LeonardoMD/issues/523): macOS guided signing captures use a signing-only rubric canvas and assigned fields reject the generic insertion path. Verified completed positions render occurrence-keyed rubric overlays without mutating the source snapshot. Little Leonardo keeps credential enrollment as a separate, explicitly labeled control outside the credential picker hit target; bilingual Guide v109 documents the consent boundary and explicit exchange.
- 2026-11-21: [#514](https://github.com/PinedaTec-EU/LeonardoMD/issues/514) explains unavailable saved locations on Home and adds retry and path repair. Shared source relocation requires confirmation and retains the share identifier and scope. The English and Spanish guides describe the recovery; the reconciled candidate packages it as Guide v150 (EN `5a1f977777180d52b40d5d577b7f212fcc7b120b54bf98dab1dde6d3edb7fd83`, ES `22c7954087c889d48faa6e3b5acb00643ecfa1e68b87df7a1c7ec119a03ac197`).

- 2026-11-26: [#514](https://github.com/PinedaTec-EU/LeonardoMD/issues/514) CI triage: the
  document-recent regression was coupled to the hosted process-global AppKit
  `NSDocumentController` store. The production path remains native through an
  AppKit adapter; the focused test now injects an in-memory store and covers
  stale-source removal, destination deduplication and ordering without touching
  host recents. The rebased candidate on `727a7446` passes the five focused Home
  availability/persistence tests; full current-head CI remains pending.

- 2026-11-26: [#514](https://github.com/PinedaTec-EU/LeonardoMD/issues/514) was
  reconciled again onto current `origin/main` `32efc6f2`, retaining merged #499's
  exact Guide v146 table-pagination baseline and regenerating Guide v150 from
  the combined table-pagination and Home-recovery sources. No new GUI/native
  Help claim is made; regenerated v150 requires current-head packaged smoke.

- 2026-11-26: [#514](https://github.com/PinedaTec-EU/LeonardoMD/issues/514) final
  packaged QA ran on exact draft source `724390f75e36e923866efee9857e8b9dc2c5e963`
  (version `0.3.2318`, ledger build 20). Native Home smoke covered missing,
  warning-menu, intentional Cancel and successful `Use this location` recovery
  using only a synthetic project. Native Help opened Guide v150 chapter 7 in
  English and Spanish; exact working-copy hashes are EN
  `0e17463a0052718973fde8591255226bb9ec9f0e27d1f2ef2686e438b748e9f4` and ES
  `2e344eb7e182afb2d44f02a3a077b459b6e003a9b4c8ba1e4da5c557cf6d8ddd`.
  Durable scoped captures and metadata are in
  `doc/validation/home-recovery-v150/captures/`. QA PID 94241 was quit through
  the native application menu and the exact executable/helper path check at
  `2026-11-26T10:07:43+01:00` found no task-owned process.

- 2026-11-26: [#514](https://github.com/PinedaTec-EU/LeonardoMD/issues/514) strict
  correction on current `origin/main` `bb0f1fab`: Home recovery now consults
  persisted sharing authority when an additional instance has no loaded Sync
  cache, permits only an unshared local repair there, and refuses a shared move
  without the primary instance while preserving the project UUID and explicit
  consent boundary. Replacement projects and `.mdlz` packages are validated by
  the canonical open contracts before favorites, Recents or sharing mutate;
  recovery errors use the selected language. Focused Home/Help tests pass 11/11
  at PR build delta 22; package tests pass 3/3. Guide v159 hashes are EN
  `897e3177416a818688d6eba1e5761a7b13d78a611042702e3864beb8f191104f` and ES
  `c1b370b4b12e3724cf270d341f3f6caa358b3a7df3ab547ef891ea282c0fef52`.
  Existing scoped native captures remain historical evidence; no GUI retake is
  claimed for this source-only correction.

- 2026-11-26: [#514](https://github.com/PinedaTec-EU/LeonardoMD/issues/514) was
  reconciled onto current `origin/main` `dab6e5cf`, retaining merged #497's
  Guide v158 rubric-selection/deletion guidance and the full bilingual Help
  body. The corrected Home recovery source and focused regression tests remain
  equivalent; deterministic packaging advances the active pair to Guide v165.
  Invalid replacement validation was checked for temporary extraction cleanup;
  the canonical package opener does not publish an application-support artifact
  before validation succeeds, and failed opens do not return a workspace to
  discard. No new GUI/native Help claim is made; current-head CI is required.

- 2026-11-20: [#505](https://github.com/PinedaTec-EU/LeonardoMD/issues/505) selects macOS, iOS, packaging and plugin checks from an immutable PR comparison. Additive labels can request more validation. The aggregate check enforces the plan and pushes to main run every suite. See [CI suite selection](../doc/ci-validation.md).

- 2026-11-20: [#502](https://github.com/PinedaTec-EU/LeonardoMD/issues/502) splits `.github/workflows/ci.yml` into concurrent macOS test, Little Leonardo simulator, and package jobs. The existing `test` check requires success in all three. Little Leonardo installs the test build and seeds recovery before running the selected unit and UI cases in one XCTest invocation.
- 2026-11-18: [#472](https://github.com/PinedaTec-EU/LeonardoMD/issues/472), [PR #473](https://github.com/PinedaTec-EU/LeonardoMD/pull/473): the default-off non-document visibility preference remains limited to file-list rows and does not affect access or Markdown-linked assets. Little Leonardo now opens valid `.mdlf`/`.mdlr` entries in the existing Leonardo-aware reader, including remote project links, with forms still disabled/read-only. Bilingual Guide v98 documents the formats and limitation; packaged-process Help/practice acceptance passed on source `a357aaeb0dbc4f7cf4f1fbf4f5ca3e0c6080dde0`. Exact macOS/iOS preference captures and acceptance details are recorded in `doc/validation/non-document-files/pr473/exact-head-a357/`.

- 2026-11-17: [PR #369](https://github.com/PinedaTec-EU/LeonardoMD/pull/369) now aborts if authenticated STATUS reconciliation returns no context after a concurrent connection commit. The affected projects stay quarantined and the journal remains reconciliation-required; if persistence fails, the original write-ahead ticket is preserved. The focused regression covers the initial STATUS callback, the post-403 recheck and marker-promotion failure on iPhone 18 Pro Max / iOS 27.0 Simulator. Result bundle: `/private/tmp/ll369-obsolete-auth-final-20261117.xcresult`. Compilation ledger delta: 81; exact-head CI and strict review are pending at this source checkpoint.

- 2026-11-15: Reconciled [PR #369](https://github.com/PinedaTec-EU/LeonardoMD/pull/369) with the current [PR #435](https://github.com/PinedaTec-EU/LeonardoMD/pull/435) head, preserving per-project and per-file authorization denial behavior while integrating attempt-scoped Little Leonardo diagnostics. The combined English/Spanish guide is revision v80 (EN `2ae32f3bf7f9c1c20a6292a67936b7a2761d0da21e48ac1f34dfb07e3b773349`; ES `6ea33e78be9699ce5b14509c087665649c9721e40daab3195ce25df7183b1cff`) because a personal v79 copy already exists; v79 remains untouched. The Guide package tests pass 3/3 and the full recorded `swift test` passes with zero failures (build delta 73). Exact-head CI for `fd69320b3fb0fc85588bc8d1eb3b49ab01e16779` is running; packaged v80 Help/practice acceptance remains pending while macOS is locked. The original physical transfer tracked by [#380](https://github.com/PinedaTec-EU/LeonardoMD/issues/380) is still a separate open acceptance item.

- 2026-11-14: [#450](https://github.com/PinedaTec-EU/LeonardoMD/issues/450) isolated the Xcode 26.3 `swift test` signal 6 to the HTTPS project-download test. Its public generic revocation helper used async closure literals as default arguments, matching Swift's cross-module context-metadata failure. Defaults now resolve in the library body; the focused and full local suites pass, with exact-head Xcode 26.3 CI pending.

- 2026-11-11: [#429](https://github.com/PinedaTec-EU/LeonardoMD/issues/429), [PR #430](https://github.com/PinedaTec-EU/LeonardoMD/pull/430): Little Leonardo groups shared projects beneath their linked Mac, with expandable projects/files, local review for newly shared projects and file notices, and offline retention/cache release at both levels. The #421 stable sync-status fix is included. Guide revision 56 and bilingual workflow documentation are updated. iOS Release build, full Swift suite, focused guide XCTest and 119 packaging/script tests pass (seven engine-dependent skips); packaged Help smoke, exact-head UI screenshots, integration and TestFlight are still pending.
- 2026-11-12: PR #40 combines window-scoped literal/regex Find from [#434](https://github.com/PinedaTec-EU/LeonardoMD/issues/434) with the premium controls requested in [#39](https://github.com/PinedaTec-EU/LeonardoMD/issues/39). Search uses temporary highlights and activates/selects matches without changing source. Bilingual Help advances to v62; its native acceptance record is [in-editor search validation](../doc/validation/in-editor-search/README.md), QA build 0.3.1333. PR #40 also fixes the stale package-revision expectation tracked by [#431](https://github.com/PinedaTec-EU/LeonardoMD/issues/431); the check now derives the expected revision from the generated artifact.

- 2026-11-06: [#380](https://github.com/PinedaTec-EU/LeonardoMD/issues/380), [PR #382](https://github.com/PinedaTec-EU/LeonardoMD/pull/382): pinned HTTPS `URLError`s retain their domain, code and other metadata while adding an operation/HTTP/byte diagnostic to the existing localized error. A real TLS response-cut test verifies partial bytes without leaking URL/credentials/IDs/content. The owned iOS 27.0 Simulator status-error alert and full recovery flow pass after isolating stale test peer data; the physical 338,658-byte image cause remains unconfirmed. Help advances to v22, preserving personal copies v20/v21 allocated to parallel work; TestFlight and issue closure remain pending.

- 2026-11-05: [#350](https://github.com/PinedaTec-EU/LeonardoMD/issues/350) completion-winning cancellation correction: a remote completion observed while Mac cancellation is pending is persisted as `completedBeforeCancellation`, discarded from review/save, and remains terminal across restart. Focused `RubricCaptureTests` passes at delta 36 (16 tests); full `swift test` passes at delta 37 (364 XCTest, 30 expected skips, 42 Swift Testing, zero failures). Final native evidence maps to source `7dbf8bdfacc4e4d5ba4f015933a62c4c12e382ee`.

- 2026-11-05: [#319](https://github.com/PinedaTec-EU/LeonardoMD/issues/319) extracts macOS source sharing into a required optional per-user helper; app manages registration/master consent, outbound operations fail closed and saved-file snapshots survive editor exit. Later owner-authorized native acceptance validates registration, reading after owner-editor exit, launchd helper restart and disable/offline behavior; no physical reboot is claimed.

- 2026-10-20: [#249](https://github.com/PinedaTec-EU/LeonardoMD/issues/249) retires the proprietary mobile Git implementation and exclusive dependencies. iOS retains direct read-only snapshots and recovery exports of old corpus states; desktop direct synchronization and installed-system-Git tools are preserved. Persistence also rejects overwriting recovery archives independently of library memory ([#251](https://github.com/PinedaTec-EU/LeonardoMD/issues/251)). Native/automated evidence is tracked on the source PR; no Windows implementation or release is claimed.

- 2026-10-20: [#244](https://github.com/PinedaTec-EU/LeonardoMD/issues/244) adds ADR 0002 comparing custom Git, libraries, provider APIs, desktop mediation and reduced scope. Owner selected iOS read-only/offline cache and editable macOS/Windows desktop synchronization, replacing the first draft's editable-mobile proposal. Git retirement, legacy recovery and Windows conformance remain pending; existing runtime and in-flight work are preserved.

- 2026-10-20: [#208](https://github.com/PinedaTec-EU/LeonardoMD/issues/208), [PR #213](https://github.com/PinedaTec-EU/LeonardoMD/pull/213): Preview table drag controls commit point geometry through a scoped native transaction, migrate Markdown safely to MDLF, and persist content-minimum row/table heights. Source-bound geometry and matching Swift/plugin schemas prevent stale layout and silent metadata loss. Native and browser QA details: [table resizing](../doc/validation/table-resizing.md).

- 2026-10-15: [#146](https://github.com/PinedaTec-EU/LeonardoMD/issues/146): Visible front matter uses a left border bound to the same `--ld-heading` token as document titles.

- 2026-10-14: [#128](https://github.com/PinedaTec-EU/LeonardoMD/issues/128), [PR #129](https://github.com/PinedaTec-EU/LeonardoMD/pull/129): Interface Language and its global-scope note now live inside General, before Palette; the shared language binding is unchanged.

- 2026-10-12: [#123](https://github.com/PinedaTec-EU/LeonardoMD/issues/123), [PR #124](https://github.com/PinedaTec-EU/LeonardoMD/pull/124): Added global Updates preferences, explicit stable/beta choice, common stable trust root, atomic beta-feed composition and a release acceptance matrix. Durable pending-decision and canonical-tag regressions are tracked in [#125](https://github.com/PinedaTec-EU/LeonardoMD/issues/125) and [#126](https://github.com/PinedaTec-EU/LeonardoMD/issues/126). Hosted acceptance remains separate in #15/#84.

- 2026-10-10: [#121](https://github.com/PinedaTec-EU/LeonardoMD/issues/121) now has a reproducible specific-failure guarantee: normal upload/receive sessions have bounded post-EOF diagnostics; injected publication failure preserves exact journal/ref bytes and requires confirmed process/stream cleanup before one identical retry. Compile delta193 passes 340 XCTest cases (ten optional skips) and twelve renderer tests. Normal real Git fetch/push also verifies every launched session's exit, separate stream EOF and single handler completion. Original intermittent causality remains unproven; this correction meets the diagnostic alternative without raising transport timeout or skipping the test. Native Git repetition passes at delta192 (138.046s UI, 143.760s server), with identical native fixture/mobile/shared sources through delta193 and all 185 production/UI hashes still matching both capture manifests. Current-head CI and fresh strict judgment remain delivery gates.

- 2026-10-09: Hardened the real Git SSH fixture for [#121](https://github.com/PinedaTec-EU/LeonardoMD/issues/121): session phases now expose handler, request, process, pipe and channel lifecycle; process stop terminates before closing stdin and bypasses queued writes; cleanup and real fetch/receive regressions pass with one native fixture skip.

- 2026-10-07: Initial native macOS implementation under [issue #1](https://github.com/PinedaTec-EU/LeonardoMD/issues/1). Added standalone viewer and focus story, offline opt-in engines, and premium controls. Native QA registered [bug #2](https://github.com/PinedaTec-EU/LeonardoMD/issues/2) for missing Mermaid labels and [bug #3](https://github.com/PinedaTec-EU/LeonardoMD/issues/3) for relative images; corrections and final evidence remain part of the same PR.

- 2026-10-07: [#25](https://github.com/PinedaTec-EU/LeonardoMD/issues/25) closes symlink search escapes and target mutations with explicit omission/rejection policy and actual link fixtures; [#26](https://github.com/PinedaTec-EU/LeonardoMD/issues/26) requires confirmation before document-authored local links activate system handlers. ADR/validation and this memory record the policies. [#9](https://github.com/PinedaTec-EU/LeonardoMD/issues/9) remains open for the mouse/accessibility discrepancy despite a passing fresh-process keyboard flow.
- 2026-10-07: #15 adds Sparkle menu checks and signed release preparation, tracked by https://github.com/PinedaTec-EU/LeonardoMD/issues/15.
- 2026-10-07: Added the approved pencil-lettered About banner, reusable native About window and runtime bundle version display for [#27](https://github.com/PinedaTec-EU/LeonardoMD/issues/27), initially stacked on MVP PR #8 and now integrated through PR #28.
- 2026-10-07: Added per-session document tabs, local Markdown drops, header location actions and cross-tab close/file-operation protection for [#19](https://github.com/PinedaTec-EU/LeonardoMD/issues/19), initially stacked on #8, now targeting main. Independent native view ownership preserves editor undo and reading position without copying document state between tabs.

- 2026-10-07: Refreshed #19 on main with #27/#31 integrated. Added actual native URL-provider regression coverage and constrained sidebar relocation to project-owned sources; document drops remain non-destructive.

- 2026-10-07: Added single-instance ownership, acknowledged launch forwarding and external document tab routing for [#22](https://github.com/PinedaTec-EU/LeonardoMD/issues/22), now targeting main after #21 integration. Native QA covers repeated and simultaneous executable launches plus Launch Services reopen/open-document events.


- 2026-10-07: Single-instance integration exposed a Git output completion race in hosted CI. [#35](https://github.com/PinedaTec-EU/LeonardoMD/issues/35) drains both subprocess streams through EOF before returning, with short/large-output and failed-launch regressions.

- 2026-10-08: Implemented preview tag pills and current-project `tag:` search for [#20](https://github.com/PinedaTec-EU/LeonardoMD/issues/20). Shared the metadata parser with Core; added extraction, streaming-search, AppSession and real WebKit regressions plus reproducible CI captures.

- 2026-10-08: Revalidated [#9](https://github.com/PinedaTec-EU/LeonardoMD/issues/9) and [#31](https://github.com/PinedaTec-EU/LeonardoMD/issues/31) on 0.1.0 build 1 (`041c63b`) and closed both as no longer reproduced in the tested context. Corrected project root alias handling for [#33](https://github.com/PinedaTec-EU/LeonardoMD/issues/33), preserving symlink-component checks.

- 2026-10-08: Prepared shared release-ledger adoption from seed 0.1.56, per-PR deltas, canonical packaged metadata and referenced release skills. Central automatic writers and CI access remain activation dependencies. Tracking: [#38](https://github.com/PinedaTec-EU/LeonardoMD/issues/38).

- 2026-10-08: Aligned #38 with the shared non-.NET `release.feature.build` semantics and added success-only Swift compilation recording; deltas count recorded commands rather than PRs. [#38](https://github.com/PinedaTec-EU/LeonardoMD/issues/38).
- 2026-10-08: Reopened [#22](https://github.com/PinedaTec-EU/LeonardoMD/issues/22): product-wide ownership replaces bundle-specific ownership; forwarded document batches reactivate after loading. Old QA executables require a graceful one-time quit.

- 2026-10-08: Reconciled #38 with integrated signed-update packaging and product-wide instance ownership. Sparkle preserves ledger metadata and rejects release version/build overrides. [#38](https://github.com/PinedaTec-EU/LeonardoMD/issues/38).

- 2026-10-08: Added English-default global language selection and English/Spanish resource catalogs for [#57](https://github.com/PinedaTec-EU/LeonardoMD/issues/57).
- 2026-10-08: Verified central policy dispatch and protected serial materialization under [#38](https://github.com/PinedaTec-EU/LeonardoMD/issues/38), then published stable [0.1.64](https://github.com/PinedaTec-EU/LeonardoMD/releases/tag/v0.1.64) from `3aebf44` with Developer ID, Apple notarization/stapling and signed update assets. [#61](https://github.com/PinedaTec-EU/LeonardoMD/issues/61) records automatic generated-branch cleanup; pinedatec-ci#279 remains the separate automatic merge permission gap.

- 2026-10-08: refreshed the immutable engine to integrated `fdc500c76d3f42f1162cd48ad1997601cce06336`, correcting accepted-notes proposal body outputs ([central #289](https://github.com/PinedaTec-EU/pinedatec-ci/issues/289)); live notes completion stays under [#38](https://github.com/PinedaTec-EU/LeonardoMD/issues/38).

- 2026-10-08: Added the ARX-style source-merge dispatch adapter and documented automatic App version/prepared-note writes separately from accepted publication. [#69](https://github.com/PinedaTec-EU/LeonardoMD/issues/69).

- 2026-10-09: Added the native QA launch convention to root `AGENTS.md` for [#80](https://github.com/PinedaTec-EU/LeonardoMD/issues/80): XCTest uses a test runner; visual QA preserves the real packaged executable, checks dependencies and verifies fresh-process readiness while respecting product-wide instance ownership. Original harness correction and runtime validation remain pending.

- 2026-10-09: #80 QA packaging now copies the real signed bundle via `scripts/qa-bundle.py`; `launch.sh --qa` uses it, and build packaging rejects test-runner executables/XCTest linkage. See https://github.com/PinedaTec-EU/LeonardoMD/issues/80.

## 2026-10-09 — Little Leonardo work in progress

2026-10-09 — #92 / PR #93: registered [#112](https://github.com/PinedaTec-EU/LeonardoMD/issues/112) after the real iOS Git acceptance flow exposed a SwiftUI readiness-publication warning. `MarkdownPreviewController` now defers, deduplicates and generation-checks WebKit readiness callbacks; focused renderer tests cover ordering and stale hosts. Validation is pending the parent build.

[#92](https://github.com/PinedaTec-EU/LeonardoMD/issues/92) defines the iOS companion, direct read-only LAN snapshots and folder-scoped Git editing. The new standalone `LeonardoSync` target provides corpus boundaries, offline state/persistence and safe project snapshot reading. See [mobile contract and pending implementation](../doc/mobile/little-leonardo.md). This does not establish a runnable iOS app or completed synchronization.

Native iOS checkpoint for [#92](https://github.com/PinedaTec-EU/LeonardoMD/issues/92): shared `LittleLeonardo` Xcode scheme builds for iOS Simulator; a fresh process on iPhone 17 Pro Max loads synthetic cached direct/Git projects. Native local reading and Git-mode offline mutation controls exist; no network/Git synchronization claim. CI includes the iOS build and the ledger scopes `Mobile/**`.

Pairing checkpoint for [#92](https://github.com/PinedaTec-EU/LeonardoMD/issues/92): explicit consent/project grants, one-use expiring invitations, persistent revocation, hashed authorization metadata and a Keychain adapter. Fourteen sync regressions pass; iOS compiles. TLS/network and UI wiring are still pending. Host-directory alias regression tracked in [#96](https://github.com/PinedaTec-EU/LeonardoMD/issues/96).
- 2026-10-09: Removed the redundant Preferences action and footer spacer from the document outline. Preferences remain in the application menu (⌘,). Tracking: [#88](https://github.com/PinedaTec-EU/LeonardoMD/issues/88).

HTTPS checkpoint for [#92](https://github.com/PinedaTec-EU/LeonardoMD/issues/92): explicit-IP TLS listener, pinned/anchored client, bounded framing/streaming, durable consent authority and authorized snapshot routes. Twenty-two focused regressions pass, including real loopback pairing/approval/unsaved snapshot/revocation and certificate mismatch. Full macOS suite and iOS compilation passed before final logging-only adjustment. Manual comparison identity binding tracked in [#97](https://github.com/PinedaTec-EU/LeonardoMD/issues/97); streaming delegate correction in [#98](https://github.com/PinedaTec-EU/LeonardoMD/issues/98). Native service/enrollment and Git integration remain pending.

2026-10-09 — #92 / PR #93: added desktop default-off service preferences, explicit project/device consent UI and persistent TLS identity provisioning. Focused desktop identity/lifecycle tests (3) and QR boundary tests (2) pass. Native pairing acceptance and Git transport/reconciliation remain unfinished; this checkpoint is not feature completion.

2026-10-09 — #92 / PR #93: added typed pinned enrollment client and iOS pasted-QR pairing/manual refresh integration with device-only credentials and persisted connection ownership. Real TLS consent/download/revocation regression passes; iOS Simulator target compiles. Camera/manual-address pairing, interval refresh, native UI acceptance and Git remain pending.

2026-10-09 — #92 / PR #93: added native VisionKit QR scanner, on-demand camera permission and cancellable unavailable fallback. Simulator UI test passes with inspected screenshot; physical scanning remains unverified. Reproduced and registered [#99](https://github.com/PinedaTec-EU/LeonardoMD/issues/99), then fixed offline encoded-baseline bounds; nine corpus tests pass, including restart and integer-overflow regressions.

2026-10-09 — #92 / PR #93: implemented private-IP/port manual enrollment. Certificate discovery cancels before HTTP and leaves authentication to pinned cross-code desktop consent. Five desktop TLS/enrollment tests and two native Simulator pairing UI tests pass. Full product pairing/revocation and Git remain pending.

2026-10-09 — #92 / PR #93: localized desktop mobile-service consent/preferences in English and Spanish. Nine localization checks pass with inspected native disabled-panel captures; seven configuration-store tests pass including default-off migration and stale-window consent preservation. No real user configuration or packaged single-instance app was used.

2026-10-09 — #92 / PR #93: ported the shared native WebKit Markdown renderer to iOS and added immutable corpus-memory image delivery with remote-image blocking. Twelve renderer tests, a real WebKit asset-removal test and an inspected native iOS heading/table/image/source-toggle fixture test pass. Mobile hyperlinks and complete enrollment/revocation acceptance remain pending; mobile Git is still unimplemented.

2026-10-09 — #92 / PR #93: introduced native `LeonardoGit` bounded pkt-line/capability foundation. Four tests pass against malformed framing and real upload-pack advertisements/metadata transfer; a clean receiver proves no blobs were transferred from a document + 16 MiB code fixture. iOS builds the module. No complete Git transport, folder import or publication is claimed.

2026-10-09 — #92 / PR #93: added native Git-v2 branch/symbolic/unborn reference discovery and shared negotiated object-ID validation. Six wire tests pass against real SHA-1/SHA-256 repositories and ref-format validation; duplicate/injected replies and unexpected categories are rejected/filtered. No folder import or complete mobile Git synchronization is claimed.

2026-10-09 — #92 / PR #93: added bounded Git fetch envelope/sideband decoding with ordered sections, SHA-1/SHA-256 pack checksum validation and stateless response-end support. Eight Git tests pass against real and corrupted replies; iOS compilation passes. Compressed-object/delta decoding and working Git synchronization remain unfinished.

2026-10-09 — #92/PR #93: combined delta181 validates 331 XCTest cases and twelve renderer tests. Actual HTTPS wakeup receipt now awaits atomic persistence and retries after recovered storage; review notices survive failed project navigation. Direct-to-Git notification mappings are removed on revocation/scope changes. Shared NativeViewCaptureSupport resets post-layout geometry, eliminating repeated partial bitmap artifacts; inspected native review labels are complete in Spanish at960points. Delivery gates remain current-head CI and strict judgment.

2026-10-09 — #92/PR #93: delta184 passes 337 XCTest cases plus twelve renderer tests, with ten opt-in native controller/capture cases separately. #116 binds reviewed branch/commit/remote through selection changes, application and durable restart retry. #117 uses fresh lstat for mutable notification mapping paths; #118 waits for the exact editor value before UI saving; #119 propagates the workspace controller into Git review. #107 rejects missing wakeup sinks and awaits shutdown persistence inside the termination barrier, including independently flushing after a failed service stop.

## 2026-10-09 — trusted ledger scope correction

PR #93 restores the base release-ledger configuration after the exact-head central policy rejected the Mobile/** expansion. The earlier checkpoint describing mobile ledger coverage is superseded: this source PR has its valid delta through shared versioned paths, but future mobile-only automatic detection requires a separately authorized policy operation. Tracked in [issue #120](https://github.com/PinedaTec-EU/LeonardoMD/issues/120). Native acceptance source hashes and captures are unchanged.

## 2026-10-09 — process-exit and native-history test checkpoint

Compile delta189 passes 338 XCTest cases (ten optional skips) and twelve renderer tests. The real Git SSH fixture uses a termination handler installed before process launch, with balanced completion branches and PID/live-state diagnostics, rather than waitUntilExit. The real child cancellation regression and scoped fetch/push pass. The [#95](https://github.com/PinedaTec-EU/LeonardoMD/issues/95) recents test now waits for observable AppKit history transitions. [#121](https://github.com/PinedaTec-EU/LeonardoMD/issues/121) remains open because its original intermittent CI stall has not been conclusively attributed. No production/mobile source changed in this test refinement.

## 2026-10-09 — live mobile document deletion checkpoint

[Issue #122](https://github.com/PinedaTec-EU/LeonardoMD/issues/122) separates editor updates from explicit creation. The view and editing lease use the live scoped corpus; save rechecks Git mode, scope and path presence at the mutation boundary. Native SSH acceptance keeps a document open while integration deletes it, verifies unavailable state and disabled Edit, then verifies a second publication preserves deletion. Compile delta190 passes 338 XCTest cases (ten optional skips) and twelve renderer tests. Signed iOS build and final Git UI/server acceptance pass (121.599s/139.294s). Final direct UI/server acceptance also passes (53.320s/53.364s), with independently absent revoked corpus/grant. Captures show removed/revoked documents with synchronization ready, Edit disabled and no masking alert. Both provenance manifests match all 185 current source hashes. Final-head hosted CI and fresh strict judgment remain delivery gates.

## 2026-10-12 — explicit release progression

Owner clarification for [#123](https://github.com/PinedaTec-EU/LeonardoMD/issues/123), PR #124: normal publication requires accepted PR, hosted validated beta, then stable from that functional source with a new higher build. A repository-local release skill records candidate-specific explicit beta exceptions without waiving CI/review, trust or distribution validation. The shared merge policy remains unchanged; no current publication/merge exception is authorized.

## 2026-10-12 — published channel-selector beta

[Beta 0.1.348](https://github.com/PinedaTec-EU/LeonardoMD/releases/tag/v0.1.348) from materialized source `319e193` is Developer ID signed/notarized/stapled and publicly Ed25519-verified. The combined beta feed is reachable. Real Sparkle update from a controlled signed/notarized v0.1.337 starting copy installed and relaunched 0.1.348; Preferences channel selection and stable waiting/beta no-update pass. The owner authorized normal app closure; `/Applications` installation is preserved. [#15 hosted evidence](https://github.com/PinedaTec-EU/LeonardoMD/issues/15#issuecomment-6124736089) records limits. PR #127 prepares a release-only promotion input and one successful packaging build delta within existing scripts scope, without app/dependency changes or a resolved-version edit. Stable publication remains pending.

## 2026-10-14 — table width comments

[#130](https://github.com/PinedaTec-EU/LeonardoMD/issues/130), proposed in
[PR #131](https://github.com/PinedaTec-EU/LeonardoMD/pull/131): preceding
`leonardo:table` comments configure validated `ch`/`auto` columns while keeping
standard GFM syntax. Normal tables preserve words; both paths scroll within
the preview. Native WebKit width, scope, invalid-input, update, dark/light and
narrow-window checks pass; full Swift validation passes. See [table layout](table-layout.md).
Integration and publication are separate gates.

## 2026-10-15 — Markdown default application choice

[#133](https://github.com/PinedaTec-EU/LeonardoMD/issues/133), proposed in
[PR #134](https://github.com/PinedaTec-EU/LeonardoMD/pull/134): the primary
process offers a Markdown-only default association after initial Finder opens.
`MarkdownAssociations` owns once-per-process policy and Mac-global suppression;
`WorkspaceMarkdownAssociationDriver` isolates Launch Services and rejects
unregistered Markdown instead of falling back to plain text. General preferences
shows status and exposes manual change/re-enable even in project scope.
QA identities and non-app test executables cannot modify associations.
Native visual tests use a fake driver and isolated preferences; they do not prove
a new packaged process or actual system-consent interaction.
Local cleanup of 33 old registrations is recorded in
[#135](https://github.com/PinedaTec-EU/LeonardoMD/issues/135); files and the
running installed app were preserved. Rediscovery can register old copies again.

- [#137](https://github.com/PinedaTec-EU/LeonardoMD/issues/137): typed favorites live in global preferences independently of recents. Membership merges preserve independent window changes; `SessionFavorites` shares actions between native `FavoritesMenu` and the scrollable `WelcomeView` / `SavedItemsView`. See [behavior and validation](../doc/validation/favorites/README.md).

## 2026-10-18 — Compilation count adapter

The shared compilation-count skill and `.skills/compilation-count.json` select
command eligibility and the existing counter/recorder. Historical allocations
and delivery-only identifiers are preserved. Tracking: [#163](https://github.com/PinedaTec-EU/LeonardoMD/issues/163).

- 2026-10-19: Open Leonardo MDLF/MDLR/MDLZ implementation and agent plugins started under [#167](https://github.com/PinedaTec-EU/LeonardoMD/issues/167), [PR #168](https://github.com/PinedaTec-EU/LeonardoMD/pull/168). Contract, native integration, transport and validation are tracked in [format context](leonardo-format.md).
## 2026-10-19 — Preferences scope containment

General and Extensions now own their Global / This project header inside the tab content, keeping the window header and navigation stationary. General puts palette/paper (and project-only Git) first, with language, non-project viewing settings and Markdown associations in separate Mac-wide sections. Storage behavior and themes are unchanged. The owner selected Product Design mockup 2; misleading OS-wide language copy in that generated target is corrected in the implementation. Tracking: [#173](https://github.com/PinedaTec-EU/LeonardoMD/issues/173). Owner-authorized fresh packaged startup and native five-tab/scope/localization QA now pass; source/global/project persistence and extension inheritance were exercised on a synthetic project. Full local suite: 392 cases, 15 optional skips, zero failures. Selected-target and navigation comparisons are in `design-qa.md`; CI/review/integration state remains on the issue/PR.

- #185: The tab bar gear beside New tab opens the active session’s existing preferences sheet; it shares the compact button style and closing guard. Tracking: https://github.com/PinedaTec-EU/LeonardoMD/issues/185.

- 2026-10-20: README now leads with signed/notarized macOS downloads and product usage; detailed usage, table syntax and contributor diagnostics/QA move to `doc/user-guide.md`, `doc/table-widths.md` and `doc/development.md`. Keep current package versions in GitHub Releases rather than historical baseline text. [#218](https://github.com/PinedaTec-EU/LeonardoMD/issues/218).

- 2026-10-20: [#223](https://github.com/PinedaTec-EU/LeonardoMD/issues/223) separates dynamic latest-stable discovery from beta-only forms, records owner-confirmed update installation with #202 termination limits, and standardizes recent release notes in English with separate publication evidence.

- 2026-10-21: [#263](https://github.com/PinedaTec-EU/LeonardoMD/issues/263) adds opt-in explicit macOS processes, principal Finder routing/re-election, process-lifetime hierarchical path ownership, shared-service guards and cross-process settings merges. Reuse ProcessFileLock.canonicalURL for newly created paths under aliased ancestors. [Validation](../doc/validation/multiple-instances/README.md).

- 2026-10-23 — [#202](https://github.com/PinedaTec-EU/LeonardoMD/issues/202): coordinate normal termination of all app instances before
  Sparkle installation, retain document/Git safety checks and exclude new
  launches during coordination. Selectively identify Preferences sheets rather
  than ending arbitrary modal decisions. Hosted update/relaunch remains pending.

## 2026-10-29 — Optional document engines

Added opt-in Vega-Lite charts, Citation.js APA references and Markdown extras
(footnotes/callouts), with global/project preferences, lazy local engine loading,
PDF readiness and a shared preference-merge path. Dependency manifests retain
source/license provenance, including bundled citeproc CPAL source. See
[#277](https://github.com/PinedaTec-EU/LeonardoMD/issues/277) and
[extension contract](document-extensions.md).

- Evidence compilation validation ([#282](https://github.com/PinedaTec-EU/LeonardoMD/issues/282)): canonical author declarations are generated from committed HEAD and compared with the PR ledger on PR/comment events; trusted default-branch automation reads candidate data only. See `scripts/evidence_compilation.py` and `doc/release-version-ledger.md`.

- 2026-10-30: Association setup now checks/configures Markdown plus MDLF, MDLR and MDLZ with exact UTI validation and no parent-type fallback. The prompt and General preferences describe all five extensions. Native Finder acceptance remains separate from automated coverage. Tracking: [#293](https://github.com/PinedaTec-EU/LeonardoMD/issues/293).

- Native acceptance for [#293](https://github.com/PinedaTec-EU/LeonardoMD/issues/293) reproduced Finder rejecting MDLZ: `public.archive` alone is a functional UTI without `public.data` conformance. MDLZ now inherits `public.zip-archive` and `public.content`; the declaration regression checks physical file and content conformance for every supported extension.

- 2026-10-30: Remove workspace grouping UI/session lifecycle and add project-context new-tab navigation; legacy stored metadata and package/sync work directories remain intact. [#305](https://github.com/PinedaTec-EU/LeonardoMD/issues/305).

- 2026-11-03 — [#314](https://github.com/PinedaTec-EU/LeonardoMD/issues/314): explorer selection is independent of automatic following, compares display-file identity (original MDLZ for packages), and uses system selection colors. Leonardo filename tint adapts to light/dark appearance. Guide revision 6 documents the distinction.

- 2026-11-05: Corrected sync helper lifecycle diagnostics and listener health recovery in PR #320, tracking [#331](https://github.com/PinedaTec-EU/LeonardoMD/issues/331) and [#332](https://github.com/PinedaTec-EU/LeonardoMD/issues/332). Full suite: 624 XCTest (34 optional skips), 28 Swift Testing cases; focused real TLS and lifecycle regressions pass.

- 2026-11-05: Combined help integration for PR #320 preserves #330, advances main help to v10, and resolves [#333](https://github.com/PinedaTec-EU/LeonardoMD/issues/333) without changing renderer limits or original captures. Full suite: 625 XCTest (34 optional skips), 28 Swift Testing; 56 script cases (7 skips) and all five native guide tests pass. Four successful review compilations were reconciled into the PR ledger rather than discarded.

- 2026-11-05: [#337](https://github.com/PinedaTec-EU/LeonardoMD/issues/337) reorganizes Synchronization by sharing/connecting roles with one common service control; updates bilingual help and captures. PR integration, beta publication and acceptance remain tracked on the issue.
- 2026-11-05: [#202](https://github.com/PinedaTec-EU/LeonardoMD/issues/202), [PR #336](https://github.com/PinedaTec-EU/LeonardoMD/pull/336): Preferences is dismissed before initial and retry Sparkle termination. Final signed/notarized local backport trials update 797→826 and reopen automatically, including Cancel→Save→retry with retained text; owner application unchanged. See [native acceptance](../doc/validation/update-preferences/README.md). Current-head CI and independent judgment remain required; no integration or release claimed.

- 2026-11-05: [#340](https://github.com/PinedaTec-EU/LeonardoMD/issues/340), [PR #344](https://github.com/PinedaTec-EU/LeonardoMD/pull/344): recorded protocol foundations for targeted authenticated rubric requests, explicit capability negotiation, bounded durable retry/expiry/revocation rules and validation limits. Production enrollment remains capability-empty until [#342](https://github.com/PinedaTec-EU/LeonardoMD/issues/342) supplies request/draw/send UI and wiring; user-visible screens and TestFlight remain separate follow-ups in [#341](https://github.com/PinedaTec-EU/LeonardoMD/issues/341)–[#343](https://github.com/PinedaTec-EU/LeonardoMD/issues/343). See [protocol contract](../doc/mobile/rubric-exchange.md).

- 2026-11-05: Reconciled PR #344 compilation evidence after the staged-scope corrections: the post-`5be16ab` focused `swift test --filter 'RubricExchangeTests|HTTPSRuntimeTests.testRubricRequestAcceptAndResponseOverRealHTTPS'` completed successfully (9 exchange tests plus 1 real TLS test, zero failures), followed by one successful full `swift test` (zero failures; opt-in/native tests skipped by configuration). The two already-observed compiler-bearing invocations advance the PR entry build delta from 5 to 7; no command was rerun solely to allocate this correction.

- 2026-11-05: [#341](https://github.com/PinedaTec-EU/LeonardoMD/issues/341), [PR #349](https://github.com/PinedaTec-EU/LeonardoMD/pull/349): macOS now routes targeted rubric capture through the helper/XPC boundary, persists a stable request intent and returned response, offers explicit review/save/insert actions, and guards insertion against document identity changes. The local library carries the request UUID for idempotent retry. The Mac UI intentionally filters to persisted `rubricExchangeV1` peers; current mobile enrollment remains capability-empty until #342. Focused `RubricCaptureTests` covers restart persistence, library deduplication, and delayed lifecycle reply monotonicity. Native visual captures and full packaged help validation remain delivery gates.

- 2026-11-05: [#341](https://github.com/PinedaTec-EU/LeonardoMD/issues/341) delivery evidence completed: bilingual Guide v14 packages pass deterministic packaging and native `BundledUserGuideTests` (5 tests), while `RubricGuideCaptureTests` records production-component request-pending and response-review/save states in English and Spanish under `doc/validation/rubric-capture-341/`. Captures are synthetic native views; no physical iOS or TestFlight acceptance is claimed. The companion remains capability-empty until [#342](https://github.com/PinedaTec-EU/LeonardoMD/issues/342).
- 2026-11-05: [#350](https://github.com/PinedaTec-EU/LeonardoMD/issues/350) recovery correction: the Mac persists a stable rubric intent before the helper create call, keeps it visible when create and status replies are unavailable, and retries the same UUID without changing the original source digest. The authority accepts an identical stable-ID create retry idempotently; focused capture/exchange tests pass at recorded deltas 17–18 and the full current suite passes at delta 20. Guide v14 preserves the synchronized role pages from #337 and adds the same-UUID retry explanation.
- 2026-11-05: Refreshed #341 request/review evidence from final source `6f27d2b66d22da0cc6006317b3039e7a11a1d726`: four synthetic native captures now use the full 760-point editor view in both locales, with metadata fingerprints and source mapping; delta 21 capture test passed. No physical iOS or TestFlight claim is made.
- 2026-11-05: [#350](https://github.com/PinedaTec-EU/LeonardoMD/issues/350) clock correction: #341's capture store and controller now receive one `@Sendable` clock. Record constructors require explicit timestamps; fixed-time tests cover 30-day retention, save ordering, clock rollback and terminal-state monotonicity. Focused `RubricCaptureTests` passes at delta 22.
- 2026-11-05: [#350](https://github.com/PinedaTec-EU/LeonardoMD/issues/350) lifecycle correction: all persisted terminal outcomes now absorb delayed lifecycle replies, while `savedLibraryEntryID` is merged independently of same-state timestamp arbitration. The focused 7×7 transition matrix plus completed-after-cancel and backward-clock save/reopen regressions pass at delta 24.
- 2026-11-05: Refreshed #341 request/review evidence from final source `508c397f211585c7836d91ac932ffed71269dd59`: four synthetic native captures remain full-height 760-point views in English and Spanish, with current metadata fingerprints; the final full suite passes at delta 25. No physical iOS or TestFlight claim is made.
- 2026-11-05: [#350](https://github.com/PinedaTec-EU/LeonardoMD/issues/350) bounded-acknowledgement correction: cancellation intent is persisted separately from a remote `notFound` tombstone; a late create is compensating-cancelled before review/save, pending cancellation survives reopen, and late completed replies cannot reanimate it. Fifteen focused capture tests pass at delta 32; full `swift test` passes at delta 33 with real TLS coverage. Final native request/review evidence maps to `17cd16d4e0d8a971f34832814aef68b6257dc84f`.
- 2026-11-05: [#350](https://github.com/PinedaTec-EU/LeonardoMD/issues/350) final recovery-selection correction: an unsaved response now outranks a newer cancellation marker for the same document, while a cancellation marker remains visible after reopen and cannot be saved or reanimated. Focused `RubricCaptureTests` passes at delta 34 and final full `swift test` passes at delta 35; evidence maps to `a6d086b0941f645f5f6343a08d048b1fed7cc903`.

- 2026-11-06: [#342](https://github.com/PinedaTec-EU/LeonardoMD/issues/342), draft [PR #352](https://github.com/PinedaTec-EU/LeonardoMD/pull/352): Little Leonardo now advertises the optional capture capability only with a complete handler, refreshes it for already-linked mobile devices without changing grants/kind/credential/cache, and keeps legacy server capability semantics. The iOS request card accepts/rejects explicitly, draws with finger/Pencil, supports undo/clear/preview, restores unsent label/drawing after restart, freezes a 24 KiB response before Send and retries exact bytes without state regression. Signed iPhone18Pro/iOS27.0 Simulator UI and owned Mac pinned-HTTPS fixture pass the end-to-end response flow; evidence is capture-only and makes no physical/TestFlight claim. Bilingual Guide v15 preserves #337 role pages and adds the response-boundary instructions.
- 2026-11-06: [#342](https://github.com/PinedaTec-EU/LeonardoMD/issues/342), draft [PR #352](https://github.com/PinedaTec-EU/LeonardoMD/pull/352), corrective native evidence at source `44fe550681fa79f10b40a999f49c1a193d0a2184`: the owned iPhone18Pro/iOS27.0 Simulator lost-ack run keeps request polling and replay POSTs gated through termination/relaunch, then reconciles the same request ID; the granted-reader run blocks an accepted unsent drawing after foreground revocation, purges the exact direct cache and preserves unrelated/legacy offline corpora. The three raw drawing/preview/sent exports are hash-mapped in `doc/validation/little-leonardo/ios-rubric-capture-es.json`; full host validation passes 677 XCTest (35 expected skips) plus 70 Swift Testing cases, Guide v15 packaging passes, and no physical/TestFlight/production-network claim is made.
- 2026-11-06: [#359](https://github.com/PinedaTec-EU/LeonardoMD/issues/359) and [#360](https://github.com/PinedaTec-EU/LeonardoMD/issues/360) harden the iOS channel with ordered draft writes, per-connection capture generations, transactional connection snapshots, checked credential retirement and restart reconstruction of pending revocation cleanup. Cache mutations protect current owners during delayed responses, reconnect and retry. [#361](https://github.com/PinedaTec-EU/LeonardoMD/issues/361) fixes blocked terminal retention and atomic capacity rollover; all 10 focused draft-store tests pass at source `164817c`. Native storage-failure/reconnect evidence is being refreshed in [PR #352](https://github.com/PinedaTec-EU/LeonardoMD/pull/352); integration, physical device and TestFlight remain pending. Earlier native checkpoints above are historical.

- 2026-11-07 — [#380](https://github.com/PinedaTec-EU/LeonardoMD/issues/380), [PR #382](https://github.com/PinedaTec-EU/LeonardoMD/pull/382): completed actual packaged Guide23 Help EN/ES in PID15291, producer0055c164, with live examples, Math on/off and practice save/close/reopen. Working copies match bundles; original settings/practices restored, normal quit. Evidence: [manifest](../doc/validation/little-leonardo/https-diagnostic-evidence-20261107-v23.json). Physical large-image cause and new TestFlight delivery remain pending.

- 2026-11-10: [#407](https://github.com/PinedaTec-EU/LeonardoMD/issues/407), [PR #408](https://github.com/PinedaTec-EU/LeonardoMD/pull/408): main on-demand conflicts resolved; ordinary Demo and swipe-plus-button project deletion validated, including received-project deletion after refresh. Guide v36 accepted through actual Help in both locales in fresh authorized QA PID 56776; original practices/settings restored and principal retained. Evidence: `doc/validation/mobile-project-lifecycle/native-v36/instance.json`. Final review/merge delegated to the coordinated icon chat.
- 2026-11-12: [#421](https://github.com/PinedaTec-EU/LeonardoMD/issues/421), [PR #428](https://github.com/PinedaTec-EU/LeonardoMD/pull/428): fixed three deterministic helper-health/lifecycle races found during strict review. Stale automatic teardown now yields to newer consent, cancelled peer health failures remain recoverable, and compatible startup readiness restores action authorization. The controller suite passes 123 tests with one optional capture skipped; full `swift test` passes. Build delta is 159. v34 native component captures now bind to corrected source `a37a1fd4e6a08f7b11fe3b006516b9d0d2c0517e`; checking and online screenshots are byte-identical, confirming the indicator and layout stay unchanged during health checks. Packaged first-window/Help and hosted beta install/update/relaunch remain pending.
- 2026-11-12: [#421](https://github.com/PinedaTec-EU/LeonardoMD/issues/421), [PR #428](https://github.com/PinedaTec-EU/LeonardoMD/pull/428): reconciled the next strict review by preserving a failed-stop diagnostic through denied peer preflight, keeping the last confirmed presentation through internal startup/renewal checks, and showing the failure dot only for confirmed failure states. The controller suite passes 123 tests (one opt-in capture skipped); the full suite passes 502 XCTest, 44 Swift Testing and 28 package cases (35 opt-in skips). Build delta is 166. Ten current-source v35 status captures, contexts and hash-bound metadata map to code commit `f456c49671e1bed27c367010816355f866413580`; they show identical green checking/online/renewal states, identical red shutdown/preflight states, red retained through health retry, and green after recovery. Guide v59 already matches the behavior. Fresh packaged QA PID 80363 reached its first window and opened the English guide through Help; the Spanish guide, example/math fallback and practice smoke remain pending. A separate additional instance PID 7736 for the same candidate did not produce a usable full-size window; no crash was observed. Hosted beta install/update/relaunch remains pending.
- 2026-11-12: [#421](https://github.com/PinedaTec-EU/LeonardoMD/issues/421), [PR #428](https://github.com/PinedaTec-EU/LeonardoMD/pull/428): after successful helper recovery, the controller now clears a displayed invitation only when the refreshed registry has invalidated its secret or expiry; transient retries continue to retain the confirmed QR. Added controller and registry regressions for same-endpoint service restart, serialization and expiry. Focused `SyncHelperControllerTests` passes 126 cases (one opt-in capture skipped), full `swift test --disable-automatic-resolution` passes, and the recorded build delta is 175. The disposable packaged English practice form was filled with synthetic data, saved, closed and reopened with values intact. Hosted beta install/update/relaunch remains pending.
- 2026-11-12: Strict review of [PR #430](https://github.com/PinedaTec-EU/LeonardoMD/pull/430) found that Little Leonardo offered **Add** for ignored projects and neither client reopened a same-UUID grant after scope/selection changed. Registered [#432](https://github.com/PinedaTec-EU/LeonardoMD/issues/432) as a blocker to #429. The correction removes the ignored-row acceptance path, compares authorization scope/selection on refresh, persists the macOS descriptor baseline with backwards-compatible decoding, and adds regression coverage. Focused review tests and full `swift test` pass; generic iOS Release and Debug test-target builds pass. Exact-head simulator UI evidence, strict review of the corrected head, integration and TestFlight remain pending.
- 2026-11-12: The strict independent judge of [PR #430](https://github.com/PinedaTec-EU/LeonardoMD/pull/430) found [#436](https://github.com/PinedaTec-EU/LeonardoMD/issues/436): after an offline restart, the persisted Mac cache was not projected into the accepted-project list. The in-progress correction restores only locally accepted projects still tied to a non-revoked connection and persisted grant, adds a real pinned-HTTPS restart regression, and updates bilingual Help to Guide v64. Exact-head validation and a new independent verdict are pending.
- 2026-11-12: [#39](https://github.com/PinedaTec-EU/LeonardoMD/issues/39) / [#434](https://github.com/PinedaTec-EU/LeonardoMD/issues/434) add literal and regular-expression Find over the active document or all tabs in the current window. The editor uses temporary range highlights and activates/selects matches without changing document source. Bilingual Help advances to Guide v62; PR #40 also updates the Guide package test to follow the generated revision, fixing stale expectation [#431](https://github.com/PinedaTec-EU/LeonardoMD/issues/431). Native search and packaged Help acceptance are recorded in `doc/validation/in-editor-search/`.
- 2026-11-12: [#421](https://github.com/PinedaTec-EU/LeonardoMD/issues/421), [PR #428](https://github.com/PinedaTec-EU/LeonardoMD/pull/428) reconciled with current `main`: retained the search chapter and bilingual help updates, combined them with the sync-status/recovery guidance, and regenerated bundled Guide v63 EN/ES. Deterministic guide packaging tests pass (3); fresh packaged first-window and complete bilingual Help smoke remain pending.
- 2026-11-12: The reconciled #428 source builds as a packaged macOS QA app; its recorded PR build delta is 188. `launch.sh --qa` completed packaging but the existing product-wide QA owner (PID 5694, another temp QA bundle) prevented proof of a fresh candidate process; no process was terminated and first-window/Help acceptance remains pending.
- 2026-11-12: Exact reconciled #428 validation via `swift test --disable-automatic-resolution` passes 507 XCTest (35 optional skips), 44 Swift Testing tests and 28 package tests with zero failures. The successful compiler invocation is recorded as build delta 189; the fresh packaged Help acceptance remains pending.
- 2026-11-12: Regenerated exact-source v43 native sync-status captures after the main merge. `SyncHelperControllerTests/testStatusIndicatorStatesDuringHealthCheck` passes; both states share hash `3d3505854df2f47ae898a58f1ed03d83ce21a8e78728366d1718f3a8609e480f`, with source `2c59e4af16b2d96a3fed58c692a0faba1bbe3110`; recorded build delta is 190. Fresh packaged first-window and bilingual Help acceptance remain pending.
- 2026-11-12: [#380](https://github.com/PinedaTec-EU/LeonardoMD/issues/380), [PR #435](https://github.com/PinedaTec-EU/LeonardoMD/pull/435): Little Leonardo adds concise localized error alerts with one opaque LL reference and one Aceptar action; Ver log opens recent bounded local diagnostics and does not auto-share them. The physical large-image transport acceptance remains pending.
- 2026-11-13: Follow-up for [#421](https://github.com/PinedaTec-EU/LeonardoMD/issues/421) / [PR #428](https://github.com/PinedaTec-EU/LeonardoMD/pull/428): Preferences refreshes linked devices on entry/reentry and on demand, without a two-second poll. Alert acknowledgement is separate from clearing an action error, so one dismissal consumes one diagnostic. The focused sync controller suite passes (134 cases, 1 opt-in skip), the complete Swift suite passes (886 XCTest, 26 opt-in skips; 72 Swift Testing), and Guide v68 package tests pass (3). Exact-source v46 captures show unchanged green while checking, green when online, and one red diagnostic; source `4264d8fb7ee1c1f176ae0f734a28d14637b8a701`, build delta 216. Fresh packaged Guide v68 smoke, exact-head CI and independent review remain delivery gates.
- 2026-11-13: Strict review of PR #369 caught that revoked devices and removed project grants shared one user-facing recovery message. `DesktopPeerLibrary` now keeps revoked-device status as `SyncError.revoked` while project-grant loss remains `unauthorizedProject`; both locales explain the appropriate recovery, with regressions for cleanup and separation. Help advances to Guide v75 after v74 was found in use by a concurrent QA instance.
- 2026-11-13: Follow-up for [#378](https://github.com/PinedaTec-EU/LeonardoMD/issues/378) / [PR #446](https://github.com/PinedaTec-EU/LeonardoMD/pull/446): re-identified the already-correct bilingual synchronization guidance as Guide v72 so a saved v68 personal copy cannot mask the candidate, while preserving all saved guide and practice copies. Generated package hashes are EN `8a802b232217aa2ba5b649e5615a96b51dcd9ab10afe32a46bc29b47de2bf5b6` and ES `df03777e3775a31d84de70ae6a7dc6a67f5237c77fef9dbe02483250e897854e`; the stale “Comprobando…” text is absent. Package tests pass (3), full `swift test --disable-automatic-resolution` passes with compilation build delta 1, and `git diff --check` passes. This is candidate-specific mitigation; fresh packaged Help acceptance against these exact hashes, exact-head CI/strict review, and hosted beta install/update/relaunch remain pending.
- 2026-11-13: [#378](https://github.com/PinedaTec-EU/LeonardoMD/issues/378), [PR #446](https://github.com/PinedaTec-EU/LeonardoMD/pull/446): completed packaged Guide v72 acceptance in a fresh additional LeonardoMD process (PID 55851, build 1587, source `d14e272cdabe01a63d24050f70b97a8507fa9579`). Both locale-specific guides opened through Help and their personal-copy hashes match the bundled resources. Live WKWebView inspection covered local images, Mermaid, charts, tables, display/inline math, underbraces, cancellation, the tagged equation (1), and literal code; Math on rendered the equations and Math off retained source notation. The Spanish practice form saved, closed and reopened with synthetic values, then its pre-existing personal file was restored byte-for-byte (SHA-256 `dcaef10188834457094ecbafa8ff3ceb1996b6188d79ca02869821c9082321c7`). Language and Math preferences were restored. Detailed observations: `doc/validation/user-guide/native/guide-v72-20261113.json`. Exact-head CI/review, beta publication and hosted beta install/update/relaunch remain pending.
- 2026-11-13: [#378](https://github.com/PinedaTec-EU/LeonardoMD/issues/378), [PR #446](https://github.com/PinedaTec-EU/LeonardoMD/pull/446): after finding different saved Guide v73 EN/ES copies, advanced the candidate to Guide v74 without overwriting v73. Fresh packaged QA process PID 85491 (source `c0a88a412e0f68d3f8c82dac7a4a5847c86867e8`, app build 1596) opened both v74 locales through Help; personal-copy hashes match the bundled resources exactly (EN `6325dbc98dca934c0e79494f52ce727c084d0d8ec2875fa97bf65ffad372fd1d`, ES `f4222112aa3f56d594799a7aa296dea0c1a2c9e31159dc0d98b7aff4d6b5e839`). Live WKWebView inspection covered images, Mermaid, chart, tables, inline/display math, one-line and multiline formulas, underbraces, the tagged equation (1), and literal code. Math on rendered equations without KaTeX errors; Math off retained literal fallback. The practice link was attempted in this instance but a native alert said another LeonardoMD instance was using the form. After closing only the authorized practice tab in that QA instance, retry still failed; no form was edited. The current form hash is `dcaef10188834457094ecbafa8ff3ceb1996b6188d79ca02869821c9082321c7`, matching the previously restored copy. Interface language was restored to English and Math to on. Full report: `doc/validation/user-guide/native/guide-v74-20261113.json`. Practice round-trip, exact-head CI/strict review and hosted beta update/install/relaunch remain pending.
- 2026-11-13: Follow-up for [#378](https://github.com/PinedaTec-EU/LeonardoMD/issues/378) / [PR #446](https://github.com/PinedaTec-EU/LeonardoMD/pull/446): completed the Guide v74 Spanish practice round-trip in a fresh copy of the packaged app (PID 42191, version 0.3.1596/build 1596, bundle `eu.pinedatec.LeonardoMD.qa.v74isolated`) using a dedicated `CFFIXED_USER_HOME`. Opened both v74 locales through Help, filled the Spanish form with fictional values, saved, closed and reopened it; all values persisted and the isolated practice file hash is `d252be94ea864cd5c8289ad5476aa82d57c04d40b5c488fd1ed93c67d9baf47d`. The prior shared-support copy remained unchanged at `dcaef10188834457094ecbafa8ff3ceb1996b6188d79ca02869821c9082321c7`; no other instance or user document was modified. The earlier shared-support ownership block remains recorded as history. Exact-head CI/strict review, beta publication and hosted beta install/update/relaunch remain pending. Full report: `doc/validation/user-guide/native/guide-v74-20261113.json`.
- 2026-11-13: Reconciled [PR #369](https://github.com/PinedaTec-EU/LeonardoMD/pull/369) with current `main` in a fresh worktree while preserving its prior dirty worktrees. The combined English/Spanish sources are regenerated as Guide v76 (EN SHA-256 `5e8ae8a5ad6ffb3682e2a0c7f1789531b47efeed2b53b171878a845d3067fc4e`; ES `e65f4f77f641cf6fcff2cac9576fba70234a943eb05647f784d71e6748e5af2a`), retaining project-download diagnostics and distinct recovery for removed grants vs revoked devices. Guide package tests and the full `swift test --disable-automatic-resolution` suite pass; compilation build delta 38; `git diff --check` passes. Native v76 Help/device acceptance, exact-head CI, independent review and TestFlight delivery remain pending.
- 2026-11-13: Completed fresh packaged Guide v76 Help acceptance for [PR #369](https://github.com/PinedaTec-EU/LeonardoMD/pull/369) in an isolated macOS QA process (initial PID 62161, follow-up PID 78620, app build 1602, source `6b83c502bbe5c9b67b7ebf75ee1fb79acab98caf`). Both locale copies opened through Help and their hashes match the bundled v76 resources. Live accessibility inspection confirmed local images, Mermaid and chart output, tables, rendered English inline/display equations and tagged equation (1), plus formula-source fallback and a fenced code example remaining literal with Math disabled. The English practice form saved and reopened with synthetic values. English and Math-on preferences were restored in the disposable QA home. Package and full Swift validations pass; compilation build delta 39. Detailed evidence: `doc/validation/user-guide/native/guide-v76-20261113.json`. Exact-head CI/independent review, Little Leonardo simulator capture via required XcodeBuildMCP tools, and beta delivery remain pending.
- 2026-11-15: [#380](https://github.com/PinedaTec-EU/LeonardoMD/issues/380), [PR #435](https://github.com/PinedaTec-EU/LeonardoMD/pull/435): bind download retry diagnostics to their attempt, route invalid scanned QR failures through the same reference/log flow, and document it in bilingual Guide v77 while preserving personal v76 copies. Local focused and full Swift checks pass; current-head CI and packaged Guide v77 Help/practice acceptance remain pending. Physical transfer remains unresolved; scanner finding tracked by [#451](https://github.com/PinedaTec-EU/LeonardoMD/issues/451).
- 2026-11-16: PR #435's current product-code source is `bba7eef9eb277ba2e799a449eb5d4ff3ff9e5f05` and its observed candidate head is `3b36f8ed7355af9caf1ac5331c8538d502373bef`; it bundles Guide v86 EN/ES. Current-head CI is green, and exact-source English plus Spanish Little Leonardo simulator flows now pass with bilingual original captures and reference-to-log evidence in `doc/validation/little-leonardo/error-log-20261116/current-head-bba7eef9eb277ba2e799a449eb5d4ff3ff9e5f05/`. The successful Spanish fixture test is recorded as build delta 72. Fresh packaged Guide v86 Help/practice acceptance and a fresh strict review remain delivery gates; the v77 run above is historical. The owner's physical large-image transfer remains unresolved under #380.
- 2026-11-16: PR #435 product-code source `49052f4d4bb2b1bdaabf3bd023e01a185976445e` localizes project offline-retention guidance in English and Spanish (#459). Exact-source iPhone 17 Pro / iOS 26.5 tests pass on test source `5d99fbfe4e8ba46690e3be2db0f305c2dfd5176a`; its Mac fixture host is configurable and shared through `ready.json` (#460), and the successful simulator build delta is 114. Original screenshots, attachment IDs, XCUITest summaries, fixture audits and simulator teardown are in `doc/validation/little-leonardo/error-log-20261116/current-code-5d99fbfe4e8ba46690e3be2db0f305c2dfd5176a/`. Guide v86 Help acceptance remains in the separate packaged macOS record; PR CI, fresh strict review, merge and TestFlight are pending. The host-count translation remains #457; physical large-image transport remains open under #380.

# 2026-11-16: PR #435 / issue #458

Corrected mobile rubric failure copy so explicit HTTP rejections (including
HTTP 413 mapped to `invalidPayload`) say the saved drawing is available for
manual retry, while transport loss without acknowledgement retains the
pending/reconciliation message. The same explicit-rejection classifier drives
the durable manual-retry marker. Added bilingual 413 copy assertions and
clarified both user-guide chapters; Guide revision advanced to v88 to preserve
existing saved copies and practice answers.

The English terminal-retry UI flow passed 1/1 on the erased task-owned iPhone
17 Pro simulator E0777566-9261-4AF7-ACEA-7AA19704B3ED (iOS 26.5, Xcode 27.1).
The Mac fixture passed with response statuses `[503, 503, 413, 409]`, one stable
request ID, and a `pendingSend` draft whose retry marker and frozen response
were preserved. XCTest closed the app and XcodeBuildMCP shut down the simulator;
the pre-existing E204 simulator, LeonardoMD process and Device Hub were left
untouched. Three screenshots were exported from the passing xcresult.

The earlier English failure was a simulator/test-harness setup issue. The
reused simulator contained a saved connection to port 47010 while the current
fixture listened on 46996, so startup queried the stale endpoint. The host
fixture also lacked the simulator and app bundle environment needed to locate
the mobile container and ended with `invalidPath`. A clean simulator and the
`LEONARDO_MOBILE_RUBRIC_QA_SIMULATOR` / `LEONARDO_MOBILE_RUBRIC_QA_APP_ID`
environment resolved both; the product flow then passed without code changes
for this diagnostic.

The named #195 conflict-copy test passed in 0.499 s and the #279 authorization
identity-save test passed in 0.093 s when run in isolation. Neither historical
intermittent failure reproduced, so their existing fixes remain and no new code
change was made for them. The passing result bundle and three screenshot
attachments are recorded in
`doc/validation/little-leonardo/rubric-explicit-rejection-20261116/current-code-5e751df2/`.
Reviewing those captures also found that the en_US test run still presents
Spanish rubric titles, labels, instructions and controls alongside English
failure copy. Registered this separate P2 localization defect as #462 and
recorded the mixed-language screenshot in its issue evidence; it is outside
the retry behavior accepted for #458.
Packaged macOS Guide v88 Help/practice acceptance remains pending for Beta.

PR #369 authorization recovery follow-up (17 Nov 2026): a separate durable
project barrier now protects editable-copy listing/opening when authenticated
STATUS changes project grants but connection metadata cannot be saved. Project
pending/removed/narrowed states preserve the local working directory and open
editor, block remote copy operations, and discard any stale queued proposal;
device-wide revocation retains its existing full-copy cleanup. Same-scope
reauthorization restores the retained copy, while a narrower scope keeps an
older broader copy hidden. EN/ES Guide v91 documents this recovery. Exact-head
CI, current-source dialog captures, packaged Help acceptance and fresh strict
review remain required before integration.

Little Leonardo host identity follow-up (#445, 17 Nov 2026): paired Macs use a
user-editable local display name while retaining hostname/IP as connection
detail; the empty local-project section stays hidden because mobile projects
are received from linked Macs and cannot be created in the app. Host → project
→ file expansion and offline cache controls remain. The exact-source Spanish
library capture verifies the alias, singular count and hidden local section;
fresh packaged Guide v92 Help/practice acceptance passes in both locales and is
recorded at `doc/validation/little-leonardo/packaged-help-v92-20261117-pr445.json`.
Physical TestFlight acceptance remains outstanding.

Preview recovery continuation (#447, 17 Nov 2026): after #369 and #445 reached
main, #448 was found to retain stale parent snapshots that would revert current
Little Leonardo code and evidence. The candidate is rebuilt from main with only
Preview close recovery, its tests, and bilingual Guide v93; earlier guide copies
through v92 remain preserved. Deterministic guide package tests pass. Current
head CI, exact-source alert captures and strict review are pending; Beta Help
and tab/window/app-quit acceptance remain required after integration because
local screen capture again returned `ScreenCaptureKit -3811`. See
`doc/validation/preview-sync/448/README.md`.

PR #473 visibility follow-up (18 Nov 2026): the strict review found local search
and remote “New files” notices bypassed the shared non-document preference.
Search now composes file visibility with the existing authorization filter and
refreshes on local or external preference changes; remote review notices use
the same surface policy. Both focused regressions pass. Tracking: [#472](https://github.com/PinedaTec-EU/LeonardoMD/issues/472), [#476](https://github.com/PinedaTec-EU/LeonardoMD/issues/476).

# 2026-11-19: PR #473 CI and packaged QA follow-up

The Little Leonardo workflow now resolves one available iPhone 17 Pro by
simulator ID, uses that ID for its test invocations, and boots that same device
before installing the recovery fixture. This removes the assumption that a
previous XCTest invocation leaves a simulator booted. The first exact-head
failure and correction are tracked in [#493](https://github.com/PinedaTec-EU/LeonardoMD/issues/493).

Packaged macOS preference and bilingual Help captures are recorded in
`doc/validation/non-document-files/pr473/exact-head-7d078669/README.md`. The
Mac Help CTA resolved an existing personal practice copy, which was preserved;
Mac text save/reopen remains unverified. Little Leonardo’s offline practice
save/reopen XCTest passed 1/1.

# 2026-11-22: PR #520 Mac signing integrity follow-up

Issues [#554](https://github.com/PinedaTec-EU/LeonardoMD/issues/554) and
[#555](https://github.com/PinedaTec-EU/LeonardoMD/issues/555) now have direct
macOS AppSession coverage. The first guided signing seal flushes pending
Preview edits and requires a clean authoritative saved document; dirty and
failed-save buffers cannot advance proof or sidecar state. Cold reopen after a
removed or changed header recovers only one verified trusted sealed snapshot,
checks local resources and completed proofs against the local trust registry,
keeps the original bytes untouched, and requires Save Copy before signing. An
ambiguous or unverified history remains restoration guidance with no correction
action. `AppSessionTests` (49 cases), `RubricSessionTests` (10 cases), and
`LocalizationTests` (8 cases) pass; the PR #520 compilation ledger is 110.
Packaged Help/GUI smoke acceptance is
not claimed in this source-only handoff.

PR #465 reconciliation (25 Nov 2026): the five device-local built-in
extensions, consent recommendations and Demo v2 were retained while the old
Guide-v94 resources and UI-capture XCTest were removed in favor of the current
main Guide v147 package and product tests. The source branch's simulator and
Help records remain historical; this reconciliation made no device or GUI claim.
The recorder correction for nested release-ledger deltas is retained under
[#467](https://github.com/PinedaTec-EU/LeonardoMD/issues/467), and the separate
hosted preview CI issue remains [#468](https://github.com/PinedaTec-EU/LeonardoMD/issues/468).

# 2026-11-26: PR #465 evidence and context repair

The evidence review kept the reconciled implementation at
`fd7b8b116f36e2bec360ffccecf2d0992387a3cd` (based on `origin/main`
`32efc6f211380c91944f17873993af27e406b67a`) and treated PR head
`c626cbc6f67ebe5d67422179c515c95b62a63ccd` as the documentation/evidence
head. The current iPhone 17 Simulator screenshots and the packaged macOS
English/Spanish Help smoke are linked from
`doc/validation/pr-465/current-ios-qa/README.md` and
`doc/validation/pr-465/current-macos-qa/README.md`.

Per-capture JSON sidecars record only observed route, state, viewport, image
digest and source facts. The original screenshot event timestamp was not
persisted, so each current iOS sidecar explicitly marks the capture time as
unrecorded and labels the filesystem mtime as artifact metadata, not capture
time. The #464 acceptance matrix in `doc/validation/pr-465/README.md` maps
each criterion to implementation sources, focused tests, current captures and
historical visuals; it keeps remote/on-demand, physical-device and TestFlight
acceptance separate from the bundled local Demo evidence. No new GUI run was
performed because the owner deferred repeated probes to beta/stable.

# 2026-11-26: PR #465 refreshed after #415 reached main

PR #465 was reconciled with `origin/main`
`06a93b2ab252d7439236ff92ae9c31d1acd73ff5`, retaining the #465 mobile
implementation and all prior simulator/macOS evidence while incorporating the
#415 chapter-1 Finder/icon guidance. The bilingual guide was deliberately
advanced to unused revision v156 (v155 is reserved by #497). Guide v156 hashes
are EN `3299b5faa869f34d6aa2b2aefeb0068d430b159a5d246d1355c94b4bb25cca32`
and ES `7027ef6d34f631b2d7158eb7d54a5b680073ca8f846c99a815252aec99190fea`.

The v147 iOS/macOS runtime records remain explicitly historical/equivalence
evidence for the unchanged Little Leonardo chapter; no GUI or simulator was
repeated. #415's real Finder evidence remains linked from
`doc/validation/document-icons-415/README.md`. Deterministic package tests and
focused `BundledUserGuideTests` validate both v156 packages. Any later #497
merge may require a fresh documentation-only reload if it changes the guide
body; this handoff does not wait for or merge #497.

- 2026-11-26: PR #497 was reconciled after #465. Combined Guide v158 retains
  the Little Leonardo extension chapter and documents selection and confirmed
  deletion of saved rubrics. The equivalent native rubric QA remains recorded
  on [PR #497](https://github.com/PinedaTec-EU/LeonardoMD/pull/497).

# 2026-11-26: PR #610 reconciled after #497

PR #610 was reconciled onto the #497 product changes from `031bcea28e1a82c4f65d76efe60f57e1bea83e73`; the current release-ledger descendant is
`dab6e5cf4e5ebe6f573f4f73be36e2272bed14db`. Guide v164 combines the local
Leonardo Format preview instructions with the current rubric, mobile extension,
Finder icon and table-pagination help. EN and ES package hashes are recorded in
`doc/guide/README.md`.

Deterministic guide packaging (3 tests), the 52 plugin tests, four
`BundledUserGuideTests`, and seven `SyncHelperHostTests` passed. The real
`LeonardoSyncHelper` was also exercised from a Developer ID signed QA copy in
an isolated `HOME`/`CFFIXED_USER_HOME`: `host=0.0.0.0` rejected desktop TLS
startup before credential materialization, while the bundled Python worker
published a loopback endpoint under a task-owned 0700 `Preview` leaf with a
0600 endpoint. The exact helper and worker processes exited; the task-owned
endpoint was removed, the user's real `Preview` leaf stayed absent, and no
launchd registration, host setting or credential was changed. Browser, Stop-hook
trust and installed-helper acceptance remain Beta scope.

- [#645](https://github.com/PinedaTec-EU/LeonardoMD/issues/645): Mac MDLZ open and Little Leonardo remote preview share the Leonardo opening indicator. It reveals after 150 ms, uses a static mark with system Reduce Motion, and leaves each existing open/error path in charge of completion. Guide v185 documents the indicator in both locales.
