# Leonardo and Little Leonardo transfer QA

On 29 November 2026, the two native apps from source
`c4a366895bd070e8a765c9f7f44ec5c4b96f8e6a` transferred a synthetic 16,829,075-byte Markdown file and then synchronized a second revision.
Leonardo 0.5.2520 (build 2520) and its signed helper ran on macOS 27.2.1.
Little Leonardo ran on a dedicated iPhone 17 Pro simulator with iOS 26.5.
An opaque TCP relay paced the real LAN HTTPS connection to approximately 1 MiB/s. Both apps used their regular sync paths and the simulator received access only to the synthetic project.

- [Leonardo Send](macos-send.jpg) ([capture metadata](macos-send.json)). On the first run, the observed fraction advanced from 16.4% to 64.3% to 82.9%, at about 1 MB/s. The second run shows 38.6% and 1 MB/s. The indicator cleared after completion.
- [Little Leonardo download](ios-receive.png) ([capture metadata](ios-receive.json)). The Library displayed a determinate bar and 1 MB/s. When the transfer finished, the bar disappeared and the project reported one of one files available offline.

The review images are crops of the native captures to omit existing project names and the private network address. This evidence covers Mac sending and iOS receiving. It uses a simulated iPhone and actual TLS transfer.

Help opened `Guide-v171-en.mdlz` through the packaged Mac app. Its personal copy SHA-256 matched the bundled resource. Both guide packages passed deterministic packaging tests. A separate live Spanish Help-menu check was not performed.

The task-owned macOS app (PID 12201), helper (PID 12216), iOS app (PID 10339, `eu.pinedatec.LittleLeonardo`) and simulator (D47189EA-6EDE-4066-99E0-B56BA4993025) stopped. The synthetic device was revoked and its project removed. All original sync preferences, including the three shared projects, matched their pre-test state. The installed Leonardo 0.5.2512 was restored to the original project and its installed sync helper was verified listening again (PID 21077).

## Corrective validation

The corrective product source `e5c9fbfef99fd481e3d9a5f53ef34df092600272` built for macOS and iOS. The focused suites passed for rate sampling on small responses, receipt classification, populated and pending receipts over pinned HTTPS, concurrent and interrupted HTTPS, progress teardown and idle XPC connection reuse.

[Little Leonardo slow transfer](ios-slow-small.png) ([capture metadata](ios-slow-small.json)) shows the unchanged Library bar and 4 KB/s while transferring a 12,490-byte synthetic Markdown file. The signed iOS candidate used a fresh iPhone 17 Pro simulator and the production HTTPS transport in the isolated on-demand fixture. A TLS-opaque relay applied a 4 KiB/s limit. The fixture recorded two fetches for the sample and no snapshot download. The indicator cleared and the Library showed all six files available offline after retrying the deliberately delayed fixture response.

The Mac Share capture above demonstrates the unchanged presentation on a prior candidate. The December change uses one signing-checked XPC connection for successive polls. The focused test verifies reuse and closure on task cancellation. The paired Mac visual check was not repeated for the corrective source because the workstation was locked.

The corrective Little Leonardo process (PID 33711) exited and its simulator (9B35D1E1-EFAB-49FB-A1CE-08877188FD06) shut down. The isolated fixture and relay stopped. The installed Mac app and helper remained running against their existing configuration during this round.

## Per-file progress and format icons

The signed Little Leonardo simulator candidate from `83681200` displayed the
Markdown document symbol in the production Library file rows. The
[original native capture](ios-format-icons.png) was taken on 8 December 2026 at
20:26 CET on the dedicated iPhone 17 Pro simulator
`A28CD4C4-76F8-468D-AA00-45332ABA2168`, using the cached synthetic On-demand
project. The accessibility snapshot exposed `doc.text` for both Markdown files.
The fixture source was unavailable for a live transfer. The prior transfer
captures above do not show the per-file or batch placement in this candidate.

The final signed simulator build passed. Focused runs passed 3 transfer-progress,
19 HTTPS runtime and 4 bundled-guide tests. All 3 deterministic guide packaging
tests passed. The guide now ships as v190 in both languages. Opening v190 through
the packaged Mac Help menu remains pending.

The task-owned app processes (PIDs 10914 and 12058) exited, the temporary
loopback listener (PID 15853) stopped, and the simulator returned to Shutdown.
The installed Mac app and helper were not restarted for this change.

## Reconciled candidate on 12 December

Candidate source `dedc40d91ac0abfcbe4ba852cfaea1a4ef90267c`. Built the signed
iPhone 17 Pro simulator app and the packaged Mac QA app. The iOS device was
`9B35D1E1-EFAB-49FB-A1CE-08877188FD06` with a 1206 × 2622 capture.

In Library → synthetic On-demand project → notes, kept the project offline,
added four synthetic 17.6 MB Markdown files on an isolated loopback source and
refreshed. The folder stayed open. The counter advanced from
[0 of 4](ios-batch-start.png) to [1 of 4](ios-batch-advance.png) and the
[active row](ios-file-progress.png) showed 21.9 MB/s. Accessibility independently
reported 46% on the second file. The fixture observed one file request per new
file and zero snapshot requests. Rows displayed
[Available offline](ios-file-complete.png) at the end. The screenshots are
unretouched crops of the native frames, omitting a pre-existing endpoint.
The simulator also had a pre-existing inaccessible connection which surfaced
a refresh alert after the successful fixture batch.

Mac QA opened the English and Spanish guides through Help and matched both
personal-copy SHA-256 digests to the bundled resources:
EN `6c9474c39a974fd922df1227bf18059743cfe513653e9183147a459c871771ff`,
ES `4f99ec18d2a1cd06c037565e02f3e6260dffe1f98aab01066529501d1633edc5`.
The Spanish native accessibility tree exposed the updated synchronization
paragraph. The ad-hoc candidate did not exercise the Developer ID helper
Share pane; the prior signed Mac transfer evidence retains its original scope.

Both Mac QA processes (34917 and 37116) and the simulator app (29147) exited.
The simulator returned to Shutdown and the loopback fixture exited cleanly.
The installed app reopened as PID 37639 and its existing helper remained running.

## Signed macOS transfer and Help on 15 December

Source `fc0ea249ddf018a52b666aae525b3ad59d5cbf2a`, version 0.5.2581,
Developer ID signed app and registered helper. In Preferences → Synchronization
→ Share, a fresh Little Leonardo simulator downloaded a 17 MB synthetic Markdown
file through a paced local HTTPS relay. The Mac accessibility value advanced
from 0.136 at 629 KB/s to 0.487 at 415 KB/s, and the indicator cleared after
transfer. The [native Share capture](macos-signed-share.png) shows 465 KB/s.
The published crop excludes unrelated projects and private connection details.
Only the synthetic project was granted to the simulator.

Both bundled Guide v192 locales opened through Help and matched the original
packaged bytes. The earlier iOS Library batch evidence applies to the unchanged
Library implementation. The reconciliation changes the document preview's
opening fallback, keeping the count and file rows unchanged.

Removed the synthetic project share, revoked the test device, rejected both
remaining temporary pairing requests and unregistered the 2581 QA helper.
Verified QA app PIDs 90296 and 19277, helper PID 90629, iOS PID 98975 and relay
PID 99789 exited. The newly created simulator
`7235E9E6-B75B-4F6C-A2BD-30ED36D6D755` returned to Shutdown. The user's installed
app was reopened as PID 20017 and confirmed helper readiness at build 2570,
PID 20914, listening on its original port. The installed processes are the
restored user session and were left running.
