# Multi-Agent Delivery Workflow

Project-local OpenCode setup for a five-role delivery pipeline:

| Agent | Mode | Responsibility | Edit scope |
| --- | --- | --- | --- |
| `coordinator` | primary | Orchestrates the workflow, asks the user clarification questions, enforces gates, writes `verification.md` | `docs/handoffs/*/verification.md` only |
| `analyst-designer` | subagent | Gathers requirements, clarifies open questions, designs with BCE, writes `design.md` | `docs/handoffs/*/design.md` only |
| `implementer` | subagent | Implements the design in production code | Production files only (tests and handoffs denied) |
| `tester` | subagent | Writes/updates tests and runs verification | Test files only |
| `reviewer` | subagent | Read-only verification of functional requirements, non-functional requirements, BCE, tests, and quality gates | None |

## Usage

Start a new session (the `coordinator` is the project default) and describe the feature, or run:

```text
/deliver <feature request>
```

The coordinator runs the pipeline:

1. **Design** — `analyst-designer` asks clarifying questions through the coordinator, then writes `docs/handoffs/<slug>/design.md`.
2. **Implement** — `implementer` reads the Markdown handoff and changes production code only.
3. **Test** — `tester` reads the same handoff, writes test code only, and runs the relevant suite.
4. **Review** — `reviewer` independently verifies functional and non-functional requirements read-only.
5. **Report** — coordinator resolves any failure loops by routing work back to the owning agent and writes `docs/handoffs/<slug>/verification.md`.

## Artifacts

```text
docs/handoffs/<slug>/
├── design.md         # analyst-designer: requirements, clarifications, BCE design, test plan
└── verification.md   # coordinator: final evidence, requirement status, residual risks
```

## Notes

- Clarification questions are asked by the coordinator via OpenCode's `question` tool; subagents report blockers instead of asking the user directly.
- Edit-tool permissions enforce the code/test/handoff ownership boundaries. Agents are also explicitly instructed not to bypass those boundaries through shell redirection or destructive commands.
- No model is pinned in the agent files, so each subagent inherits the active session model unless you add `model` to its frontmatter.
