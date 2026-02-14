# ContextBuddy - Claude Code Instructions

## Project Directive Workflow (MANDATORY)

`projectDirective.md` is the **single source of truth** for all features, requirements, and expected behavior of the app. The code is an implementation of this file — not the other way around.

### When to update projectDirective.md

You MUST propose an update to `projectDirective.md` when the user:
- Requests a new feature
- Requests a change to an existing feature
- Reports a bug that reveals an undocumented expectation
- Clarifies intended behavior
- Requests removal of a feature

### How to update projectDirective.md

1. **Read the entire file** before proposing changes.
2. **Identify conflicts and implications**: Search the file for any existing directives that conflict with, overlap with, or are affected by the new request. If you find any, ask the user clarifying questions before writing anything.
3. **Draft the update** and present it to the user for explicit approval. **Never auto-apply edits to projectDirective.md**, even if the user has accept-all enabled. Always show the proposed changes and ask for confirmation.
4. **Only after approval**, apply the edit and proceed with implementation.

### After a plan is accepted

When the user accepts an implementation plan, **review the plan against `projectDirective.md`** before starting work. Propose updates for any functional capabilities in the plan that aren't already captured in the directive. Use this litmus test: *"If the user asked to rebuild the app from scratch, what information would be needed so the app maintains the same capabilities?"* Any behavior that passes that test belongs in the directive.

### Refactoring from directives

When the user asks to refactor the project (or start fresh from directives), use `projectDirective.md` as the complete specification. The goal is to reproduce the exact same user experience and feature set described in the file, regardless of the current state of the code.

## Project Structure

- **Platform**: macOS (SwiftUI)
- **Language**: Swift
- **IDE project**: Xcode (`ContextBuddy.xcodeproj`)
- **Source directory**: `ContextBuddy/`
