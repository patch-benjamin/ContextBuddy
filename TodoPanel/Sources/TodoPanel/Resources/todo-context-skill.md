---
name: todo-context
description: Read or append to the current ticket's context.md. Use to view decisions/architecture or add notes.
---

# /todo-context — Ticket Context

You are viewing or updating the persistent context for a Jira ticket. The state lives on disk at `.claude/tickets/<id>/context.md` in the current project repo.

## Step 1: Find the Ticket ID

Try these in order:
1. Check if the user provided a ticket ID or arguments after `/todo-context` (e.g., `/todo-context APPS-1234`)
2. Check the current git branch name for an `APPS-\d+` pattern
3. Fall back to using the full branch name as the folder ID
4. If on `main` or `master` with no ticket identifiable, ask the user

Store the resolved ID for the rest of this flow.

## Step 2: Read Context

Read `.claude/tickets/<id>/context.md` from the current project repo.

- **If the file does not exist**, tell the user: "No ticket state found for `<id>`. Run `/todo` first to initialize."
- **If the file exists**, print its full contents.

## Step 3: Handle Appended Text

If the user included additional text after the command:

- **"add: <note>"** or any free-form text after the ticket ID → append the note to the **Decisions & Architecture** section of `context.md`, then confirm: "Added to ticket context: <summary>"
- **No extra text** → just print the context (Step 2 output)
