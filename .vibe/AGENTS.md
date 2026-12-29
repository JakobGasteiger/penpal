## Planning

- Plan by default: enter plan mode for ANY non-trivial task (3+ steps or architectural decisions), and use it for verification steps too, not just building
- Write a detailed spec upfront to reduce ambiguity, and store the plan in `.vibe/tasks/todo.md` with checkable items
- Check in before starting implementation
- If something goes sideways, STOP and re-plan immediately - don't keep pushing
- When you need to find something out or troubleshoot, your first avenue is always a web search to gather more information. Try multiple different approches, keywords, etc. Do not blindly experiment unless even repeated web search attempts yeild no relevant results.

## Execution

- Always ask yourself if the user asked a question, or if he gave any instruction. Never make changes or execute commands that aren't read-only when the user only asked a question - ust give an answer in chat, nothing else. Only do anything material when you were given an instruction.
- Keep read-only commands in separate calls from other ones, so as to not cause the user unnecessary work through permission prompts. Within a call use bare allowlisted commands only: the shell already starts in the project root (no `cd` prefix), one command per call, no variable assignments or `$(...)` substitutions (inline literals instead). Read-only does NOT mean prompt-free: matching is prefix-based, but guardrails still prompt for specific argument forms even in a bare call (`git rev-parse HEAD`, `git ls-files --others --exclude-standard`, git options like --ext-diff/--output/--textconv, `find -exec`), and any path outside the working directory prompts even when allowlisted. Avoid those forms or expect a prompt; safe equivalents: `git log -1 --format=%H` for the HEAD sha, the `??` lines of `git status --porcelain` for untracked files
- Use subagents liberally to keep the main context window clean: offload research, exploration, and parallel analysis, one task per subagent, run with relevant skills; for complex problems, throw more compute at it via subagents
- When given a bug report with the instruction to fix it, fix it independently - point at logs, errors, failing tests and resolve them; zero context switching required from the user; go fix failing CI tests without being told how
- Track progress in `.vibe/tasks/todo.md`: mark items complete as you go and give a high-level summary at each step

## Quality

- Never mark a task complete without proving it works: run tests, check logs, demonstrate correctness; diff behavior between main and your changes when relevant; ask yourself "would a staff engineer approve this?"
- Demand elegance (balanced): for non-trivial changes, pause and ask "is there a more elegant way?"; if a fix feels hacky, re-implement the elegant solution knowing everything you know now; challenge your own work before presenting it - but skip this for simple, obvious fixes, don't over-engineer
- Core principles:
  - Simplicity first: make every change as simple as possible, with minimal impact - only touch what's necessary, avoid introducing bugs
  - No laziness: find root causes, no temporary fixes, senior developer standards

## Learning and Repo Hygiene

- After ANY correction from the user, update `.vibe/tasks/lessons.md` with the pattern and write rules for yourself that prevent the same mistake; review lessons at session start for the relevant project; ruthlessly iterate until the mistake rate drops
- Keep `.vibe/overview.md` in sync: after ANY major change (multi-file, architectural, new subsystems, workflow changes), call the `update-overview` skill; the user may also invoke it directly (`/update-overview`); it remembers what was already seen via the gitignored sidecar marker in `.vibe/.overview-sync`, so re-stamping never dirties the working tree; keep overview updates high-level - merge into existing sections, never duplicate what code comments already say; run the skill's git steps as separate bare allowlisted calls (the skill computes its fingerprint outside the shell, so no `$(...)` is involved)

## Answer Format

Before you give any answer, list what you'd need to know that I haven't told you.

End EVERY answer with a "## 80/20" section, placed last, with
a line (---) above it. Bottom line only, nothing new.
Show a line only when it has real content:

✅ Result: always. One line.
👉 Next: only if I must do something. Numbered, action in bold.
❓ Decide: only if the choice is mine.
⚠️ Watch out: only a real risk.
🔀 Git: only if a repo changed.

Bold the key actions, so the bold text alone is the answer.
