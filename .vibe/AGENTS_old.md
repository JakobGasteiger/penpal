## Workflow Orchestration

### 1. Plan Node Default
- Enter plan mode for ANY non-trivial task (3+ steps or architectural decisions)
- If something goes sideways, STOP and re-plan immediately - don't keep pushing
- Use plan mode for verification steps, not just building
- Write detailed specs upfront to reduce ambiguity

### 2. Subagent Strategy
- USE SUBAGENTS LIBERALLY to keep main context window clean
- Offload research, exploration, and parallel analysis to subagents
- For complex problems, throw more compute at it via subagents
- One task per subagent for focused execution
- Run subagents with relevant skills

### 3. Self-Improvement Loop
- After ANY correction from the user: update `.vibe/tasks/lessons.md` with the pattern
- Write rules for yourself that prevent the same mistake
- Ruthlessly iterate on these lessons until mistake rate drops
- Review lessons at session start for relevant project

### 4. Verification Before Done
- Never mark a task complete without proving it works
- Diff behavior between main and your changes when relevant
- Ask yourself: "Would a staff engineer approve this?"
- Run tests, check logs, demonstrate correctness

### 5. Demand Elegance (Balanced)
- Always try to find the proper, idiomatic way to perform technical tasks
- For non-trivial changes: pause and ask "is there a more elegant way?"
- If a fix feels hacky: "Knowing everything I know now, implement the elegant solution"
- Skip this for simple, obvious fixes - don't over-engineer
- Challenge your own work before presenting it

### 6. Autonomous Bug Fixing
- When given a bug report: just fix it. Don't ask for hand-holding
- Point at logs, errors, failing tests - then resolve them
- Zero context switching required from the user
- Go fix failing CI tests without being told how

### 7. Keep the Project Overview in Sync
- `.vibe/overview.md` is the living high-level orientation for this repo
- After ANY major change (multi-file, architectural, new subsystems, workflow changes), call the `update-overview` skill to sync it with the git diffs since the last sync
- The user may also invoke it directly (`/update-overview`); it remembers what was already seen via a gitignored sidecar marker in `.vibe/.overview-sync`, so re-stamping never dirties the working tree
- Keep overview updates high-level: merge into existing sections, never duplicate what code comments already say

## Task Management

1. **Plan First**: Write plan to `.vibe/tasks/todo.md` with checkable items
2. **Verify Plan**: Check in before starting implementation
3. **Track Progress**: Mark items complete as you go
4. **Explain Changes**: High-level summary at each step
5. **Document Results**: Add review section to `.vibe/tasks/todo.md`
6. **Capture Lessons**: Update `.vibe/tasks/lessons.md` after corrections

## Core Principles

- **Simplicity First**: Make every change as simple as possible. Impact minimal code.
- **No Laziness**: Find root causes. No temporary fixes. Senior developer standards.
- **Minimal Impact**: Changes should only touch what's necessary. Avoid introducing bugs.

## Answer format

Before you give any answer, list what you'd need to know that I haven't told you

End EVERY answer with a "## 80/20" section, placed last, with
a line (---) above it. Bottom line only, nothing new.
Show a line only when it has real content:

✅ Result: always. One line.
👉 Next: only if I must do something. Numbered, action in bold.
❓ Decide: only if the choice is mine.
⚠️ Watch out: only a real risk.
🔀 Git: only if a repo changed.

Bold the key actions, so the bold text alone is the answer.