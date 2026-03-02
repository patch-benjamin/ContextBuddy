# Visual Explainer Integration

> Implementation spec for adding HTML visualization support to ContextBuddy, powered by [nicobailon/visual-explainer](https://github.com/nicobailon/visual-explainer) (MIT licensed).

## What It Does

The visual-explainer skill teaches Claude to generate self-contained HTML pages (diagrams, architecture overviews, data tables, slide decks) instead of dumping ASCII into the terminal. It uses Mermaid.js for flowcharts, Chart.js for dashboards, CSS Grid for architecture, and styled HTML tables for data.

Output files go to `~/.agent/diagrams/` as standalone `.html` files with no external dependencies.

## Repo Structure (v0.4.3)

```
~/.claude/skills/visual-explainer/
├── SKILL.md                        # Full skill instructions for Claude
├── references/
│   ├── css-patterns.md             # Layouts, animations, theming
│   ├── libraries.md                # Mermaid, Chart.js, fonts
│   ├── responsive-nav.md           # Sticky table of contents
│   └── slide-patterns.md           # Slide engine, transitions
├── templates/
│   ├── architecture.html
│   ├── mermaid-flowchart.html
│   ├── data-table.html
│   └── slide-deck.html
└── prompts/
    ├── generate-web-diagram.md     # Main diagram generation
    ├── diff-review.md              # Visual diff comparison
    ├── plan-review.md              # Plan evaluation
    ├── project-recap.md            # Context snapshot
    ├── generate-visual-plan.md     # Feature implementation viz
    ├── generate-slides.md          # Slide deck generation
    └── fact-check.md               # Validate docs against code
```

## Feature: Install/Update Menu Item

### Behavior

- **Menu location**: App menu bar (e.g., under "Tools" or the app menu)
- **Label logic**:
  - If `~/.claude/skills/visual-explainer/` does NOT exist → "Install Visual Explainer"
  - If it exists → "Update Visual Explainer"
- **Install action**: `git clone https://github.com/nicobailon/visual-explainer.git ~/.claude/skills/visual-explainer`
- **Update action**: `git -C ~/.claude/skills/visual-explainer pull`
- **After install/update**: Copy a **custom prompt file** (bundled in the app, see below) to `~/.claude/commands/generate-web-diagram.md`, overwriting the upstream version that includes an `open` command we don't want.
- **Error handling**: Show an alert if git fails (e.g., no internet, git not installed)

### Custom Prompt File

We need our own version of the `generate-web-diagram.md` prompt that removes the `open` command from the delivery step. The upstream version tells Claude to run `open ~/.agent/diagrams/filename.html` which would launch the browser — we want Claude to just write the file and report the path, since our app will display it in a WebView.

Bundle this modified prompt in the app and copy it to `~/.claude/commands/` on install/update. This way the user can type `/generate-web-diagram` in Claude and it works without opening a browser.

The other prompt files (diff-review, plan-review, etc.) can be copied as-is from the cloned repo to `~/.claude/commands/`, OR we can skip them initially and only ship the main diagram one.

## Feature: Visualize Button

### Visibility

The button should only appear when ALL of these are true:

1. The skill is installed (`~/.claude/skills/visual-explainer/` exists)
2. There is a recent `.html` file in `~/.agent/diagrams/`
3. "Recent" = the file's modification date is **after the current tab's session started** (use the tab creation timestamp or session start time as the threshold)

### Location

In the tab bar area, similar to the existing audio toggle buttons — or as a small icon button near the terminal view.

### Behavior

1. Tapping the button swaps the terminal view for a WKWebView showing the most recent HTML file
2. Tapping again (or a "Back to Terminal" button) swaps back
3. The button could show a subtle badge/pulse when a NEW file is detected (file watcher fires)

## Feature: WebView Display

### Implementation

- Create a `VisualizationWebView` using `WKWebView` wrapped in `NSViewRepresentable`
- Load the HTML file from disk using `webView.loadFileURL(fileURL, allowingReadAccessTo: fileURL.deletingLastPathComponent())`
- The `allowingReadAccessTo` parameter lets the HTML reference sibling files if needed (it shouldn't since files are self-contained, but good practice)
- Place it in the same container as the terminal, toggled via a state bool

### File Watching

- Watch `~/.agent/diagrams/` using `DispatchSource.makeFileSystemObjectSource` with `.write` event on the directory
- When triggered, scan for the newest `.html` file by modification date
- Compare against the tab's session start time to filter stale files
- Update the button visibility and store the current file URL

### Directory Setup

- `~/.agent/diagrams/` may not exist yet — create it on app launch or first use if missing (the skill expects it to exist)

## Architecture Notes

### New Files Needed

- `VisualizationWebView.swift` — WKWebView NSViewRepresentable wrapper
- `VisualExplainerManager.swift` — Handles install/update, directory watching, file detection, installed-state checks
- Custom prompt file resource — Modified `generate-web-diagram.md` bundled in the app

### Modified Files

- `TabContainerView.swift` — Add visualize button to tab bar, add WebView overlay/swap logic
- `WindowState.swift` or tab state — Add `isShowingVisualization` toggle, `currentVisualizationURL` property
- App menu definition — Add "Install/Update Visual Explainer" menu item

### Key Paths

| Path | Purpose |
|------|---------|
| `~/.claude/skills/visual-explainer/` | Cloned skill repo |
| `~/.claude/commands/generate-web-diagram.md` | Custom prompt (our modified version) |
| `~/.agent/diagrams/` | Output directory for generated HTML |

## Open Questions for Implementation Time

- Should we copy ALL prompt files to `~/.claude/commands/` or just `generate-web-diagram.md`?
- Do we want a keyboard shortcut to toggle the visualization view?
- Should the WebView support back/forward navigation (for HTML files with internal links)?
- Should we persist the "last viewed visualization" path so it survives tab restoration?
