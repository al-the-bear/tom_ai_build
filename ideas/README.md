# TomSpecs: release cycles and the tooling behind them

Two documents on how products built with TomSpecs move through releases, how releases of different products depend on each other, and how the Tom AI extension for VS Code runs the work with AI agents. Read the release model first, then how the extension carries it.

## 1. Release cycles: how a specified application lives

[tom_specs_release_cycles.md](../tom_specs_model/doc/tom_specs_release_cycles.md)

The authority for the release model:

- every release of a product has its own release folder in the product folder, holding its whole working state: its documents and its release document (`PRM`);
- a release is one change set run once; change items have categories, and a release is of a kind: initial, emergency, patch, minor or major;
- candidates are collected per product and taken into a release's change set at its planning;
- release change marks and change reports record what each review round and release changed;
- releases of several lines run in parallel: another line's release is taken in up to the end of Phase 3 and replayed after it;
- changes needed from other products are filed early as dependency changes, needed by contract before Phase 4 and by implementation before Phase 7;
- a defect is closed through the specification, by clarifying the requirement it violated;
- the release paths of the `tom_specs` process (initial development, full, short, emergency, the release phase), what runs on its own, and how the extension carries releases.

## 2. Working with AI agents as a team: what the Tom AI extension does

[tomspecs_tooling_now.md](https://github.com/al-the-bear/tom_vscode/blob/main/articles/tomspecs_tooling/tomspecs_tooling_now.md)

The extension as it is:

- the quest as a center of competence for a group of related projects, kept current by its quest keeper;
- todos, the prompt queue with its todo walks, and blocked todos that line up the work of several quests without anyone watching;
- standing runs and release lanes, processes with gates, and processes that run as one queue item;
- guidelines and aspects chosen per prompt;
- resource leases, release branches, messages between agents, deputies and review rounds;
- releases: the release paths of `tom_specs`, the release start, release todos with partner quests, candidates and release planning, the issue flow, and the release views;
- the ways the user is asked and informed, and the management views.

Both documents carry diagrams; each diagram's SVG contains a text description and a Mermaid equivalent.
