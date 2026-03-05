# TEST-001 TODOs

- [x] T1: Set up project scaffold
- [ ] T2: Implement API client → refs/T2-api-spec.md
- [ ] T3: Build settings screen
  - [ ] T3a: Create header component
  - [ ] T3b: Add toggle controls
- [ ] T4: Write unit tests (needs: T2, T3)
- [ ] T5: TODO Functionality
  - [ ] T5a: different structure for todos - maybe a higherarchy of ids and then a list of IDs mapped to todos. then reorganizign will be easier. 
  - [ ] T5b: Ability to rightclick on a todo to copy ID. Maybe make the ID visible on the row and when to tap on an ID it copies it?
  - [ ] T5c: Abilty to have different states for a todo item: Ready for implementation, implemented
  - [ ] T5d: new skills for "todo-complete"? It would be nice to revisit these skills without considering the UI. From a skill-only flow, what would I expect to be able to do?
  - [ ] T5e: Restructure how refs work. Make the context.md file have a reference to the todo.md file and whenever a file is added to a TODO, it is also added to the context.md. That way any ticket can look at the context.md file and implmeent the todo without needing to traverse the folder strucutre. The context.md file is the source of all truth, but it remains succinct. Maybe even pull the jira ticket description out into it's own file that the context.md references. File refs shoudl still be associated with ticket IDs so Claude can smartly access the right ones. Maybe the todo.md is merged with the contex.md since the todos are the main thing here. Todos show up there and have a list of links for the jira ticket description and the ref files with their associated todo item ID.
- [ ] T6: TODO Functionality
