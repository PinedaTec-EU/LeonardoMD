# Missing document recovery on macOS

Validated on November 29, 2026 with macOS 27.2.1 and a packaged LeonardoMD 0.5.2512 (build 2512) from source `2afc9e2226e77326ccfd6c0cbaf4fb4c24dad227`. The final QA bundle used the LeonardoMD executable with its packaged dependencies and no XCTest linkage. PID 19329 started at 08:09:49 Europe/Madrid from `leonardo-native-qa-_2y2ikf3/LeonardoMDQA.app/Contents/MacOS/LeonardoMD`. The synthetic MDLZ appeared in the first window.

- [English alert](alert-en.png) ([capture metadata](alert-en.json)). Moved the open MDLZ out of its original folder. The sheet showed the Leonardo folio, unavailable badge and filename. Copy path produced the exact original path with spaces and accents. Open folder in Finder opened the original directory, verified against Finder's window target. OK dismissed the sheet.
- [Spanish alert](alert-es.png) ([capture metadata](alert-es.json)). Moved the containing folder while a second MDLZ was open. The Spanish alert omitted the Finder action. Copiar ruta still produced the exact original path. Aceptar dismissed the sheet.
- Opened the bilingual Guide v170 through Help and verified that Chapter 1 exposed both action descriptions in each locale. English bundled and opened-copy SHA-256 was `4d29456a97314bbd6528a71b184fee7693bcc12678f286dbf7a1c3d19f0b5015`. Spanish bundled and opened-copy SHA-256 was `483a4e5023625d3dd5bbcfae0566d4d3a7cb235cbd9770a7cb6e226bce89362e`.
- Passed 32 focused XCTest checks, including package monitor, conflict copy, missing document and bilingual Help checks. Passed three deterministic guide package tests.

## Teardown

- Pre-existing PID 74503 was closed normally with owner authorization after the window reported no edited tab and no attached sheet. Its exit was verified.
- Preliminary QA PID 11460 started at 08:04:07 Europe/Madrid from `leonardo-native-qa-otzjfhsf/LeonardoMDQA.app/Contents/MacOS/LeonardoMD`. Both QA PIDs were closed normally and verified absent. The previous session restoration file and clipboard contents were restored. No Device Hub sessions or test devices were started.

## Icon refinement

[Updated Spanish alert](alert-icon-es.png) ([capture metadata](alert-icon-es.json)) from packaged source `42f9235c77e29361258633386e7e8dd147eb0d0a`. The folio uses the Leonardo Classic accent for the paper outline, Vitruvian drawing and unavailable mark. Chapter 1's recovery instructions still describe both actions. Repeated clipboard and Finder checks and dismissed the sheet with Aceptar. QA PID 24029 started at 08:12:59 Europe/Madrid from `leonardo-native-qa-z1xkb_vs/LeonardoMDQA.app/Contents/MacOS/LeonardoMD`, closed normally and was verified absent. The preceding session file and clipboard were restored. No device session was started.

## Shared Documents artwork

[Final packaged alert](alert-final.png) ([capture metadata](alert-final.json)) from `265f952643e23a8d287567c4545278d5aa4e21f8`. Open a synthetic MDLZ in the packaged native app, move the file out of its containing folder, and wait for the file monitor. The English sheet shows the same illustrated folio as Home’s Documents selector, the prohibition badge, the filename and both recovery buttons. The icon-only change reuses the interaction and bilingual Help checks above.

The installed app (PID 443) reported no edited window or active sheet, then quit normally under the owner's authorization. QA PID 54841 started at 12:18:28 Europe/Madrid from `leonardo-native-qa-yyon_czi/LeonardoMDQA.app/Contents/MacOS/LeonardoMD`. Its first window displayed the synthetic document. The QA executable was LeonardoMD with no XCTest linkage. The sheet was dismissed and the QA process quit normally, with exit verified. The previous session file was restored and the installed app reopened (PID 55734). No device sessions were started.
