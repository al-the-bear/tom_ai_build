// The POM runtime state, part one: the quest configuration layers, the legacy process-state files, release-todo runs
// and partner placements (04a_agkit5). The running-state concepts are written with `WriteMode.lockedRevision`: under
// the lock file, a content-hash revision check, an atomic write (decision DP-part-ts-api-4); the legacy process-state
// files are a migration input, rewritten whole.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

// The quest's extension configuration: two section documents in the quest's `config/` folder, the quest layer
// `extension_config.<quest>.yaml` (every host) and the host layer `extension_config.<host>.<quest>.yaml` (one host).
// Both are written by the VS Code extension's extensionConfigStore (src/managers/extensionConfigStore.ts) through
// lockedConfigWrite.ts: the lock `<real file>.lock` (stale after 5 s), a re-read under it, an atomic write (temporary
// file and rename); the YAML is stringified again, so comments are not kept.
//
// Two record classes, not one with two named locations: the layers share the sections `telegram`, `mcpServer` and
// `config` (one class each, below), but `aspectGuidelines` has another shape in each layer (aspect choices in the
// quest file, the window's and chat panels' choices in the host file), and seven sections of the quest file and two
// of the host file never appear in the other.

/// The quest's Telegram bot settings, a section of both layers (handlers/telegram-config.ts). The effective settings
/// are the quest layer's overlaid with the host layer's. `enabled`, `autostart` and `botTokenEnv` are this host's:
/// they live in the host layer only (a write into the quest layer is refused); the others are normally the quest's
/// and may be overridden for one host. The runtime-resolved bot token is never written.
@Open()
class QuestTelegramSettings {
  /// Whether this host runs the quest's bot (host layer only).
  bool? enabled;

  /// Whether this host starts the bot when the window opens (host layer only).
  bool? autostart;

  /// The environment variable holding the bot token, never the token itself (host layer only).
  String? botTokenEnv;

  /// The chat the bot writes to; also an allowed user.
  int? defaultChatId;

  /// The Telegram users whose messages the bot accepts, besides the chat id.
  List<int>? allowedUserIds;

  /// How often the bot asks Telegram for new messages, in milliseconds.
  @Field(minimum: 0)
  int? pollIntervalMs;
}

/// The quest's standalone MCP server settings (utils/sendToChatConfig.ts `McpServerConfig`), a section of both
/// layers: the host layer's fields win over the quest layer's. `autostart` is this host's and lives in the host layer
/// only (it is stripped from the quest layer).
@Open()
class QuestMcpServerSettings {
  /// Whether the quest has an MCP server.
  bool? enabled;

  /// Whether this host starts the MCP server when the window opens (host layer only).
  bool? autostart;

  /// The address the server listens on (`0.0.0.0`: every interface).
  String? host;

  /// The first port tried; the next free one is taken when it is in use.
  @Field(minimum: 1, maximum: 65535)
  int? basePort;

  /// The environment variable holding the inbound bearer token, never the token itself.
  String? apiKeyEnv;

  /// Offer the writing tools also to clients without the bearer token.
  bool? allowWriteWithoutAuth;

  /// The networks (CIDR ranges or single addresses) a client without the API key is served from besides this
  /// machine; replaces the workspace configuration's `mcpServer.keylessNetworks`.
  List<String>? keylessNetworks;

  /// Which tools the server offers: all, the read-only ones, or the list of enabled tools.
  @Field(values: ['all', 'readonly', 'custom'])
  String? toolsMode;

  /// Older form of `toolsMode`, kept for older extension builds: true offers all tools, false the enabled tools.
  bool? toolsEnabled;

  /// The tools offered when `toolsMode` is `custom`.
  @Field(itemMinLength: 1)
  List<String>? enabledTools;
}

/// The lease switch of the queue for this quest (configuration key `leases`).
class QuestConfigLeases {
  /// With it on, a todo's resources are claimed before its work is sent; off, they are only checked.
  bool? enabled;
}

/// The review settings for this quest (configuration key `review`).
@Open()
class QuestConfigReview {
  /// Whether work is reviewed.
  @Field(values: ['review', 'no_review', 'default'])
  String? setting;

  /// The current user's member id in the review teams of TomSpecs documents.
  String? memberId;
}

/// The history compaction settings for this quest (configuration key `compaction`). The compaction and memory
/// extraction models are the workspace's alone: a quest layer that sets them is ignored for those keys.
@Open()
class QuestConfigCompaction {
  /// Switches the background build of the quest history and its memory extraction off.
  bool? disabled;
}

/// The release master's settings for this quest (configuration key `releaseMaster`).
class QuestConfigReleaseMaster {
  /// The interval of the release master's quiet check, in minutes; 0 off.
  @Field(minimum: 0)
  num? quietCheckMinutes;

  /// How long a nightly dependency question waits for an answer, in minutes; 0 writes the question at once.
  @Field(minimum: 0)
  num? dependencyAskNightMinutes;
}

/// The what-changed prompts the quest keeper gets for this quest (configuration key `questKeeperNotifications`): the
/// master switch and one switch per trigger.
class QuestConfigWhatChanged {
  /// The master switch.
  bool? enabled;

  /// A todo was finished.
  bool? finishedTodo;

  /// A group was finished.
  bool? finishedGroup;

  /// A release phase was finished.
  bool? releasePhaseFinished;

  /// A release was tagged.
  bool? releaseTagged;

  /// A branch was merged.
  bool? merge;
}

/// The quest layer of the extension configuration, section `config`: keys of `tom_vscode_extension.json` that apply
/// to this quest (quest file) or to this quest on this host (host file), merged after the workspace layer — objects
/// key by key, lists and scalars replacing (utils/questConfigLayer.ts). Any key of that file may appear; the typed
/// ones are those the extension reads from the quest layer.
@Open()
class QuestConfigOverlay {
  /// The lease switch.
  QuestConfigLeases? leases;

  /// The review settings.
  QuestConfigReview? review;

  /// The history compaction settings.
  QuestConfigCompaction? compaction;

  /// The release master's settings.
  QuestConfigReleaseMaster? releaseMaster;

  /// The what-changed prompts to the quest keeper.
  QuestConfigWhatChanged? questKeeperNotifications;
}

/// Who answers an agent's ask raised while a process runs in the queue, when the user does not (utils/deputySetting.ts).
@When.equals('who', 'user', then: [Require.absent('afterMinutes')])
class QuestDeputySetting {
  /// `user` waits for the user; a deputy takes over after `afterMinutes`.
  @Field(required: true, values: ['user', 'judge', 'coordinator', 'questKeeper'])
  String who = 'user';

  /// With a deputy: the minutes before it takes over (one of 0, 1, 3, 5, 15, 30, 60, 120); 0 at once.
  @Field(minimum: 0, maximum: 120)
  int? afterMinutes;
}

/// The quest's work type: the process that runs a queued todo, a queued prompt and a chat prompt, a process id or
/// `none` per category (utils/workType.ts).
class QuestWorkTypeSettings {
  /// The process that runs a queued todo, or `none`.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? todo;

  /// The process that runs a queued prompt, or `none`.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? queuedPrompt;

  /// The process that runs a chat prompt, or `none`.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? chatPrompt;
}

/// How long the asking tools block the queue waiting for an answer, and the reply sent when that wait runs out
/// (services/chatQuestionsConfig.ts). The host layer of this setting is the separate file
/// `chat-questions.<host>.<quest>.yaml`, not the host configuration file.
class QuestChatQuestionsSettings {
  /// How long an ask may block the queue, in minutes; 0 waits until the user answers.
  @Field(minimum: 0)
  int? maxWaitMinutes;

  /// The answer an ask gets when its wait runs out.
  @Field(mediaType: 'text/markdown')
  String? fallbackPrompt;
}

/// The quest's extension configuration, the same on every host: a section document, each subsystem owning one
/// top-level section; sections the reader does not know are preserved (managers/extensionConfigStore.ts).
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('quests/{quest}/config/extension_config.{quest}.yaml')
@WriteDiscipline(WriteMode.lockedRevision)
@Open()
class QuestExtensionConfig {
  /// The quest layer of the extension configuration: keys of `tom_vscode_extension.json` for this quest.
  QuestConfigOverlay? config;

  /// The older place of the quest's compaction settings; moved into `config.compaction` on first access.
  QuestConfigCompaction? compaction;

  /// The quest's Telegram settings shared by every host (the chat id, the allowed users, the poll interval).
  QuestTelegramSettings? telegram;

  /// The quest's MCP server settings shared by every host (everything but `autostart`).
  QuestMcpServerSettings? mcpServer;

  /// The asking tools' wait and fallback reply.
  QuestChatQuestionsSettings? chatQuestions;

  /// The quest default's aspect guideline choices: aspect → a choice, a list of choices (replacing the levels below),
  /// a list with "+" on every entry (adding to them), or `remove`.
  @Field(keyPattern: r'^[^/\n\r]+$')
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1))])
  Map<String, Object>? aspectGuidelines;

  /// The quest's work type per category.
  QuestWorkTypeSettings? workType;

  /// The quest's revisioning mode: where a unit's code is worked on.
  @Field(key: 'revisioning_mode', values: ['main', 'releasebranch-strict', 'releasebranch-free'])
  String? revisioningMode;

  /// The quest's default resources, in the resource notation: the last step of the resource lookup.
  @Field(pattern: r'^(git|git-release|named)://.+$')
  List<String>? defaultResources;

  /// The quest's deputy setting: a deputy setting object, or (an older form, still read) the `who` alone.
  @OneOf([QuestDeputySetting, Shape.string(pattern: r'^(user|judge|coordinator|questKeeper)$')])
  Object? deputy;

  /// The workspace folder the quest was last opened in, relative to the Tom root in posix form (`.` the root itself).
  @Field(pattern: r'^(\.|[A-Za-z0-9_][A-Za-z0-9_./-]*)$')
  String? workspaceFolder;
}

/// The chat panels' sticky aspect choices on this host.
class QuestHostAspectChatChoices {
  /// The Anthropic chat panel's choices, in the level format.
  @Field(keyPattern: r'^[^/\n\r]+$')
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1))])
  Map<String, Object>? anthropic;
}

/// This host's aspect guideline choices for the quest (services/aspectChoiceLevels.ts): the window level and the chat
/// panels' sticky choices.
class QuestHostAspectChoices {
  /// The window level's choices, in the level format: aspect → a choice, a list of choices, a list with "+" on every
  /// entry, or `remove`.
  @Field(keyPattern: r'^[^/\n\r]+$')
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1))])
  Map<String, Object>? window;

  /// The chat panels' choices.
  QuestHostAspectChatChoices? chat;
}

/// This host's CLI server settings for the quest.
class QuestHostCliServerSettings {
  /// Whether the CLI server starts when the window opens.
  bool? autostart;
}

/// The marker that the quest keeper's heartbeat timer group was written on this host (services/questKeeperHeartbeat.ts).
class QuestHostHeartbeatSetup {
  /// When the heartbeat group was written.
  @Field(required: true, type: 'date-time')
  String groupWritten = '';
}

/// One host's extension configuration of the quest: the machine-specific sections (bot token variable, server
/// autostart, the heartbeat marker, the window's choices) and this host's overrides of the quest layer. The host slug
/// in the name keeps the hosts apart in the shared, versioned `_ai` clone.
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('quests/{quest}/config/extension_config.{host}.{quest}.yaml')
@WriteDiscipline(WriteMode.lockedRevision)
@Open()
class QuestHostExtensionConfig {
  /// The quest layer of the extension configuration for this host: keys of `tom_vscode_extension.json`.
  QuestConfigOverlay? config;

  /// This host's Telegram settings (`enabled`, `autostart`, `botTokenEnv`, and overrides of the quest's).
  QuestTelegramSettings? telegram;

  /// This host's CLI server settings.
  QuestHostCliServerSettings? cliServer;

  /// This host's MCP server settings (`autostart`, and overrides of the quest's).
  QuestMcpServerSettings? mcpServer;

  /// The quest keeper's heartbeat setup marker.
  QuestHostHeartbeatSetup? questKeeperHeartbeatSetup;

  /// This host's aspect guideline choices.
  QuestHostAspectChoices? aspectGuidelines;
}

// The run state files of the old process engine, kept in the quest's `config/migrated/` folder. The format version 14
// step `process-state-into-todos` of the `_ai` format migration (src/utils/processStateMigration.ts) moved each
// `config/process-state.<quest>[.<run>].yaml` there with `fs.renameSync`, after copying a process it named into a
// todo's `processes` entry; nothing writes them again. A level here has the same form as one level of a todo
// process entry's `position` (src/utils/processDefinition.ts `levelRecord` / `parseLevel`).

/// A position inside a phase: phase, step and sub-step with their iterations.
class LegacyProcessStatePosition {
  /// The phase id.
  @Field(required: true)
  String phase = '';

  /// The phase's iteration.
  @Field(required: true, minimum: 1, defaultValue: 1)
  int phaseIteration = 1;

  /// The step id.
  @Field(required: true)
  String step = '';

  /// The step's iteration.
  @Field(required: true, minimum: 1, defaultValue: 1)
  int stepIteration = 1;

  /// The sub-step id; empty for none.
  String? substep;

  /// The sub-step's iteration.
  @Field(minimum: 1, defaultValue: 1)
  int? substepIteration;
}

/// The iterations of the steps of one phase iteration.
class LegacyProcessStateStepIterations {
  /// The phase the counts are of.
  @Field(required: true)
  String phase = '';

  /// The phase's iteration the counts are of.
  @Field(minimum: 1, defaultValue: 1)
  int? phaseIteration;

  /// Step id → how often it ran.
  @Field(required: true)
  Map<String, int> steps = {};
}

/// One end of a jump a decision step made.
class LegacyProcessStateJumpEnd {
  /// The phase id.
  @Field(required: true)
  String phase = '';

  /// The phase's iteration.
  @Field(minimum: 1, defaultValue: 1)
  int? phaseIteration;

  /// The step id.
  @Field(required: true)
  String step = '';

  /// The step's iteration.
  @Field(minimum: 1, defaultValue: 1)
  int? stepIteration;
}

/// A jump a decision step made.
class LegacyProcessStateJump {
  /// Where it jumped from.
  @Field(required: true)
  LegacyProcessStateJumpEnd from = LegacyProcessStateJumpEnd();

  /// Where it jumped to.
  @Field(required: true)
  LegacyProcessStateJumpEnd to = LegacyProcessStateJumpEnd();

  /// The decision's option taken.
  String? label;

  /// Why.
  String? reason;

  /// Who made it.
  @Field(values: ['condition', 'agent', 'user'])
  String? by;

  /// When.
  @Field(type: 'date-time')
  String? at;
}

/// A phase on the way to the current one.
class LegacyProcessStatePathEntry {
  /// The phase id.
  @Field(required: true)
  String phase = '';

  /// The phase's iteration.
  @Field(minimum: 1, defaultValue: 1)
  int? phaseIteration;
}

/// The decision a decision step took, pending its move.
class LegacyProcessStateDecide {
  /// The index of the target chosen.
  @Field(required: true, minimum: 0)
  int target = 0;

  /// Why.
  String? reason;
}

/// How a nested level (a subprocess or branch) was started.
class LegacyProcessStateNested {
  /// A subprocess hands a result back, a branch nothing.
  @Field(required: true, values: ['subprocess', 'branch'])
  String kind = 'subprocess';

  /// What the starting step does when the level ends.
  @Field(values: ['ask', 'go-on', 'run-again'])
  String? followUp;

  /// When it started.
  @Field(type: 'date-time')
  String? startedAt;
}

/// How the nested level above this one ended.
class LegacyProcessStateNestedEnded {
  /// The process that ended.
  @Field(required: true)
  String process = '';

  /// A subprocess or a branch.
  @Field(required: true, values: ['subprocess', 'branch'])
  String kind = 'subprocess';

  /// How it ended.
  @Field(values: ['finished', 'aborted'])
  String? outcome;
}

/// A subprocess the step suggested.
class LegacyProcessStateSuggestion {
  /// A subprocess or a branch.
  @Field(required: true, values: ['subprocess', 'branch'])
  String kind = 'subprocess';

  /// The process suggested.
  @Field(required: true)
  String process = '';

  /// Why.
  String? reason;

  /// The follow-up recommended for the step.
  @Field(values: ['ask', 'go-on', 'run-again'])
  String? followUp;

  /// When.
  @Field(type: 'date-time')
  String? at;
}

/// The move the suggestions wait for.
class LegacyProcessStateSuggestionsDue {
  /// The kind of move.
  @Field(
    required: true,
    values: [
      'proceed',
      'finish',
      'repeat',
      'gate-passed',
      'gate-failed',
      'finish-process',
      'follow-up',
      'skip',
      'leave-out',
      'back',
      'back-phase',
      'phase-start',
      'jump',
    ],
  )
  String kind = 'proceed';

  /// The level it moves.
  @Field(values: ['phase', 'step', 'substep'])
  String? level;

  /// The move's label.
  String? label;
}

/// A subprocess or branch started from this level, and how it ended.
class LegacyProcessStateNestedRun {
  /// The process started.
  @Field(required: true)
  String process = '';

  /// A subprocess or a branch.
  @Field(values: ['subprocess', 'branch'])
  String? kind;

  /// The position of the level it was started from.
  LegacyProcessStatePosition? from;

  /// When it started.
  @Field(type: 'date-time')
  String? startedAt;

  /// When it ended.
  @Field(type: 'date-time')
  String? endedAt;

  /// How it ended.
  @Field(values: ['finished', 'aborted'])
  String? outcome;

  /// The follow-up chosen.
  @Field(values: ['ask', 'go-on', 'run-again'])
  String? followUp;

  /// Where the level stood when it ended.
  LegacyProcessStatePosition? left;

  /// The outputs it handed back (a finished subprocess).
  Map<String, String>? outputs;
}

/// A phase or step left out because its condition did not hold.
class LegacyProcessStateSkip {
  /// The phase id.
  @Field(required: true)
  String phase = '';

  /// The phase's iteration.
  @Field(minimum: 1, defaultValue: 1)
  int? phaseIteration;

  /// The step id, when a step was left out.
  String? step;

  /// Why.
  String? reason;

  /// Who left it out.
  @Field(values: ['condition', 'user', 'agent'])
  String? by;

  /// When.
  @Field(type: 'date-time')
  String? at;
}

/// The running phase or step an agent judged to leave out.
class LegacyProcessStateLeaveOut {
  /// The level left out.
  @Field(required: true, values: ['phase', 'step'])
  String level = 'step';

  /// Why its condition does not hold.
  String? reason;
}

/// Where the level came from by a follow-up switch.
class LegacyProcessStateOrigin {
  /// The process it came from.
  @Field(required: true)
  String process = '';

  /// The phase it came from.
  @Field(required: true)
  String phase = '';

  /// The phase's iteration.
  @Field(minimum: 1, defaultValue: 1)
  int? phaseIteration;

  /// The step it came from.
  String? step;

  /// The step's iteration.
  @Field(minimum: 1, defaultValue: 1)
  int? stepIteration;

  /// The level of the follow-up.
  @Field(values: ['process', 'phase', 'step'])
  String? level;

  /// When.
  @Field(type: 'date-time')
  String? at;

  /// The chat variables carried, name → value.
  Map<String, String>? carried;

  /// The call context, name → text.
  Map<String, String>? context;
}

/// One level of a process stack: a process position with its iterations and records.
class LegacyProcessStateLevel {
  /// The process id; empty for no process.
  @Field(required: true)
  String process = '';

  /// The phase id; empty at no position.
  @Field(required: true)
  String phase = '';

  /// The phase's iteration.
  @Field(required: true, minimum: 1, defaultValue: 1)
  int phaseIteration = 1;

  /// The step id.
  @Field(required: true)
  String step = '';

  /// The step's iteration.
  @Field(required: true, minimum: 1, defaultValue: 1)
  int stepIteration = 1;

  /// The sub-step id; empty for none.
  @Field(required: true)
  String substep = '';

  /// The sub-step's iteration.
  @Field(required: true, minimum: 1, defaultValue: 1)
  int substepIteration = 1;

  /// The position is the process's end.
  bool? completed;

  /// The step is a decision taken (an older file writes `ran`).
  bool? decision;

  /// The step iterations of the current phase iteration.
  LegacyProcessStateStepIterations? stepIterations;

  /// Phase id → its iteration count.
  Map<String, int>? phaseIterations;

  /// The jumps decision steps made, the newest last.
  List<LegacyProcessStateJump>? jumps;

  /// The phases on the way to the current one.
  List<LegacyProcessStatePathEntry>? phasePath;

  /// A decision pending its move.
  LegacyProcessStateDecide? decide;

  /// How this level was started, when it is nested.
  LegacyProcessStateNested? nested;

  /// How the level above it ended.
  LegacyProcessStateNestedEnded? nestedEnded;

  /// The level's inputs, name → text.
  Map<String, String>? inputs;

  /// The level's outputs, name → text.
  Map<String, String>? outputs;

  /// The outputs subprocesses handed back: process → (name → text).
  Map<String, Map<String, String>>? subOutputs;

  /// The subprocesses the step suggested.
  List<LegacyProcessStateSuggestion>? suggestions;

  /// The move the suggestions wait for.
  LegacyProcessStateSuggestionsDue? suggestionsDue;

  /// The subprocesses and branches started from this level.
  List<LegacyProcessStateNestedRun>? nestedRuns;

  /// The phases and steps left out.
  List<LegacyProcessStateSkip>? skipped;

  /// The running phase or step judged to be left out.
  LegacyProcessStateLeaveOut? leaveOut;

  /// Where the level came from by follow-up switches.
  List<LegacyProcessStateOrigin>? origins;
}

/// A run state file of the old process engine, kept after the migration moved it out of use: the run's process stack
/// (bottom first; the top is where the run stood) and when it was last written. `default` names the run `default`'s
/// file, `run` another run's.
@StoredIn('quests/{quest}/config/migrated/process-state.{quest}.{run}.yaml', name: 'run')
@StoredIn('quests/{quest}/config/migrated/process-state.{quest}.yaml', name: 'default')
@WriteDiscipline(WriteMode.plainRewrite)
class LegacyProcessStateFile {
  /// The process stack, bottom first; never empty.
  @Field(required: true, minItems: 1)
  List<LegacyProcessStateLevel> levels = [];

  /// When the file was last written.
  @Field(required: true, type: 'date-time')
  String updated = '';

  /// The run the `default` run's process moved to (the default-run migration).
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$')
  String? movedTo;
}

// The record of one queuing of a release phase todo (tomAi_queueReleaseTodo), `config/release-todo-run.<id>.yaml` in
// the owning quest's folder (src/utils/releaseTodoQueue.ts `releaseTodoRunText`, `parseReleaseTodoRunRecord`,
// `withRecordFields`). Written whole with `fs.writeFileSync` (tools/release-todo-queue-tools.ts `writeRunRecord`,
// tools/release-todo-control-tools.ts `writeRecord`); a later change re-reads it, replaces some keys, keeps the other
// keys and its leading comment lines, and writes it whole again; aborting or withdrawing the release deletes it.

/// A member of the release phase todo sent to a partner quest when it was queued.
class ReleaseTodoRunPlacement {
  /// The member's id in the owning quest.
  @Field(required: true, minLength: 1)
  String member = '';

  /// The partner quest it was sent to.
  @Field(required: true, minLength: 1)
  String partner = '';

  /// How the request reached the partner's quest master.
  @Field(values: ['queued', 'inbox', 'dropped'])
  String? delivered;

  /// Why the member was not placed.
  String? error;
}

/// One entry of the manual way's lane: a queue item of the owning quest's lane.
class ReleaseTodoRunLaneEntry {
  /// What the item is for: `group:<ref>`, `todo:<ref>`, `notify:<name>`, `wait:<phase todo>#<k>` or
  /// `hold:<phase todo>#<k>`.
  @Field(required: true, pattern: r'^(group|todo|notify|wait|hold):.+$')
  String key = '';

  /// The queue item's id.
  @Field(required: true, minLength: 1)
  String item = '';
}

/// How a release phase todo was queued: in which lane, the way (a process item, or the manual lane of group walks),
/// the choices made and by whom, the members sent to partners, and the queue items. The control actions (retry,
/// cancel-group, abort, withdraw) and a re-plan read it back.
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('quests/{quest}/config/release-todo-run.{todo}.yaml')
@WriteDiscipline(WriteMode.lockedRevision)
@Open()
class ReleaseTodoRunRecord {
  /// The release phase todo queued (`group_kind: release_phase`).
  @Field(key: 'release_phase_todo', required: true, minLength: 1)
  String releasePhaseTodo = '';

  /// The release todo it belongs to.
  @Field(key: 'release_todo', required: true, minLength: 1)
  String releaseTodo = '';

  /// The release, `<product>@<major>.<minor>.<patch>`.
  @Field(pattern: r'^[a-z][a-z0-9_]*@\d+\.\d+\.\d+$')
  String? release;

  /// The lane it was queued in.
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$')
  String run = '';

  /// `process`: one process item runs it; `manual`: group walks with their Notifies, Waits and phase holds.
  @Field(required: true, values: ['process', 'manual'])
  String way = 'process';

  /// The process chosen (the process way).
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? process;

  /// The process item (process way) or the lane's first item (manual way).
  String? item;

  /// The effective revisioning mode as the queuing dialog showed it, a line such as
  /// `releasebranch-strict (from the release todo r1), branch release/1.2.0`.
  @Field(key: 'revisioning_mode', required: true)
  String revisioningMode = '';

  /// The review setting as the queuing dialog showed it, a line.
  @Field(required: true)
  String review = '';

  /// `user`: chosen in the queuing dialog; `token`: taken from a token of the process ask or an earlier dialog.
  @Field(key: 'chosen_by', required: true, values: ['user', 'token'])
  String chosenBy = 'user';

  /// The agent that asked, `<quest>/<run>`.
  @Field(key: 'asked_by')
  String? askedBy;

  /// The members sent to partners when it was queued.
  @Field(required: true)
  List<ReleaseTodoRunPlacement> placements = [];

  /// The manual way's lane, in order.
  List<ReleaseTodoRunLaneEntry>? lane;

  /// When it was queued.
  @Field(key: 'queued_at', required: true, type: 'date-time')
  String queuedAt = '';

  /// The hand changes already reported to the release master, `<kind>:<key>`.
  @Field(key: 'hand_changes_reported')
  List<String>? handChangesReported;
}

// The owner's partner placements, `config/partner-placements.<quest>.yaml` in the owning quest's folder
// (src/utils/releaseTodoMembers.ts `parsePartnerPlacements`, `partnerPlacementsText`; written by
// src/services/partnerPlacementsLive.ts `writePartnerPlacements` with `fs.writeFileSync`, the whole list each time).
// The writer rebuilds every entry from the fields it knows, so unknown keys are dropped: the record is closed.

/// One member of a release todo placed in one todo-based partner quest for one release: the partner runs it in its
/// own lane through a pointer `{id: <member>, ref: <owner quest>/<member>}` in its todo file, and the owner does not
/// walk it while the placement is in force (every state but `ended`).
class PartnerPlacementEntry {
  /// The member's id in the owning quest (the pointer in the partner's file has the same id).
  @Field(required: true, minLength: 1)
  String member = '';

  /// The partner quest that runs it.
  @Field(required: true, minLength: 1)
  String partner = '';

  /// The release, `<product>@<major>.<minor>.<patch>`.
  @Field(required: true, pattern: r'^[a-z][a-z0-9_]*@\d+\.\d+\.\d+$')
  String release = '';

  /// The release todo it was placed from.
  @Field(key: 'release_todo')
  String? releaseTodo;

  /// When it was placed.
  @Field(key: 'placed_at', type: 'date-time')
  String? placedAt;

  /// `placed`: the request is with the partner's quest master; `queued` / `held`: its answer; `pointer-removed`: the
  /// partner deleted the pointer (still not walked by the owner); `ended`: the owner removed it (walked by the owner
  /// again).
  @Field(required: true, values: ['placed', 'queued', 'held', 'pointer-removed', 'ended'])
  String state = 'placed';

  /// When the state last changed.
  @Field(key: 'updated_at', type: 'date-time')
  String? updatedAt;

  /// A word about the placement.
  String? note;
}

/// The partner placements of a quest's release todos: one entry per member, partner and release (two releases needing
/// one partner todo share its pointer and have one placement each).
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('quests/{quest}/config/partner-placements.{quest}.yaml')
@WriteDiscipline(WriteMode.lockedRevision)
class PartnerPlacements {
  /// The placements.
  @Field(required: true)
  List<PartnerPlacementEntry> placements = [];
}
