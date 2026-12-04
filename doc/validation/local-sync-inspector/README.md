# Receiving-Mac synchronization native QA

[Issue #631](https://github.com/PinedaTec-EU/LeonardoMD/issues/631), [issue #633](https://github.com/PinedaTec-EU/LeonardoMD/issues/633) and [PR #632](https://github.com/PinedaTec-EU/LeonardoMD/pull/632).

Two disposable builds used `LEONARDO_SOURCE_PR=632 ./launch.sh --qa`. Both started fresh native processes and opened the test workspace.

- PID 80274, built from `66e26c0d22cf017f751e2b65079ffbfd26fa0cb8`. The real modal reproduced issue #633. Both Help working copies were opened through the Help menu and matched the bundled v175 resources. EN SHA-256 `a61f764e22089634bc11868fac280ad35e5ad95924cae28d6b297b91e3eadf74`. ES SHA-256 `678314437c31da2be47e8f62f077e1ba6a65d68101bd18bc9c012dde80ce489b`. [English chapter 15](help-chapter-15-en.png) and [Spanish chapter 15](help-chapter-15-es.png) show the updated local synchronization instructions. The correction does not change either guide resource.
- PID 90281, built from `5cafa4ea4fcd2edc716795961d039ab52bbfb31d`. Selected the root of the synthetic cached project and chose Do not sync. Applied that together with an explicit Download when opened rule on its sole file. The [root](root-with-exception-en.png) reflected effective availability and the [file](file-exception-en.png) kept its cached copy. Reset both rules and verified [inheritance and the original cache state](restored-inheritance-en.png).

Both QA processes quit normally through the app menu. Exit of both exact PIDs was verified. No device sessions were opened. The test used the existing synthetic catalogue and did not publish or alter any host permissions. The folder status correction is also covered by DesktopLocalSyncAvailabilityTests.
