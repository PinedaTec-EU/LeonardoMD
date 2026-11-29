# Little Leonardo folder and offline validation

Product source `9f98ad0afed2073bfea7e07e6ce371456eaf79f1`. The Debug app was built with Xcode simulator signing enabled and run in Spanish on an isolated iPhone 17 Pro simulator, iOS 26.5 (23F77). Captures are original PNGs from the running app, taken on 2026-11-29 between 12:16 and 12:18 Europe/Madrid. The project and Mac service used synthetic HTTPS data on loopback.

| Check | Observed result | Capture |
|---|---|---|
| Navigate folders | Opened `notes`, returned via the back arrow, then opened `reference`. Each folder showed its own children. | [notes](01-notes.png), [reference](02-reference.png) |
| Keep the project offline | Project showed **Disponible sin conexión · 4/4 ficheros** and both folders showed pins. Host audit recorded one file request per document and zero snapshot requests. | [Project retained](03-project-offline.png) |
| Exclude a folder | Turned off retention for `notes`. The project showed **Sin conexión parcial · 2/4 ficheros** and only `reference` showed a pin. | [Folder excluded](04-folder-excluded.png) |
| Keep one file in the excluded folder | Pinned `notes/agenda.md` and saw **Disponible sin conexión**. `decisions.md` stayed **En caché**. The fixture also published `future.md` during the run and it remained **Solo remoto** under the excluded folder. | [File exception](05-file-exception.png) |
| Keep an individual folder | Turned off the project rule and pinned only `reference`. Both of its files showed **Disponible sin conexión**. | [Folder retained](06-folder-only.png) |
| Read a retained copy with the host stopped | Stopped the fixture, verified TCP port 46987 had no listener, opened `reference/readme.md` and verified its source text in **Ver texto**. | [Offline reader](07-offline-reader.png) |

The simulator was `C23CDC88-AF9E-41B7-B168-7654DBF756C0`. The signed app process was PID 48959, started at 12:15:32, with executable path ending in `Containers/Bundle/Application/01ADCE1F-340D-48FC-BD33-4195C150A053/LittleLeonardo.app/LittleLeonardo`. The earlier unsigned process (PID 41116) failed to store its pairing credential and was closed before the signed run. Both app processes and both fixture processes (PIDs 39362 and 47619) were verified stopped. The iOS 26.5 simulator was shut down. The unused iOS 27.0 simulator `F2B00FBF-8BF0-429A-BDFF-730D4E20B0D1` was also verified shut down after its runtime failed to boot. No physical device or real project was used.

This covers the requested iOS visual flows. Packaged macOS Help smoke is outside this evidence.

## Follow-up validation

The iOS 26.5 simulator was reused with its synthetic project and two added local catalogue fixtures, an empty folder and one containing only a PNG. The English run showed both the hidden-file instructions and the empty-folder copy. The Spanish run showed the corresponding [hidden-file instructions](10-hidden-es.png) and [empty-folder copy](11-empty-es.png). Tapping the back row returned to the parent from each nested folder. The test ran against the saved catalogue with the fixture host stopped; it exercised rendering and navigation rather than transfer of the injected PNG. The app processes (PIDs 18355 and 19974) were verified exited and the simulator was shut down again.

Help v172 was opened from the Help menu in two fresh packaged QA processes. Chapter 15 rendered the new navigation and retention paragraph in both languages. Bundle and opened copy were byte-identical. English SHA-256 `40d10d49ce5b47a4de9df5f999e4cb49096b833dd704756c355e9bc7f025983c`; Spanish SHA-256 `1acff4d3499d1321cac3a77e6d4c62fef029b76adc1c53e02917b033e4d4a583`. The task-owned macOS processes (PIDs 16677 and 17376, bundle `leonardo-native-qa-fvrrmwp_/LeonardoMDQA.app`) were verified exited. A separate QA process was preserved.

On the final signed iOS build, English locale showed **Stop keeping offline** in the [project menu](13-project-menu-en.png), **Keep offline** in the [folder menu](14-folder-menu-en.png), and **Stop keeping offline** in the [file menu](15-file-menu-en.png). The same fixture verified **Offline pending · 1/2 selected files** in English. This verifies the captions specified by the English guide. Task-owned app PID 40025 was verified stopped and simulator C23CDC88-AF9E-41B7-B168-7654DBF756C0 was verified shut down.

The [English folder menu](16-release-local-space-en.png) also showed **Release local space** alongside **Keep offline**. The same labels are used by the project and file menus. PID 50961 was verified exited and the simulator was verified shut down.
The final English accessibility snapshot also exposed **Actions for reference** on the folder menu beside the two English actions. PID 52485 was verified exited and the simulator was verified shut down.

The final VoiceOver snapshot distinguishes the retained-folder indicator (**Kept offline**, image) from the nearby action control (**Actions for notes**, button). The Spanish indicator uses **Guardada sin conexión**. PID 64490 exited and the simulator was verified shut down.
