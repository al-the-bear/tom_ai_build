# TomSpecs: release cycles and the tooling behind them

Four documents on how products built with TomSpecs move through releases, how releases of different products depend on each other, and how the Tom AI extension for VS Code runs the work with AI agents. They build on each other, so read them in this order.

## 1. Release cycles and dependencies

[release_cycles_and_dependencies.md](release_cycles/release_cycles_and_dependencies.md)

The release model:

- every product keeps a stable Solution Blueprint and specification, with one project and release management (PRM) document per release;
- change sets have categories, and there are four release kinds: emergency, patch, minor and major;
- changes are taken in up to the end of Phase 3 and replayed after it;
- dependency changes on other products are filed early as one todo group per provider per release;
- they are needed by contract before Phase 4 and by implementation before Phase 7;
- a defect is closed by clarifying the requirement it violated.

## 2. Release cycle support in TomSpecs

[release_cycle_support_tomspecs.md](release_cycles/release_cycle_support_tomspecs.md)

What the TomSpecs process and tools need for the release model:

- one `tom_specs` process with paths for initial development, full changes, small changes and emergencies;
- the PRM document, and dependency changes embedded as todo YAML;
- the gate that always asks the user when a dependency is not yet agreed;
- the order in which it is built.

## 3. Working with AI agents as a team: what the Tom AI extension does today

[tomspecs_tooling_now.md](https://github.com/al-the-bear/tom_vscode/blob/main/articles/tomspecs_tooling/tomspecs_tooling_now.md)

The extension as it is today:

- the quest as a center of competence for a group of related projects;
- todos, the prompt queue with its todo walks, and blocked todos that line up the work of several quests without anyone watching;
- runs as parallel lanes, and processes with gates;
- guidelines and aspects chosen per prompt;
- the ways the user is asked and informed, and the management views.

## 4. What comes next: collaboration and execution

[tomspecs_tooling_cex.md](https://github.com/al-the-bear/tom_vscode/blob/main/articles/tomspecs_tooling/tomspecs_tooling_cex.md)

The extension's next stage, as the release model reshapes it:

- release todos that group the work of every quest a release needs, while the release process stays with the user;
- standing runs per quest, and processes that run as one queue item;
- branches and resource leases, messages between agents, deputies and review rounds;
- an issue flow owned by the quest.

All four documents carry diagrams; each diagram's SVG contains a text description and a Mermaid equivalent.
