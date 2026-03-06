---
name: todo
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

4. If the ID matches `APPS-\d+`, fetch ALL Jira ticket data:
   - Use `getJiraIssue` with cloudId `bccd12e8-c3d2-4faf-ab57-85e64ea4daec` and the ticket key
   - Fetch with all available fields (description, status, priority, assignee, reporter, labels, components, fix versions, sprint, story points, linked issues, etc.)
   - Fetch comments via the `expand` parameter or by making additional API calls
   - Fetch remote links via `getJiraIssueRemoteIssueLinks`
   - Merge with anything extracted from conversation history — conversation history takes priority for TODO state since it reflects actual progress, but ALL Jira data should go in context.md

5. Save large/supplementary content to `refs/<ticketID>/`:
   - **Comments**: If there are comments, save each to `refs/<ticketID>/comment-<authorName>-<shortSummary>.md` with author, date, and full body
   - **Attachments**: If there are attachment URLs/references, save metadata to `refs/<ticketID>/attachment-<readableName>.md` (note: actual file downloads are not possible, but record the attachment name, author, date, and URL for reference)
   - **Linked issues**: If there are linked issues with substantial descriptions, save to `refs/<ticketID>/linked-<issueKey>-<summary>.md`
   - Use readable, kebab-case filenames — no IDs or timestamps in the name unless needed for uniqueness
   - Keep filenames short but descriptive (e.g., `comment-jane-clarification-on-auth.md`, `attachment-figma-mockups.md`)

6. Write `context.md` with ALL ticket metadata:
   ```markdown
   # <id> Context

   ## Ticket Summary
   **Type**: <issue type> | **Priority**: <priority> | **Status**: <status>
   **Assignee**: <assignee> | **Reporter**: <reporter>
   **Labels**: <labels> | **Components**: <components>
   **Fix Version**: <fix version> | **Sprint**: <sprint>
   **Story Points**: <points> | **Parent Epic**: <epic link if any>

   ## Description
   <Full Jira description here, or "No Jira ticket linked" if not from Jira>

   ## Acceptance Criteria
   <extracted from description if present, otherwise "None specified">

   ## Linked Issues
   <list of linked issues with relationship type and summary, or "None">

   ## Attachments
   <list with filenames and refs paths, or "None">
   - <filename> → refs/<ticketID>/attachment-<name>.md

   ## Comments (<count>)
   <brief summary of comment thread, with refs paths>
   - <author> (<date>): <one-line summary> → refs/<ticketID>/comment-<name>.md

   ## Remote Links
   <list of remote links with titles and URLs, or "None">

   ## Decisions & Architecture
   <any decisions extracted from conversation, or empty if none>
   ```

7. Write `todos.md`:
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

8. Save any reference material extracted from conversation to `refs/<taskID>/` folders (e.g., `refs/T2/designSpec.md`).

9. Print the TODO list and a summary of what was captured to the user.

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
- **"T3 done"** or **"check off T3"** → mark T3 as complete in `todos.md`, then commit (see Checking Off TODOs below)
- **"delete T3"** or **"remove T3"** → remove T3 (and any sub-items) from `todos.md`. Never delete checked-off TODOs unless the user explicitly asks.
- **"edit T3: <new description>"** → update the description text for T3 in `todos.md`, preserving its check state, ref links, and dependencies
- **"reorder T3 after T1"** or **"move T3 before T2"** → reorder the specified TODO in `todos.md`. Only top-level items can be reordered; sub-items stay under their parent.
- **"ref T3: <path>"** → add a `→ <path>` ref link to T3's line in `todos.md`. If T3 already has a ref link, replace it. The path should be relative to the ticket folder (e.g., `refs/T3/design.md`).
- **"break T3 into subtasks"** → ask what the subtasks should be, or infer from context, then create T3a, T3b, etc.
- **"context: <note>"** → append to the Decisions & Architecture section of `context.md`, then confirm: "Added to ticket context: <summary>"
- **Any other free-form text** → interpret the intent and act on the TODO list or context accordingly

## Ongoing Behavior During the Session

After initialization/resume, keep these behaviors active for the rest of the conversation:

### Checking Off TODOs
- When the user says they're done with a TODO or you complete work on one, update `todos.md` to check it off
- **After checking off a TODO, immediately create a git commit** for all staged and unstaged changes related to that TODO. Use a commit message that references the TODO ID and describes the completed work (e.g., `T3: Add authentication middleware`). This keeps each TODO's work in a discrete, reviewable commit.
- If there are no uncommitted changes when marking a TODO done (e.g., the user already committed), skip the commit step.
- If the user explicitly asks to batch commits or skip committing, respect that preference.

### Adding TODOs
- When the user asks to add items, or when a TODO clearly needs splitting, update `todos.md`
- Always assign the next sequential ID

### Reference Docs
- **Ticket-level refs** (`refs/<ticketID>/`): Jira comments, attachments, linked issue details — created during initialization
- **Task-level refs** (`refs/<taskID>/`): Artifacts produced while working on a TODO (API specs, design docs, research notes)
  - Example: `refs/T2/designSpec.md`, `refs/T3/apiResearch.md`, `refs/T1/migrationPlan.md`
- Link task refs from the TODO line: `- [x] T2: Write API spec → refs/T2/designSpec.md`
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
