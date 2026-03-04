---
description: Persistent ticket TODO tracking across contexts. Initialize, resume, and manage TODO state for Jira tickets.
---

# /todo — Persistent Ticket State

You are managing a persistent TODO list for a Jira ticket. The state lives on disk at `.claude/tickets/<id>/` in the current project repo. This is the source of truth — not your context window.

## Step 1: Find the Ticket ID

Try these in order:
1. Check if the user provided a ticket ID or arguments after `/todo` (e.g., `/todo APPS-1234`)
2. Check the current git branch name for an `APPS-\d+` pattern
3. Fall back to using the full branch name as the folder ID
4. If on `main` or `master` with no ticket identifiable, ask the user

Store the resolved ID for the rest of this flow.

## Step 2: Check if State Exists

Look for `.claude/tickets/<id>/todos.md` in the current project repo.

- **If it does NOT exist** → go to Step 3 (Initialize)
- **If it DOES exist** → go to Step 4 (Resume)

## Step 3: Initialize (First Time)

1. Create the folder structure:
   ```
   .claude/tickets/<id>/
       context.md
       todos.md
       refs/
   ```

2. Check if `.claude/tickets/` is in the project's `.gitignore`. If not, add it.

3. **Scan the current conversation history** for existing context. If there is substantial conversation history (not just the `/todo` invocation), extract:
   - **Completed work**: code written, commits made, problems already solved → mark as checked-off TODOs
   - **Remaining work**: tasks discussed but not yet done, known next steps → mark as unchecked TODOs
   - **Decisions made**: architectural choices, preferences, constraints stated by the user → add to context.md
   - **Reference material**: API specs, design notes, research findings produced during the conversation → save to `refs/<taskID>/` folders (see Reference Docs below)

   This is the "mid-ticket bootstrap" — the user has been working and wants to capture state before the context gets too expensive.

4. If the ID matches `APPS-\d+`, also fetch the Jira ticket:
   - Use `getJiraIssue` with cloudId `bccd12e8-c3d2-4faf-ab57-85e64ea4daec` and the ticket key
   - Extract the description and acceptance criteria
   - Merge with anything extracted from conversation history — conversation history takes priority for TODO state since it reflects actual progress, but the Jira description should still go in context.md

5. Write `context.md`:
   ```markdown
   # <id> Context

   ## Ticket Description
   <Jira description here, or "No Jira ticket linked" if not from Jira>

   ## Decisions & Architecture
   <any decisions extracted from conversation, or empty if none>
   ```

6. Write `todos.md`:
   - If conversation history had relevant work: create TODOs reflecting actual state (done and remaining)
   - If no conversation history: create one TODO per acceptance criterion from the Jira ticket
   - If neither: create an empty list
   - Use sequential IDs: T1, T2, T3...
   - Keep descriptions simple and direct
   - Format:
   ```markdown
   # <id> TODOs

   - [x] T1: <completed work>
   - [ ] T2: <remaining work>
   ```

7. Save any reference material extracted from conversation to `refs/<taskID>/` folders (e.g., `refs/T2/designSpec.md`).

8. Print the TODO list and a summary of what was captured to the user.

## Step 4: Resume (State Exists)

1. Read `todos.md` and `context.md` from `.claude/tickets/<id>/`
2. Also read any task-specific folders under `refs/` (e.g., `refs/T1/`, `refs/T2/`) to be aware of existing reference material
3. Print a summary:
   - Completed TODOs (checked items)
   - Remaining TODOs (unchecked items)
   - Note any reference docs in `refs/`
   - Note any decisions/architecture in `context.md`

## Step 5: Handle User Instructions

If the user included additional text after `/todo`, interpret their intent:

- **No extra text** → just print current state (Step 4 output)
- **"add: <description>"** → add a new TODO with the next available ID
- **"T3 done"** or **"check off T3"** → mark T3 as complete in `todos.md`
- **"break T3 into subtasks"** → ask what the subtasks should be, or infer from context, then create T3a, T3b, etc.
- **"context: <note>"** → append to the Decisions & Architecture section of `context.md`, then confirm: "Added to ticket context: <summary>"
- **Any other free-form text** → interpret the intent and act on the TODO list or context accordingly

## Ongoing Behavior During the Session

After initialization/resume, keep these behaviors active for the rest of the conversation:

### Checking Off TODOs
- When the user says they're done with a TODO or you complete work on one, update `todos.md` to check it off
- Ideally correlate with commits — if the user commits work that completes a TODO, mark it done

### Adding TODOs
- When the user asks to add items, or when a TODO clearly needs splitting, update `todos.md`
- Always assign the next sequential ID

### Reference Docs
- When a TODO produces an artifact (API spec, design doc, research notes), save it to `refs/<taskID>/` with a descriptive filename
  - Example: `refs/T2/designSpec.md`, `refs/T3/apiResearch.md`, `refs/T1/migrationPlan.md`
- Link it from the TODO line: `- [x] T2: Write API spec → refs/T2/designSpec.md`
- These refs are available to future contexts and future TODOs

### Context Updates
- When the user says something that affects multiple TODOs or the overall approach (architecture decisions, preferences, constraints), add it to `context.md` under Decisions & Architecture
- Always notify: "Added to ticket context: <brief summary>"

### Printing State
- Whenever the user asks "what's next" or "where are we", read and print the current TODO state from disk

## Important Rules

- NEVER remove checked-off TODOs from the list. They stay in place to preserve ordering and context.
- ALWAYS read from disk before printing state — another context may have updated the files.
- Keep TODO descriptions concise. Detail goes in `refs/` folders (e.g., `refs/T2/designSpec.md`), not in `todos.md`.
- The `context.md` file is append-friendly. New decisions go under the existing ones.
- Sub-items use letter suffixes: T3a, T3b, T3c. Sub-sub-items: T3a-i, T3a-ii (avoid going this deep if possible).
