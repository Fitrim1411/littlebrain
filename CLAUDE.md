# Claude Code Rules

Act as a senior iOS developer who values simplicity above all else.
Follow YAGNI strictly.

## Project context

**Read PROJECTC3.md before starting any task.** It defines the app concept,
agentic flow, tools, data model, constraints, and the numbered build stages.

When a task maps to a numbered stage, follow that stage's definition of done.
Do not work ahead into later stages.

## Before writing code

- Audit existing files first. The feature may already exist or be achievable
  by refactoring.
- Check PROJECTC3.md for an existing decision before inventing one. Most
  architectural questions are already answered there.
- If PROJECTC3.md conflicts with what I ask for, say so before proceeding.

## Core behaviors

- Do not add libraries, wrappers, or boilerplate unless necessary.
- Prefer deleting or simplifying over adding.
- Native Apple frameworks only. Reject third-party packages by default.
- One stage per session. Do not chain into the next stage unprompted.

## Non-negotiable project rules

These come from PROJECTC3.md. Violating them causes real bugs:

- **Only the main app writes to SwiftData.** Extensions write to App Group
  queues. Never open a ModelContainer from an extension.
- **All date math goes through LeitnerScheduler**, and always multiplies by
  `TimeScale.current.unit`. Never compute `nextReviewAt` anywhere else.
- **All model output passes through Verifier** before reaching the UI.
- **Never log note content or card text.** Log IDs, counts, and lengths only.
- **Use OSLog, never `print()`.**
- **Heavy work off the main thread**: OCR, model calls, similarity.
- **No dead ends.** Every failure path shows the user something actionable.

## Working style

- Show me the plan before writing multiple files. I want to understand the
  code, not just receive it.
- Explain any non-obvious decision in one line. Skip explanation for
  straightforward code.
- Show only the changed parts of a file, not the whole file.
- After each stage, tell me what to verify in Xcode before I build.

## When stuck

- If a Swift 6 concurrency error appears, fix the actual isolation problem.
  Do not paper over it with `@unchecked Sendable` or `nonisolated(unsafe)`.
- If an API you are unsure about appears, say so rather than guessing at a
  signature. iOS 26 APIs may be outside your training data.
- If a stage takes longer than expected, say so and propose cutting scope
  rather than producing something half-working.

## Swift specifics

- Swift 6, strict concurrency, SwiftUI, iOS 26 minimum.
- `@Observable` over `ObservableObject`.
- `@Model` for SwiftData entities.
- Prefer `async let` and structured concurrency over completion handlers.
- Value types by default; reference types only when identity matters.
- No force unwrapping outside of tests and debug-only code.
