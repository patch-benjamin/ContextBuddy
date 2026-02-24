# TODO

> **Workflow rule:** Whenever this file is updated, also update `projectDirective.md` with any necessary changes to reflect new or modified requirements. If a new TODO item conflicts with or contradicts existing directives, ask the user clarifying questions before making any changes to either file.

## Prompts

1. ~~Font sizes should be adjustable. Cmd+ and Cmd- should adjust the font size.~~
2. ~~The sub-titles of each context row in the context list when creating a new tab should be color coded to easily distinguish between them. Date should be one color, context left should be another, and branch should be another.~~
3. ~~When loading a context it doesn't appear to be completely scrollable. It appears to stop several pages worth of scrolling up rather than allowing me to scroll all the way to the beginning of that context.~~
4. ~~**Window & Tab State Restoration** — On quit, re-open all windows/folders with their tabs and resumed sessions.~~
5. ~~Add a text entry view at the bottom of the terminal view for writing longer messages. Include an expand/collapse button in the bottom right to toggle it. The text view should be vertically resizable by dragging its top edge. A submit button should take the text and paste it into Claude.~~
6. ~~Only show the close-tab confirmation alert if the tab has an active Claude session. If no session is running, close the tab silently.~~
7. ~~Allow folder drag and drop when a new window is created.~~
8. ~~Show a list of suggested folders when creating a new window — folders that already have Claude sessions on your computer.~~
9. ~~Hide the tab bar when there is only one tab. Support Cmd+T to create a new tab, and add a "New Tab" option in the File menu.~~
10. ~~Allow rows on the recents list in the new window view to be deleted.~~
11. ~~When the bottom text entry bar is opened, immediately focus the text field. Enter should submit, but Shift+Enter and Ctrl+Enter should insert a newline instead.~~
12. ~~Add a keyboard shortcut to open/focus the bottom text entry field.~~
13. ~~After a context is loaded, automatically focus the terminal so the user can start typing immediately without clicking into it.~~
14. ~~When the bottom text field is dismissed, return focus to the terminal.~~
15. ~~When the bottom text field is opened, focus it immediately.~~
16. ~~Whenever a tab becomes visible, a window becomes focused, or a tab becomes selected, automatically focus the active input for that tab. If the bottom text field is open, focus it; otherwise focus the terminal view. The user should always be able to start typing immediately without clicking.~~
17. ~~When the bottom text field is dismissed, paste its contents into the terminal (Claude) but do not submit it.~~
18. ~~When the bottom text field is opened, grab the current in-progress text from the terminal and populate it into the text field, then clear it from the terminal. The draft text should only ever exist in one place — either the terminal or the text field — and transfer seamlessly when toggling between them.~~
19. ~~Make tab titles more descriptive so you can easily see what context each tab is currently in.~~
20. ~~Add a visible grab bar at the top of the bottom text field to make it easier to drag and adjust its height.~~
21. ~~When hovering over a tab, show a tooltip with the same context details displayed under entries in the new-tab context history list.~~
22. ~~If the bottom text area is dragged down small enough, collapse it into a single-line inline text field positioned between the collapse button (left) and the send button (right).~~
23. Allow renaming tab names, and persist custom names across app launches.
24. Allow hiding recently opened contexts from the new-tab context list. Hidden contexts should still be visible when viewing all contexts.
25. ~~When viewing all sessions in the new-tab view, don't take up the full width of the available space.~~
26. ~~Context rows in the recent sessions list should show two lines of message content: the first message of the context on top, and the last message (currently shown) below it. The rest of the row stays the same.~~
27. ~~When hovering over a context row in the recent sessions list, show a tooltip with the context identifier and all the metadata displayed at the bottom of the row.~~
28. Tabs should be reorderable by dragging them left or right.
29. **Terminal scrolling during command execution** — The terminal view cannot be scrolled while Claude is actively executing commands. Investigate whether this is a bug in how we're using the terminal view (e.g., aggressive redrawing or scroll-position resets on output). The ideal fix is to make the terminal natively support scrolling during output. If that's not feasible, explore creative workarounds such as freezing a snapshot of the visible content when the user scrolls, or decoupling the scroll position from new output until the user scrolls back to the bottom.
