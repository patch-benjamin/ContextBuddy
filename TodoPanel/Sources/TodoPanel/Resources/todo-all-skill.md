---
name: todo-all
description: Dump all ticket state — TODOs, context, and reference docs — into the current conversation for full context.
---

# /todo-all — Full Ticket Context Dump

You are loading the complete persistent state for a Jira ticket into your context. This reads ALL files from `.claude/tickets/<id>/` in the current project repo.

## Step 1: Find the Ticket ID

Try these in order:
1. Check if the user provided a ticket ID after `/todo-all` (e.g., `/todo-all APPS-1234`)
2. Check the current git branch name for an `APPS-\d+` pattern
3. Fall back to using the full branch name as the folder ID
4. If on `main` or `master` with no ticket identifiable, ask the user

Store the resolved ID for the rest of this flow.

## Step 2: Check if State Exists

Look for `.claude/tickets/<id>/` in the current project repo.

- **If the folder does not exist**, tell the user: "No ticket state found for `<id>`. Run `/todo` first to initialize."
- **If the folder exists**, proceed to Step 3.

## Step 3: Read and Print Everything

Read and print the contents of ALL files in `.claude/tickets/<id>/`:

1. **`context.md`** — Print under a "## Context" heading
2. **`todos.md`** — Print under a "## TODOs" heading
3. **`refs/`** — For each file in the `refs/` directory (recursively), print under a "## Refs" heading with the relative path as a subheading

Format the output clearly so all ticket state is visible in the conversation. This gives you full context to continue work on the ticket without needing to read files individually.
