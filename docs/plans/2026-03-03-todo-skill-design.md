# /todo Skill — Persistent Ticket State Across Contexts

## Problem

Working on a Jira ticket across multiple Claude Code contexts requires re-explaining the ticket, what's done, and what's left every time. Keeping one context open gets expensive. There's no persistent state between contexts.

## Solution

A `/todo` slash command that maintains a disk-backed ticket state in `.claude/tickets/<id>/`. Each context reads from and writes to these files. No context needs to talk to another — the files are the source of truth.

## Folder Structure

```
.claude/tickets/APPS-1234/
    context.md              # Jira description + decisions + architecture + preferences
    todos.md                # Structured TODO list with IDs
    refs/                   # Reference docs and TODO result artifacts
        T2-api-spec.md      # Output of TODO T2, input for T3
        endpoint-models.md  # Any other cached reference
```

Location: inside the project repo, gitignored.

## TODO Format

```markdown
# APPS-1234 TODOs

- [x] T1: Verify API endpoint returns expected data → refs/T1-api-spec.md
- [ ] T2: Create Codable models for response (needs: T1)
  - [x] T2a: User model
  - [ ] T2b: Permissions model
- [ ] T3: Build settings screen (reusable components)
- [ ] T4: Write unit tests
```

- IDs are sequential: T1, T2, T3. Sub-items: T2a, T2b.
- `→ refs/filename.md` links a result artifact produced by that TODO
- `(needs: T1)` marks a dependency
- Checked items stay in place (not moved) to preserve ordering and context

## Command Behavior

### Invocation: `/todo`

Single command, two modes based on whether state exists.

### Finding the ticket ID

1. Check current branch name for `APPS-\d+` pattern
2. Fall back to recent conversation context
3. Fall back to using the branch name as the folder name
4. If nothing works, ask the user

### Initialize (no folder exists)

1. Detect ticket ID
2. Create `.claude/tickets/<id>/` and `refs/` subfolder
3. Fetch Jira ticket via Atlassian MCP (cloudId: `bccd12e8-c3d2-4faf-ab57-85e64ea4daec`)
4. Extract acceptance criteria — one TODO per AC item, keep it simple
5. Write `context.md` with Jira ticket description
6. Write `todos.md` with generated list
7. Add `.claude/tickets/` to `.gitignore` if not already present
8. Print the TODO list

### Resume (folder exists)

1. Detect ticket ID, find existing folder
2. Read `todos.md`, `context.md`
3. Print current state: what's done, what's remaining
4. Ready to work

### Inline actions

The user can pass instructions after `/todo`:

- `/todo` — print current state
- `/todo add: research caching approach` — add a TODO item
- `/todo T3 done` — check off T3
- `/todo break T3 into subtasks` — refine TODO into sub-items
- `/todo context: prefer MVVM pattern` — append to context.md, confirm addition
- Free-form is fine — Claude interprets intent from the message

## During Work

- **Checking off TODOs**: when the user says they're done with one, or on commit
- **Adding TODOs**: when the user requests, or when a TODO clearly needs splitting
- **Reference docs**: when a TODO produces an artifact (API spec, design notes), save to `refs/` and link from the TODO line
- **Context updates**: when the user says something that applies broadly across TODOs, add to `context.md` and notify: "Added to ticket context: [summary]"

## Multi-Context Workflow

### Simple path
1. `/todo` — see list
2. Work on a TODO, commit, it gets checked off
3. Context gets expensive — kill it
4. New context, `/todo` — pick up where you left off

### Coordinator path
1. `/todo` in a coordinator context — refine TODOs, add context
2. Open separate contexts for specific TODOs
3. Sub-contexts run `/todo`, work on their assigned TODO, commit
4. State updates on disk, visible to any context that reads the files

### Conflicts
Two contexts shouldn't normally edit the same TODO. If they do, it's just markdown — easy to reconcile manually. No conflict resolution needed.

## Implementation Plan

1. Create `~/.claude/commands/todo.md` slash command
2. Add `.claude/tickets/` to project `.gitignore`
3. Test: initialize from a branch with APPS-#### pattern
4. Test: resume from existing folder
5. Test: inline actions (add, check off, break up, add context)
