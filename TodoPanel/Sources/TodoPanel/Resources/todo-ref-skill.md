---
name: todo-ref
description: Save a conversation artifact (design, spec, decision, research) to a TODO's reference docs and update its ref link.
---

# /todo-ref — Save Artifact to Refs

You are saving an artifact produced during this conversation to the persistent reference docs for a TODO item. This links the artifact to the TODO so future contexts can find it.

## Step 1: Find the Ticket ID

Try these in order:
1. Check if the user provided a ticket ID after `/todo-ref` (e.g., `/todo-ref APPS-1234 T3`)
2. Check the current git branch name for an `APPS-\d+` pattern
3. Fall back to using the full branch name as the folder ID
4. If on `main` or `master` with no ticket identifiable, ask the user

Store the resolved ID for the rest of this flow.

## Step 2: Check if State Exists

Look for `.claude/tickets/<id>/todos.md` in the current project repo.

- **If it does not exist**, tell the user: "No ticket state found for `<id>`. Run `/todo` first to initialize."
- **If it exists**, read `todos.md` to get the current TODO list.

## Step 3: Identify the Target TODO and Content

Parse the user's input to determine:
1. **Which TODO** the artifact belongs to (e.g., `T3`). If not specified, ask.
2. **What content** to save. Look for:
   - Explicit content provided after the command (e.g., `/todo-ref T3 <content>`)
   - The most recent substantial artifact in the conversation — a design doc, spec, decision summary, API research, brainstorm output, etc.
   - If ambiguous, ask the user what to save.
3. **A filename** for the artifact. If not provided, infer a short descriptive kebab-case name from the content (e.g., `design.md`, `api-spec.md`, `brainstorm-output.md`).

## Step 4: Save the Artifact

1. Create the refs directory if needed: `.claude/tickets/<id>/refs/`
2. Save the content to: `.claude/tickets/<id>/refs/<taskID>/<filename>`
   - Example: `.claude/tickets/APPS-1234/refs/T3/design.md`
   - Use the nested `refs/<taskID>/` pattern for task-specific artifacts
3. Format the content as clean markdown — strip any conversation artifacts, keep just the substance.

## Step 5: Update the TODO Line

1. Read `todos.md`
2. Find the line for the target TODO (e.g., `T3`)
3. Add or update the ref link: `→ refs/<taskID>/<filename>`
   - If the TODO already has a ref link, append the new one: `→ refs/T3/design.md, refs/T3/api-spec.md`
   - Keep the check state and description unchanged
4. Write back `todos.md`

## Step 6: Confirm

Print a summary:
- What was saved and where (the refs path)
- Which TODO was updated with the link
- A brief content preview (first 2-3 lines or a one-sentence summary)

## Examples

```
/todo-ref T3
→ Saves the most recent artifact from conversation to refs/T3/<inferred-name>.md

/todo-ref T3 design
→ Saves to refs/T3/design.md

/todo-ref T2 api-spec
→ Saves to refs/T2/api-spec.md
```

## Important Rules

- ALWAYS read `todos.md` from disk before updating — another context may have changed it.
- If the TODO doesn't exist in `todos.md`, warn the user and ask if they want to create it.
- Keep filenames short, descriptive, and kebab-case.
- Strip conversation noise from saved content — the ref should read like a standalone document.
- Multiple refs per TODO are fine. Use comma-separated links on the TODO line.
