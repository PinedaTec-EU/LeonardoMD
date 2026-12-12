# Leonardo document-opening validation

The native builds used the Swift sources and guide resources published in
`6fdb294f`. The captures below document those sources.

## Little Leonardo

The production app on an isolated iPhone 17 Pro Simulator (iOS 26.5) browsed a
synthetic shared project served on loopback. A controlled delay held a remote
document open long enough to inspect the indicator. Accessibility reported
`leonardo-opening-indicator` with “Opening document…”. Three samples of the mark
had different pixels with normal motion. The indicator then disappeared and
the document became readable.

With the simulator's system Reduce Motion enabled, three samples of the mark
had identical pixels. The simulated connection failure removed the indicator
and exposed Retry. The original source fixture timed out awaiting its broader
offline-retention completion signal. The focused opening observations were
collected independently of that fixture assertion.

- [Animated state](ios-opening.png) · [Capture metadata](ios-opening.metadata.json)
- [Reduce Motion state](ios-reduce-motion.png) · [Capture metadata](ios-reduce-motion.metadata.json)

The app was stopped and its task-owned simulator
`EE36EFB1-34BB-4268-9BB3-8CD209B5A3B9` was shut down. The tested app processes
(PIDs 79845 and 86557, bundle `eu.pinedatec.LittleLeonardo` in that simulator)
exited. The loopback listeners were stopped.

## LeonardoMD

The disposable QA bundle ran the real LeonardoMD executable with its packaged
Sparkle framework and no XCTest dependency. The fresh QA process (PID 81699,
started at 04:47:27 local time on 10 December, executable inside
`leonardo-native-qa-uswl4qs3/LeonardoMDQA.app`) reached its first window.
A synthetic MDLZ opened from File → Open, and the window reported
`Saved · package`. A follow-up with the same app sources used a 31.1 MiB synthetic package and
captured the indicator before completion. The compass trace changed under
normal motion; the reduced-motion mark was pixel-identical across samples
spanning 215 ms. The package opened and the indicator cleared in both modes.

- Normal motion [first](movimiento-1.png) and [last](movimiento-3.png) samples.
- Reduce Motion [first](reducido-1.png) and [last](reducido-3.png) samples.

The follow-up QA processes (PIDs 4393 and 17078) exited normally. Both
preferences were restored and principal PID 90606 stayed open.

Help opened Guide v185 from the native menu in English and Spanish. Both
packages rendered the two updated paragraphs, including 150 ms and Reduce
Motion. The opened copies matched their packaged source SHA-256 digests.

- English `c8a642e44f3473edca8d4b369e948014d19acbb60dc36734d393f2bbc96c8e70`
- Spanish `f931cc49a3d737c9b30d301b2ec381a8f434509bf00c51d264773719cffb73d2`

The QA instance quit normally and its PID exited. The additional-instance
setting was restored to false. The principal app (PID 90606) remained running.
