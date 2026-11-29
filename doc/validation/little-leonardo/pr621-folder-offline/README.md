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
