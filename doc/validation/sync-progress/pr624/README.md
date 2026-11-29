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
