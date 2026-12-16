# Preview table resizing

Tracking: [#208](https://github.com/PinedaTec-EU/LeonardoMD/issues/208).

The current [format contract](../format/README.md) and
[issue #664](https://github.com/PinedaTec-EU/LeonardoMD/issues/664) require
explicit conversion before resizing a Markdown table.

## Regression coverage

- `TableResizingTests` hosts `WorkspaceView` and WebKit in a 900×700-point
  window. A leading CRLF table with or without front matter starts without
  active resize controls in unlocked Markdown. Direct resize requests must
  leave the source unchanged and neither create nor overwrite a sibling MDLF.
- The test explicitly converts the document, unlocks the Leonardo copy and
  applies column, row and corner gestures. It checks the original file bytes,
  retained body and geometry after saving and reopening the copy.
- `TableResizeRuntimeTests` checks keyboard resizing, native callback rejection
  and DOM rollback, zoom plus a narrower window and horizontal scrolling,
  cancellation through flush, raw HTML table exclusion and occurrence mapping,
  source mismatch suppressing stale saved geometry, minimum sizing of a 60-row
  table without cell clipping, and disabled controls in Fill.
- `LeonardoTableResizeTests` verifies round-trip/body/metadata preservation and
  invalid dimensions. Shared valid/invalid format fixtures exercise the native
  and Python validators, including zero/empty row heights and percentage height.

The supported interaction is defined in the format README. Heights are minimums,
so content can make a table taller. Table width/height and row/column geometry
use points. Source-bound geometry is invalidated by mismatching table content or
occurrence; it is not a general stable table-ID system.

## Reproduction and evidence

With a current test build, run the focused checks from the checkout.

```sh
swift test --skip-build --filter 'TableResizingTests|TableResizeRuntimeTests|LeonardoTableResizeTests'
```

For manual QA use `./launch.sh --qa` under the repository launch rules.
Open a synthetic Markdown table and unlock Preview. Verify that no resize
handles are active and saving keeps the file in Markdown. Choose **Insert →
Save as MDLF…**, verify the original remains intact, then unlock the copy.
Drag a column edge, save and reopen the copy to verify its width persists.

The [reopened Markdown](new-note-664/reopened.png) and
[explicit copy](new-note-664/converted.png) captures document the two file
identities. The automated checks above cover geometry. Collect any new visual
evidence manually from the running app and attach it to the PR.
