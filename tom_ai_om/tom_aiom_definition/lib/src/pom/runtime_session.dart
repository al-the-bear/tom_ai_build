// The POM runtime state, part three: sessions, chat variables and the panels' files in `local/` (prompt panels, the
// chat variables panel, timed requests, window state) (04a_agkit5). The running-state concepts are written with
// `WriteMode.lockedRevision`: under the lock file, a content-hash revision check, an atomic write (decision
// DP-part-ts-api-4).
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

import '../../json_value.dart';

// Draft (agkit5): the named sessions of the POM runtime state. No hand-kept schema exists; the doc comments follow
// the extension's own documentation (tom_vscode_extension src/utils/agentSdkSessions.ts, the SessionRecord
// interface), angle brackets of placeholders such as `<quest>` included.

/// A session name: letters, digits, `_` and `-`, starting with a letter or digit; a process run's session adds
/// `@<run>` (src/utils/runSessions.ts).
const sessionNamePattern = r'^[A-Za-z0-9][A-Za-z0-9_-]*(?:@[A-Za-z0-9][A-Za-z0-9_-]*)?$';

/// Per-iteration sessions: the current iteration's conversation.
class SessionIteration {
  /// The iteration key the queue names the iteration with (a repeat-count round, a todo of a `<prefix>*` walk).
  @Field(required: true, minLength: 1)
  String key = '';

  /// The Agent SDK session of the iteration's conversation; absent until its first prompt.
  @Field(minLength: 1)
  String? sessionId;
}

/// A named session: a file `<name>.session.json` in the host's folder of the quest's history
/// (`_ai/quests/<quest>/history/<host>/`): the Agent SDK session id it continues, optionally the session it is based
/// on, its lifetime, the Anthropic profile (and so the model) it runs with, and whether its turns contribute to the
/// host trail and memory. The chat panel uses `chat`, the prompt queue `default` unless another session is chosen;
/// any other name is a session the user (or an agent) created. The session's name is its file's name (it is not
/// written into the file). On the Agent SDK transport in sdk-managed history mode the session holds the SDK
/// conversation; on the direct API transport the same names and lifetimes choose the history a send reads and
/// writes.
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('quests/{quest}/history/{host}/{session}.session.json', format: FileFormat.json)
@WriteDiscipline(WriteMode.lockedRevision)
class Session {
  /// The Agent SDK session this session continues; absent until its first prompt.
  @Field(minLength: 1)
  String? sessionId;

  /// The lifetime: `continue` (the default) one conversation; `per-prompt` every prompt starts again — fresh without
  /// a base, re-forked from the base's current conversation with one — and nothing is saved; `per-iteration` one
  /// conversation per iteration of a queue item. The legacy name `fork-from-base` reads as `per-prompt`.
  @Field(values: ['continue', 'per-prompt', 'per-iteration', 'fork-from-base'], defaultValue: 'continue')
  String? mode;

  /// The session this one is based on.
  @Field(pattern: sessionNamePattern)
  String? basedOn;

  /// The Anthropic profile the session runs with, unless a queue item names its own.
  @Field(minLength: 1)
  String? profileId;

  /// When the session was created (ISO time).
  @Field(type: 'date-time')
  String? createdAt;

  /// When the session file was last written (ISO time).
  @Field(type: 'date-time')
  String? updatedAt;

  /// The session's model: the configured one at creation, then the one the first send reports.
  @Field(minLength: 1)
  String? model;

  /// Per-iteration sessions: the current iteration's conversation.
  SessionIteration? iteration;

  /// Whether the session's turns go into the host trail, memory and the history; absent = true.
  @Field(defaultValue: true)
  bool? contributesToTrailAndMemory;
}

// Draft (agkit5): the chat variables of the POM runtime state. No hand-kept schema exists; the doc comments follow
// tom_vscode_extension src/managers/chatVariablesStore.ts, angle brackets of placeholders such as `<run>` included.

/// A single entry in the change log.
class ChatVariableChange {
  /// When the variable changed (ISO time).
  @Field(required: true, type: 'date-time')
  String timestamp = '';

  /// The variable: a built-in (`quest`, `role`, `activeProjects`, `todo`, `todoFile`) or a custom one.
  @Field(required: true)
  String key = '';

  /// The value before the change.
  JsonValue? oldValue;

  /// The value after the change.
  JsonValue? newValue;

  /// Who triggered a change: the user, a transport, or `agent` (an agent's tool call that names no transport).
  @Field(required: true, values: ['user', 'localLlm', 'agent', 'anthropic', 'mcp'])
  String source = '';

  /// The request the change was made in.
  String? requestId;

  /// A custom variable of a run other than `default`: that run.
  String? run;
}

/// The chat variables of a window's workspace on this machine, `_ai/chat_variables/<workspace>.<host>.chatvariable.yaml`
/// (the workspace the `.code-workspace` stem, else the first folder's name; unsafe characters as `_`): the built-in
/// variables, the `default` run's custom variables and the change log, one per window. The folder is machine-local:
/// `_ai/.gitignore` leaves `chat_variables/` out, so no reconcile carries another machine's variables here.
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('chat_variables/{workspace}.{host}.chatvariable.yaml', tracked: false)
@WriteDiscipline(WriteMode.lockedRevision)
class ChatVariablesWindowSet {
  /// The active quest.
  @Field(required: true)
  String quest = '';

  /// The active role.
  @Field(required: true)
  String role = '';

  /// The active projects.
  @Field(required: true)
  List<String> activeProjects = [];

  /// The selected todo's id, or empty.
  @Field(required: true)
  String todo = '';

  /// The selected todo file's name, or `all`.
  @Field(required: true)
  String todoFile = '';

  /// The `default` run's custom variables (run parameters such as `design-mode`, a reported `TODO`): name → value.
  @Field(required: true)
  Map<String, String> custom = {};

  /// The change log, the newest last, at most 100 entries.
  @Field(required: true, maxItems: 100)
  List<ChatVariableChange> changeLog = [];
}

/// The custom variables of one process run other than `default` (a run's parameters),
/// `_ai/chat_variables/<workspace>.<host>.<run>.chatvariable.yaml` beside the window's file; machine-local like it.
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('chat_variables/{workspace}.{host}.{run}.chatvariable.yaml', tracked: false)
@WriteDiscipline(WriteMode.lockedRevision)
class ChatVariablesRunSet {
  /// The run whose custom variables the file holds.
  @Field(required: true, minLength: 1)
  String run = '';

  /// The run's custom variables: name → value.
  @Field(required: true)
  Map<String, String> custom = {};
}

// Draft (agkit5): the machine-local panel and window state under `_ai/local/` (the POM runtime state, part 3).
// PromptPanelState, ChatVariablesPanelState and the timed-request classes mirror the hand-kept schemas of
// `.tom/json-schema/panels/` (prompt, chatvars, timed; copies of tom_vscode_extension resources/schemas/panels/),
// their descriptions word for word; members those schemas leave undocumented stay undocumented, and fields the
// files and the extension have beyond them are marked "Beyond the hand-kept schema". The window state, the format
// stamp and the migration lock have no schema; their doc comments follow the extension's sources.

/// HH:MM, as the timed schema writes it.
const hhmmPattern = r'^\d{2}:\d{2}$';

// ---------------------------------------------------------------------------------------------------------------
// prompt.schema.json — `<workspace>.<section>.prompt-panel.yaml`
// ---------------------------------------------------------------------------------------------------------------

/// Persistent state for one prompt panel section (Local LLM, AI Conversation, Tom AI Chat, Anthropic).
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('local/{workspace}.{section}.prompt-panel.yaml', tracked: false)
@WriteDiscipline(WriteMode.lockedRevision)
@Open()
class PromptPanelState {
  @Field(key: r'$schema')
  String? schema;

  @Field(type: 'date-time')
  String? updated;

  @Field(required: true, values: ['localLlm', 'conversation', 'tomAiChat', 'anthropic'])
  String section = '';

  String? text;

  String? profile;

  @Field(minimum: 1, maximum: 9)
  int? activeSlot;

  @Field(keyPattern: r'^[1-9]$')
  Map<String, String>? slots;

  /// Saved Anthropic model id (anthropic section only)
  String? model;

  /// Saved Anthropic configuration id (anthropic section only)
  String? config;

  /// Saved user-message template id (anthropic section only)
  String? userMessageTemplate;

  /// Beyond the hand-kept schema: the selected LLM configuration id.
  String? llmConfig;

  /// Beyond the hand-kept schema: the selected AI setup id.
  String? aiSetup;

  /// Beyond the hand-kept schema: per slot (1-9), whether sending keeps the slot's text.
  @Field(keyPattern: r'^[1-9]$')
  Map<String, bool>? slotKeep;

  /// Beyond the hand-kept schema: send in a fresh conversation.
  bool? fresh;

  /// Beyond the hand-kept schema: a sent prompt is queued as pending (false: staged).
  @Field(defaultValue: true)
  bool? queuePending;
}

// ---------------------------------------------------------------------------------------------------------------
// chatvars.schema.json — `<workspace>.chatvars.yaml`
// ---------------------------------------------------------------------------------------------------------------

/// Persisted state for the Chat Variables editor panel.
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('local/{workspace}.chatvars.yaml', tracked: false)
@WriteDiscipline(WriteMode.lockedRevision)
class ChatVariablesPanelState {
  /// JSON Schema reference
  @Field(key: r'$schema')
  String? schema;

  /// ISO timestamp of last update
  @Field(type: 'date-time')
  String? updated;

  /// Active quest identifier
  String? quest;

  /// Active role
  String? role;

  /// List of active project names
  List<String>? activeProjects;

  /// Current todo text
  String? todo;

  /// Path to the active todo file
  String? todoFile;

  /// Custom key-value variables
  Map<String, String>? custom;
}

// ---------------------------------------------------------------------------------------------------------------
// timed.schema.json — `<host>_<workspace>.timed.yaml`
// ---------------------------------------------------------------------------------------------------------------

/// Who owns it: user, extension, quest-keeper, release (id <product>@<version>), todo (id the todo id)
@Open()
class TimerOwner {
  @Field(required: true, values: ['user', 'extension', 'quest-keeper', 'release', 'todo'])
  String kind = '';

  String? id;
}

@Open()
class TimerGroup {
  /// The group's name, e.g. quest-keeper or release/<product>@<version>
  @Field(required: true)
  String name = '';

  /// Fires regardless of the global switch and the global time slots
  @Field(defaultValue: false)
  bool? system;

  /// The group's own switch
  @Field(defaultValue: true)
  bool? enabled;

  /// Who owns it: user, extension, quest-keeper, release (id <product>@<version>), todo (id the todo id)
  TimerOwner? owner;
}

@Open()
class TimerScheduleSlot {
  /// Unique slot ID
  @Field(required: true)
  String id = '';

  /// How the day selection works
  @Field(required: true, values: ['weekday', 'first-weekday', 'last-weekday', 'day-of-month'])
  String dayType = '';

  /// Weekday indexes 0=Sun..6=Sat (for dayType weekday)
  @Field(itemMinimum: 0, itemMaximum: 6)
  List<num>? weekdays;

  /// Single weekday for first/last-weekday-of-month
  @Field(minimum: 0, maximum: 6)
  num? monthWeekday;

  /// Months 1-12 (for first/last-weekday or day-of-month)
  @Field(itemMinimum: 1, itemMaximum: 12)
  List<num>? months;

  /// Day number for day-of-month
  @Field(minimum: 1, maximum: 31)
  num? dayOfMonth;

  /// Start time HH:MM
  @Field(pattern: hhmmPattern)
  String? timeFrom;

  /// End time HH:MM
  @Field(pattern: hhmmPattern)
  String? timeTo;
}

@Open()
class TimedScheduledTime {
  /// HH:MM format
  @Field(required: true, pattern: hhmmPattern)
  String time = '';

  /// Specific date (empty for recurring)
  @Field(type: 'date')
  String? date;

  /// Beyond the hand-kept schema: day-of-week filter, 0=Sun,1=Mon,...,6=Sat; absent or empty means every day.
  List<num>? weekdays;
}

@Open()
class TimedRequestEntry {
  /// Unique entry ID
  @Field(required: true)
  String id = '';

  /// prompt (default): queues its prompt; repeated-todos: the repeated-todo controller, queues nothing; heartbeat: the quest keeper's heartbeat, which queues its prompt only when the quest has something new
  ///
  /// Beyond the hand-kept schema: `phase-hold-recheck` and `quiet-check` (src/utils/timedStore.ts TimedRequestKind;
  /// `quiet-check` is in the real files).
  @Field(values: ['prompt', 'repeated-todos', 'heartbeat', 'phase-hold-recheck', 'quiet-check'])
  String? kind;

  /// The lane (run) of the quest the prompt is queued in; default 'default'
  String? run;

  /// The named session the prompt runs in
  String? session;

  /// The process the prompt belongs to
  String? process;

  /// The timer group the entry belongs to
  String? group;

  /// Who owns it: user, extension, quest-keeper, release (id <product>@<version>), todo (id the todo id)
  TimerOwner? owner;

  @Field(defaultValue: true)
  bool? enabled;

  /// Prompt template name
  String? template;

  /// Original prompt text
  @Field(required: true)
  String originalText = '';

  /// How this entry is triggered
  @Field(required: true, values: ['interval', 'scheduled'])
  String scheduleMode = '';

  /// Interval in minutes (when scheduleMode is 'interval')
  @Field(minimum: 1)
  num? intervalMinutes;

  /// Specific times to trigger (when scheduleMode is 'scheduled')
  List<TimedScheduledTime>? scheduledTimes;

  @Field(minimum: 0)
  num? repeatCount;

  String? repeatPrefix;

  String? repeatSuffix;

  /// Beyond the hand-kept schema: the entry pauses itself after this many sends.
  @Field(minimum: 0)
  num? sendMaximum;

  /// Beyond the hand-kept schema: how many times the entry has sent.
  @Field(minimum: 0)
  num? sentCount;

  /// Beyond the hand-kept schema: day-of-week filter for interval mode, 0=Sun, 1=Mon … 6=Sat; absent or empty = fire on any day.
  List<num>? intervalWeekdays;

  @Field(type: 'date-time')
  String? lastSentAt;

  /// The last slot handled, fired or skipped
  @Field(type: 'date-time')
  String? lastSlotAt;

  /// When a due slot last queued nothing
  @Field(type: 'date-time')
  String? lastSkippedAt;

  @Field(values: ['run paused', 'missed', 'in flight', 'nothing new'])
  String? lastSkipReason;

  /// Current entry status
  @Field(required: true, values: ['active', 'paused', 'completed'])
  String status = '';
}

/// Persistent storage for timed/scheduled request entries.
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('local/{host}_{workspace}.timed.yaml', tracked: false)
@WriteDiscipline(WriteMode.lockedRevision)
@Open()
class TimedRequestStore {
  @Field(key: r'$schema')
  String? schema;

  /// Last modification timestamp
  @Field(type: 'date-time')
  String? updated;

  /// The global timer switch: off, only the entries of enabled system groups fire
  bool? timerActivated;

  /// Timer groups: their own switch, their owner, and the system mark (a system group fires with the global switch off)
  List<TimerGroup>? groups;

  /// Global timer schedule — allowed time slots when timed requests may fire
  List<TimerScheduleSlot>? schedule;

  /// Timed request entries
  @Field(required: true)
  List<TimedRequestEntry> entries = [];
}

// ---------------------------------------------------------------------------------------------------------------
// `<window>.window-state.json` — no schema (src/services/windowState.ts, src/utils/windowHeartbeat.ts,
// src/utils/questWindowStatus.ts, src/utils/runActivity.ts)
// ---------------------------------------------------------------------------------------------------------------

/// A server of the window (its CLI or MCP server): running or not, where.
class WindowServerState {
  @Field(required: true)
  bool running = false;

  String? host;

  int? port;
}

/// One extension build: its commit, whether the sources were dirty, when it was built and where the stamp came from.
class WindowBuildStamp {
  String? commit;

  /// The sources had uncommitted changes.
  bool? dirty;

  /// ISO time of the build.
  @Field(required: true, type: 'date-time')
  String builtAt = '';

  /// `build-info`: out/build-info.json; `mtime`: the time out/extension.js was written.
  @Field(required: true, values: ['build-info', 'mtime'])
  String source = '';
}

/// The extension build the window runs and the one installed (src/utils/buildStamp.ts).
class WindowBuildStatus {
  WindowBuildStamp? running;

  WindowBuildStamp? installed;

  /// The window has to be reloaded to run the installed build.
  @Field(required: true)
  bool reloadNeeded = false;
}

/// Which Dart-built binaries (tom_bs, tomspecs) the window has on its platform.
class WindowDartBinaries {
  /// The platform, e.g. `darwin-arm64`.
  @Field(required: true)
  String platform = '';

  /// Per binary (tom_bs, tomspecs, md_export) where it was found: configured, bundled or missing.
  @Field(required: true)
  Map<String, String> binaries = {};

  /// The binaries missing.
  @Field(required: true)
  List<String> missing = [];

  /// Where each tom build tool was found (configured, layer, path, bundled, missing).
  @Field(required: true)
  Map<String, String> buildTools = {};
}

/// The remote control's state, in the master window's state file: running or not, its URLs, the problem if any.
class WindowRemoteState {
  @Field(required: true)
  bool running = false;

  /// One URL per running listener (`http://localhost:19400/`, `https://192.168.68.52:19400/`, …).
  @Field(required: true)
  List<String> urls = [];

  /// What keeps it from running fully (a port in use, an address not found, the certificate failed).
  String? problem;
}

/// The window's relay for the remote control's window-bound pages: its local socket and the hash of its secret.
class WindowRelay {
  /// The Unix domain socket or named pipe only this window listens on.
  @Field(required: true, minLength: 1)
  String socket = '';

  /// The hash of the per-window secret the master sends in its first frame.
  @Field(required: true, minLength: 1)
  String secretHash = '';
}

/// Status of a single subsystem within a window
class WindowSubsystemStatus {
  /// Current status: 'prompt-sent' | 'answer-received'
  @Field(required: true, values: ['prompt-sent', 'answer-received'])
  String status = '';

  /// Subsystem identifier. The window-status panel renders a fixed line of two dots for 'queue' and 'anthropic';
  /// other identifiers (e.g. 'localLlm') may be written but are not shown.
  @Field(required: true)
  String subsystem = '';

  /// ISO timestamp when the prompt was sent
  @Field(required: true)
  String promptStartedAt = '';

  /// ISO timestamp when the last answer was received (empty if waiting)
  @Field(required: true)
  String lastAnswerAt = '';
}

/// The process position a window's quest stands at (processStateStore).
class WindowProcessPosition {
  @Field(required: true)
  String process = '';

  String? phase;

  int? phaseIteration;

  String? step;

  int? stepIteration;

  String? substep;

  int? substepIteration;

  bool? decision;

  bool? completed;
}

/// The ANTHROPIC panel: its selected profile and its session.
class WindowPanel {
  String? profileId;

  String? session;
}

/// Its turn waits in tomAi_waitFor: what for and until when.
class WindowWaitingFor {
  @Field(required: true)
  String reason = '';

  @Field(required: true)
  String until = '';
}

/// The item a window's queue is sending now.
class WindowSendingItem {
  @Field(required: true)
  String id = '';

  /// The first 80 characters of its prompt.
  @Field(required: true)
  String preview = '';

  /// pre-prompt / main / follow-up.
  String? stage;

  String? transport;

  String? profileId;

  String? session;

  /// ISO time the send started.
  @Field(type: 'date-time')
  String? since;

  /// Its turn waits in tomAi_waitFor: what for and until when.
  WindowWaitingFor? waitingFor;
}

/// The queue of a window, summed up.
class WindowQueueSummary {
  /// The run the settings below are of (the window's run; queue settings are per run).
  String? run;

  /// The window's run's auto-send.
  @Field(required: true)
  bool autoSend = false;

  /// The runs whose auto-send is off.
  List<String>? pausedRuns;

  /// A sending item held by "pause" / auto-send off.
  @Field(required: true)
  bool paused = false;

  /// Items per status.
  @Field(required: true)
  Map<String, int> counts = {};

  String? defaultTransport;

  String? defaultProfileId;

  String? defaultSession;

  WindowSendingItem? sending;
}

/// It waits for a lease another run holds: the holder, whose run RUNS opens.
class WindowRunLeaseHolder {
  @Field(required: true)
  String resource = '';

  @Field(required: true)
  String machine = '';

  @Field(required: true)
  String window = '';

  @Field(required: true)
  String quest = '';

  @Field(required: true)
  String run = '';

  String? item;
}

/// The lane's open process item: the item, its process and todo, where it stands, its hold.
class WindowRunProcessItem {
  @Field(required: true)
  String item = '';

  @Field(required: true)
  String process = '';

  @Field(required: true)
  String todo = '';

  String? position;

  String? hold;
}

/// A group the run supervises, with its parent.
class WindowRunSupervisedGroup {
  @Field(required: true)
  String group = '';

  String? parent;
}

/// The run card's collaboration part: its home group, its role, the groups it supervises with their parents, its
/// open exchanges, its current todo and the leases it holds. Other windows read the members of a group from it.
class WindowRunAgentCard {
  @Field(required: true)
  String group = '';

  @Field(required: true)
  String role = '';

  @Field(required: true)
  List<WindowRunSupervisedGroup> supervises = [];

  @Field(required: true, minimum: 0)
  int openExchanges = 0;

  String? currentTodo;

  @Field(minimum: 0)
  int? leasesHeld;
}

/// What the item sending now in a run is doing.
class WindowRunTurnActivity {
  /// The item.
  @Field(required: true)
  String item = '';

  /// Its title: its prompt's first line, shortened.
  @Field(required: true)
  String title = '';

  /// When it was sent (ISO).
  @Field(type: 'date-time')
  String? since;

  /// Its todo (a walk's current todo, a process item's, a single todo it is about).
  String? todo;

  /// The last activity line of its turn, shortened.
  String? line;

  /// When the last activity line was written.
  @Field(type: 'date-time')
  String? lineAt;
}

/// The run's last failed item, so a run list can name it and offer Resend.
class WindowRunFailedItem {
  @Field(required: true)
  String item = '';

  @Field(required: true)
  String title = '';

  @Field(required: true)
  String reason = '';
}

/// One run in the window's state file.
class WindowRun {
  @Field(required: true)
  String run = '';

  /// The run's state: the most specific that applies.
  @Field(
    required: true,
    values: ['waiting for user', 'interrupted', 'waiting for event', 'waiting on task', 'running', 'paused', 'idle'],
  )
  String state = '';

  /// What it waits for, or what it sends; absent for idle.
  String? detail;

  /// Its pending items (process-move markers left out).
  @Field(required: true, minimum: 0)
  int pending = 0;

  /// It waits for a lease another run holds: the holder, whose run RUNS opens.
  WindowRunLeaseHolder? leaseHolder;

  /// The process it follows; absent for none.
  String? process;

  /// Its position (`phase › step`), when it follows a process.
  String? position;

  /// Its `process-subject` (what it works on).
  String? subject;

  /// The run this window works on.
  @Field(constValue: true)
  bool? current;

  /// A turn of the run is out and not at a hold point (what an interrupt waits for).
  @Field(constValue: true)
  bool? busy;

  /// Its sending is switched off, whatever its state shows.
  @Field(constValue: true)
  bool? paused;

  /// Hidden in the Runs list unless shown; a release lane never is.
  @Field(constValue: true)
  bool? hidden;

  /// The lane's open process item: the item, its process and todo, where it stands, its hold.
  WindowRunProcessItem? processItem;

  /// The run card's collaboration part.
  WindowRunAgentCard? agent;

  /// The item sending now and the last activity line of its turn.
  WindowRunTurnActivity? activity;

  /// The run's last failed item, so a run list can name it and offer Resend.
  WindowRunFailedItem? failed;
}

/// The window state file of one VS Code window on this machine (`_ai/local/<windowId>.window-state.json`): what the
/// window says about itself — its heartbeat, its quest, its subsystems' state and its activity. Every window writes
/// its own and reads the others' (the RUNS view, the window links, tomAi_getQuestWindowStatus, the queue). Written by
/// the trail hooks and the heartbeat, removed when the window closes or goes stale. A reader that does not know a
/// field ignores it; writers keep the fields they do not touch.
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('local/{window}.window-state.json', format: FileFormat.json, tracked: false)
@WriteDiscipline(WriteMode.lockedRevision)
@Open()
class WindowState {
  /// Unique window identifier: sessionId(8)_machineId(8)
  @Field(required: true, pattern: r'^[0-9a-f]{8}_[0-9a-f]{8}$')
  String windowId = '';

  /// Workspace name or folder label
  @Field(required: true)
  String workspace = '';

  /// Active quest ID, or empty string
  @Field(required: true)
  String activeQuest = '';

  /// Per-subsystem statuses
  @Field(required: true)
  List<WindowSubsystemStatus> status = [];

  /// The last heartbeat (ISO time); every window rewrites it every 30 s, and one older than 90 s is gone.
  @Field(type: 'date-time')
  String? heartbeat;

  /// The window's process id.
  int? pid;

  /// The window's CLI server.
  WindowServerState? cliServer;

  /// The window's MCP server.
  WindowServerState? mcpServer;

  /// The extension build the window runs and the one installed (src/utils/buildStamp.ts).
  WindowBuildStatus? build;

  /// Which Dart-built binaries (tom_bs, tomspecs) the window has on its platform.
  WindowDartBinaries? dartBinaries;

  /// What the window has open, as a URI string: its workspace file, else its first folder. Opening it again brings
  /// that window to the front (handlers/windowFront.ts).
  String? workspaceUri;

  /// The VS Code variant the window runs: VS Code's URI scheme (`vscode`, `vscode-insiders`, …).
  String? variant;

  /// os.hostname() of the window's machine.
  String? host;

  /// The window's role.
  String? role;

  /// The process position a window's quest stands at (processStateStore); null for none.
  WindowProcessPosition? process;

  /// The ANTHROPIC panel: its selected profile and its session.
  WindowPanel? panel;

  /// The queue of a window, summed up.
  WindowQueueSummary? queue;

  /// Every process run of the window's quest with its state and subject (src/utils/runActivity.ts).
  List<WindowRun>? runs;

  /// The remote control's state, in the master window's state file: running or not, its URLs, the problem if any.
  WindowRemoteState? remote;

  /// The window's relay for the remote control's window-bound pages: its local socket and the hash of its secret.
  WindowRelay? relay;
}
