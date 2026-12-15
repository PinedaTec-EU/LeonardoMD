# Agent Instructions

<!-- ai-skills-bootstrap:begin -->
## Shared skills

Read `.skills/index.md` to discover the shared skills selected for this repository.
Load only the adapter relevant to the current task.
Canonical source: `../ai-skills-shared`.
<!-- ai-skills-bootstrap:end -->

## Release progression

For macOS release preparation, publication or promotion, use the repository-local
[leonardo-release skill](.skills/leonardo-release/SKILL.md). The normal progression
is accepted PR → published and validated beta → stable. Only an explicit owner
instruction for the candidate may skip beta; the skill records that exception
without waiving the remaining delivery and distribution gates.

## Native testing and QA

Read the matching sections of the [native QA procedure](doc/validation/native-agent-qa.md)
before acting. Apply every matching row.

- **XCTest, macOS launch or packaging** — [launch checks](doc/validation/native-agent-qa.md#native-macos-qa-launch-convention).
  Never launch an XCTest runner as the GUI. Respect single-instance ownership.
- **Any LeonardoMD or Device Hub validation** — [record ownership before launch and verify teardown](doc/validation/native-agent-qa.md#close-task-owned-qa-instances-after-testing).
  Clean up task-owned instances even on failure, cancellation or resumption.
  Preserve user sessions and unsaved work.
- **UI, appearance, Help, guide examples or Math** — [affected screens and evidence](doc/validation/native-agent-qa.md#scope-native-visual-qa-to-affected-screens).
  Run the applicable live checks. Keep captures and automated UI interaction
  out of CI and test suites. Preserve automated logic and packaging coverage.
- For internal changes run applicable automated or operational checks.
  A documentation-only edit outside product Help needs no app launch.

## User help maintenance

PRs that add, remove or change a user-visible feature must update the Spanish
and English bundled help in the same PR. Apply the repository-local
[leonardo-user-guide skill](.skills/leonardo-user-guide/SKILL.md) for those
changes and when reviewing their help impact. Include relevant images/examples,
regenerate the packaged guides, and record validation in the PR. Internal changes
with no user-visible help impact must explain that conclusion in the PR.
