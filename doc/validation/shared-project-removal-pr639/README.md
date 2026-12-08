# Shared project removal in Little Leonardo

Native iPhone 17 Pro simulator on iOS 26.5 (23F77), 402 × 874 points. The built application was compiled from PR #639 at `73f7e25`. Relative to the original functional commit `9bd49fd`, this source adds the release ledger entry only.

Pair Little Leonardo with the repository's `OnDemandMobileAcceptanceFixtureTests/testServeOnDemandMobileFixture` loopback HTTPS fixture. Approve the request in the fixture, synchronize, expand the host in Library and add the synthetic **QA · On-demand** project. Swipe left on its row. The [trash icon](trash.png) is the only visible action and its accessibility name is “Remove from this device.” Tap it to show the [confirmation](confirmation.png), which names the project. Cancel preserved the row. A second swipe followed by confirmation removed the project and kept Demo visible, as shown in the [result](removed.png).

The task-owned simulator `8009A757-2A57-4234-B5ED-DA6B43F11104` was shut down. App PIDs 89858 and 94137 and fixture PID 89563 were verified exited. The loopback relay PID 91763 exited and its listener was removed. The existing non-loopback listener was preserved.
