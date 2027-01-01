// The POM runtime state, part two: queue entries, the queue settings and the quest inbox (04a_agkit5). Queue entries
// and settings are running state, written with `WriteMode.lockedRevision` (under the lock file, a content-hash
// revision check, an atomic write: decision DP-part-ts-api-4); the inbox is created atomically and claimed by
// renaming. The queue entry mirrors the hand-kept `_ai/schemas/yaml/queue-entry.schema.json` (the schema comparison).
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

import '../../json_value.dart';

// The doc comments carry the hand-kept schema's descriptions word for word (they become the generated schema's
// descriptions), angle brackets of placeholders such as `<quest>` included; members the hand-kept schema leaves
// undocumented stay undocumented here. The definition's own documentation lints are off in this file.

/// File-level metadata for this queue.yaml file
@Open()
class QueueEntryMetadata {
  /// Unique identifier for this queue file
  @Field(required: true)
  String id = '';

  /// Display name for this queue file
  String? name;

  /// Human-readable description of this queue file
  String? description;

  /// ID of the entry-point prompt when executing this file
  @Field(key: 'main-prompt')
  String? mainPrompt;

  /// List of *.queue.yaml files to import (prompts from imported files are available as if appended to this file)
  List<String>? imports;

  /// Quest ID this entry belongs to
  String? quest;

  /// Current execution status of this queue entry. `decision-needed` means the entry's `prefix*` todo series contains a todo whose decisions the user has not answered; restarting the queue puts it back to `pending` and retries. `todo-blocked` means the todo the entry is about waits for a todo that is not completed (`blocked-on` says which); it goes back to `pending` once that blocker is done. `interrupted` is interrupt-for-continuation: the in-flight dispatch was cancelled on purpose and the entry is held at that rep with auto-send off; re-enabling auto-send resends its last dispatch. `chat` / `chat-sent`: a chat send shown in the queue while it runs, and once it has ended (never sent by the queue).
  @Field(
    values: [
      'staged',
      'pending',
      'sending',
      'sent',
      'error',
      'waiting',
      'retry',
      'decision-needed',
      'todo-blocked',
      'interrupted',
      'chat',
      'chat-sent',
    ],
  )
  String? status;

  /// Whether this entry is collapsed in the UI
  @Field(defaultValue: false)
  bool? collapsed;

  /// If this file is a template, the template name
  @Field(key: 'template-name')
  String? templateName;

  /// Template category: prompt (normal), answer (answer-processing), system (internal)
  @Field(values: ['prompt', 'answer', 'system'])
  String? category;

  /// Whether to show this template in quick-pick menus
  @Field(key: 'show-in-menu', defaultValue: true)
  bool? showInMenu;

  /// ISO timestamp when this entry was created
  @Field(type: 'date-time')
  String? created;

  /// ISO timestamp when this entry was last updated
  @Field(type: 'date-time')
  String? updated;

  /// Hold the queue once this item has finished.
  @Field(key: 'pause-after')
  bool? pauseAfter;

  /// The item's kind when it is not a plain prompt: queued by a timed request.
  @Field(values: ['timed'])
  String? type;

  /// On an item a timed request queued: the id of that timed request.
  @Field(key: 'timed-entry-id')
  String? timedEntryId;

  /// A prompt queued right after the item when it is done or ends in an error that will not recover; ${itemOutcome} reads done / error: <message>.
  @Field(key: 'done-notification')
  QueueEntryMetadataDoneNotification? doneNotification;

  /// On a done-notification item: the id of the item it reports on.
  @Field(key: 'notification-of')
  String? notificationOf;

  /// Who sent the item (tomAi_sendItemToQuest).
  QueueEntryMetadataFrom? from;

  /// The item's session is temporary: deleted once the item and its notification are done.
  @Field(key: 'temporary-session')
  bool? temporarySession;

  /// Sent after the running loop's current iteration, before its next one.
  @Field(key: 'send-between')
  bool? sendBetween;

  /// "Let the next item go first": after its running iteration the item steps back behind the next item of its lane.
  @Field(key: 'yield-after-iteration')
  bool? yieldAfterIteration;

  /// The user interrupted the item's tomAi_waitFor wait and moved on: when it runs again it sends its last stage again with the wait-resume note.
  @Field(key: 'resume-after-wait')
  bool? resumeAfterWait;

  /// A subscription limit (weekly / 5-hour) stopped the item: when it runs again it sends its stopped stage again with the limit-resume note (tom_vscode_extension src/utils/outOfBudget.ts).
  @Field(key: 'resume-after-limit')
  bool? resumeAfterLimit;

  /// The item's place in the queue (the editor's order).
  @Field(key: 'queue-order-index')
  num? queueOrderIndex;
}

/// A prompt queued right after the item when it is done or ends in an error that will not recover; ${itemOutcome} reads done / error: <message>.
class QueueEntryMetadataDoneNotification {
  String? prompt;

  /// Kept but not queued.
  bool? disabled;

  /// Written by builds before the todo done notification became the todo's on_done notify: the queue drops this flag and the notification's prompt when it reads the entry.
  bool? todo;

  /// The run the notification was queued for.
  @Field(key: 'queued-for-run')
  String? queuedForRun;

  /// The quest the notification is posted to (another quest's inbox).
  String? quest;

  /// The process run the notification is queued in.
  String? run;

  /// Where the notification was posted for another quest.
  QueueEntryMetadataDoneNotificationPosted? posted;
}

/// Where the notification was posted for another quest.
class QueueEntryMetadataDoneNotificationPosted {
  String? quest;

  String? run;

  String? file;

  /// No window of that quest ran: it waits there.
  bool? waiting;

  /// ISO timestamp
  String? at;
}

/// Who sent the item (tomAi_sendItemToQuest).
@Open()
class QueueEntryMetadataFrom {
  @Field(required: true)
  String quest = '';

  @Field(key: 'window-id')
  String? windowId;

  String? host;

  @Field(key: 'sent-at')
  String? sentAt;

  /// The sender's process run.
  String? run;
}

/// A single prompt within the queue
class QueuePrompt {
  /// Unique prompt ID within this file
  @Field(required: true)
  String id = '';

  /// Display name for this prompt
  String? name;

  /// Prompt type: main (primary prompt), followup (sent after main completes), preprompt (sent before main), gate (quality check), decision (branching)
  @Field(required: true, values: ['main', 'followup', 'preprompt', 'gate', 'decision'])
  String type = '';

  /// The prompt text (original, before template expansion). Either prompt-text or file must be provided.
  @Field(key: 'prompt-text')
  String? promptText;

  /// Template-expanded prompt text (runtime only)
  @Field(key: 'expanded-text')
  String? expandedText;

  /// Path to a *.queue.yaml file to execute instead of prompt-text. Mutually exclusive with prompt-text.
  String? file;

  /// Template name to apply for prompt processing, or '(None)' for no template
  String? template;

  /// Template name to apply for the final answer prompt
  @Field(key: 'answer-template')
  String? answerTemplate;

  /// How many repetitions to run (number or variable name from ChatVariablesStore)
  @Field(key: 'repeat-count', defaultValue: 0)
  @UnionOf([JsonType.number, JsonType.string])
  Object? repeatCount;

  /// Current repetition index (0-based)
  @Field(key: 'repeat-index', minimum: 0, defaultValue: 0)
  num? repeatIndex;

  /// How many times to repeat the entire template (number or variable name from ChatVariablesStore)
  @Field(key: 'template-repeat-count', defaultValue: 1)
  @UnionOf([JsonType.number, JsonType.string])
  Object? templateRepeatCount;

  /// Current template repetition index (0-based)
  @Field(key: 'template-repeat-index', minimum: 0, defaultValue: 0)
  num? templateRepeatIndex;

  /// Optional text inserted before prompt-text for each repetition. Supports placeholders: {{repeatNumber}}, {{repeatIndex}}, {{repeatCount}}.
  @Field(key: 'repeat-prefix')
  String? repeatPrefix;

  /// Optional text inserted after prompt-text for each repetition. Supports placeholders: {{repeatNumber}}, {{repeatIndex}}, {{repeatCount}}.
  @Field(key: 'repeat-suffix')
  String? repeatSuffix;

  /// If true, repeated runs execute only the main prompt and skip pre-prompts/follow-ups.
  @Field(key: 'repeat-main-prompt-only', defaultValue: false)
  bool? repeatMainPromptOnly;

  /// LLM profile to use: one of the configured LLM profiles
  @Field(key: 'llm-profile')
  String? llmProfile;

  /// Reference to the ID of a gate prompt to check after this prompt completes
  @Field(key: 'gate-ref')
  String? gateRef;

  /// List of references to pre-prompts to send before this prompt
  @Field(key: 'pre-prompt-refs')
  @OneOf([Shape.string(), QueuePromptFileRef])
  List<Object>? prePromptRefs;

  /// List of references to follow-up prompts to send after this prompt completes
  @Field(key: 'follow-up-refs')
  @OneOf([Shape.string(), QueuePromptFileRef])
  List<Object>? followUpRefs;

  /// Condition expression for gate prompts. Supports: matches('regex'), checkAnswerValue('name', 'regex'), AND/OR operators with brackets. Example: matches('OK') AND checkAnswerValue('status', 'complete|done')
  @Field(key: 'gate-condition')
  String? gateCondition;

  /// Expression for decision prompts that extracts the decision value from the answer
  @Field(key: 'case-expression')
  String? caseExpression;

  /// List of value/prompt pairs for decision prompts. Special value 'default' matches all unmatched values. Values support regex.
  @Field(key: 'case-mapping')
  List<QueueCaseMapping>? caseMapping;

  /// Reference to a prompt sent if the decision answer didn't contain the required data
  @Field(key: 'case-reminder-ref')
  @OneOf([Shape.string(), QueuePromptFileRef])
  Object? caseReminderRef;

  /// The todos this item runs: a todo id, <prefix>* for a todo-group walk, or several separated by commas. The todo panel marks them as queued.
  @Field(key: 'todo-id-pattern')
  String? todoIdPattern;

  /// Who queued the item: the calling agent's quest, run and session (tomAi_addQueueItem, tomAi_sendItemToQuest), or the run and session the user chose in the todo panel. A todo the item completes sends its done notification (its notify_prompt) next into this run and session, unless its on_done notify sends it to the filed-by quest and run.
  @Field(key: 'queued-by')
  QueuePromptQueuedBy? queuedBy;

  /// The running queue item whose turn queued this one: the queue-position rule puts a turn's items directly after it, in the order queued, before its lane's process-move marker.
  @Field(key: 'queued-by-item')
  String? queuedByItem;

  /// A process item (collab_execution 04_cex4): it runs the process `id` on the todo `todo` (`<quest>/<id>` or a bare id of the item's quest), prompt after prompt; the todo's `processes` entry holds the position, marked `queuedBy` with this item. `input`: what a prompt process works on.
  QueuePromptProcess? process;

  /// The work type pin (collab_execution 05_cex3): a process id or `none`, taken instead of the looked-up work type when the item starts.
  @Field(key: 'work-type')
  String? workType;

  /// A chat panel Send routed through the queue: it takes the chat-prompt work type.
  @Field(key: 'work-type-category', values: ['chatPrompt'])
  String? workTypeCategory;

  /// How the process of a queued todo, group or <prefix>* walk was chosen (release_cycles 02b_rcy4): none (a plain prompt item), workType (the work type, looked up when it runs) or explicit (the process in work-type). A walk with a choice starts the process on each walked todo in turn.
  @Field(key: 'process-choice', values: ['none', 'workType', 'explicit'])
  String? processChoice;

  /// The item's leases (06_cex5): what it holds per scope (`held`: scope item, group, todo or hold, the holder, the resources and repositories), what it waits for (`wait`), what runs without a lease after Proceed anyway (`notProtected`) or uncoordinated (`notCoordinated`), the packages the listing does not know (`unknownPackages`), the units taken (`taken`), the current todo and the todo after which the group's hold goes (`currentTodo`, `freeAfter`), the action its unit decides (`action`) and a group unit's id (`group`).
  @Field(key: 'lease-work')
  QueuePromptLeaseWork? leaseWork;

  /// The branches the item's unit works on (06_cex3): the unit they were made for (`preparedFor`), the plan (`plan`: kind, id, release, endsWithUnit), each repository's worktree (`worktrees`), the merge item or merge todo appended for a branch that ends with the unit (`mergeItem`, `mergeTodo`).
  @Field(key: 'branch-work')
  QueuePromptBranchWork? branchWork;

  /// What the item's start did with its work type: the process it became a process item of, `none`, or `skipped` (the run follows a user-led process).
  @Field(key: 'work-type-applied')
  String? workTypeApplied;

  /// What a process item has done: its status, the prompts it sent, the levels it ran (each with status and prompts), how it found the todo's entry (`started`), the prompt in flight and its answer (`sent`), the levels whose input template went out, a loop step's progress by position, the judge of a gate.
  @Field(key: 'process-progress')
  QueuePromptProcessProgress? processProgress;

  /// Why a process item is held (shown in its header): run-busy, a todo hold, a lease wait, a phase hold, an open ask, a child's Wait, needs attention, a failed child.
  @Field(key: 'process-hold')
  QueuePromptProcessHold? processHold;

  /// A process item's process `settings`, applied to its run while it runs (collab_execution 04_cex7): the run, the settings, the switches a mechanism took, when; restored when it ends, is aborted or removed, applied again on a reload.
  @Field(key: 'process-settings')
  QueuePromptProcessSettings? processSettings;

  /// A step's child: queued by a prompt of the process item `item` into its own lane without a position, at the position `position`.
  @Field(key: 'process-child')
  QueuePromptProcessChild? processChild;

  /// A message (collab_execution 02_cex2): queued at the front of its lane; it runs in a process item's between-prompts slot.
  bool? message;

  /// A message item's payload (collab_execution 07_cex2, utils/agentMessages.ts): an exchange's ask / tell / wait, an event (from the extension, opening no exchange) or a supervisor's reminder; always with message: true.
  @Field(key: 'agent-message')
  QueuePromptAgentMessage? agentMessage;

  /// When the item first went out (ISO date-time): a todo it completes counts the commits since then.
  @Field(key: 'started-at')
  String? startedAt;

  /// An item of the informed session default@quest-keeper: its read-in, a compaction or its re-seed, a what-changed prompt or a heartbeat; the items based on that session wait for the open ones.
  @Field(key: 'keeper-kind', values: ['read-in', 'compaction', 'reseed', 'what-changed', 'heartbeat'])
  String? keeperKind;

  /// What the guideline levels noted for the todos the item sent, once per todo: a package the listing does not know, package types whose choices of one aspect meet.
  @Field(key: 'guideline-notes', itemMinLength: 1)
  List<String>? guidelineNotes;

  /// A walk's stage item (no longer created: a walk sends its stages itself, walk-stage-runs): a GROUP walk's group start or group end, or a todo's finished prompt; the todo it belongs to.
  @Field(key: 'walk-stage')
  QueuePromptWalkStage? walkStage;

  /// What a walk item has done of its stages: the group start and end, the todos whose finished prompt it sent, a single todo's review.
  @Field(key: 'walk-stages-done')
  QueuePromptWalkStagesDone? walkStagesDone;

  /// The stages the walk item sent itself, in order (its answer chips): the group start, each todo's finished prompt, the group end, a single todo's review; each with its text and answer.
  @Field(key: 'walk-stage-runs')
  List<QueuePromptWalkStageRun>? walkStageRuns;

  /// The index into walk-stage-runs of the stage in flight, or answered and not yet settled; a stage without an answer is sent again when the item goes on (a reload, a Stop, a failed send).
  @Field(key: 'walk-stage-active', minimum: 0)
  int? walkStageActive;

  /// A judge item: the id of the process-move marker whose agent-decided gate it decides before the marker moves; a judge that fails leaves the decision to the user.
  @Field(key: 'gate-judge-marker', minLength: 1)
  String? gateJudgeMarker;

  /// What the item holds: one todo (a TODO item, repeat count todo:<quest>/<id>), a todo group's members (a GROUP item, group:<quest>/<id>), a <prefix>* walk, a repeated prompt, a chat send, or a plain prompt. Written from the item's fields on every save; derived for an entry written before it.
  @Field(key: 'item-kind', values: ['todo', 'group', 'prefix', 'iteration', 'chat', 'prompt'])
  String? itemKind;

  /// The ask tool call the item's turn waits in (tomAi_askUser, tomAi_askUserPicker, tomAi_askInMdBrowser), kept while it is open: after a window reload the ask is shown again and its answer continues the item in its session.
  @Field(key: 'open-ask')
  QueuePromptOpenAsk? openAsk;

  /// The todos the item's walk claimed and sent, in order. A todo walk reads it with the repetition answers to know what it ran (a manual repeated todo and a checked group member are sent once).
  @Field(key: 'walked-todos')
  List<String>? walkedTodos;

  /// A GROUP item's members chosen by hand: checked (sent whatever their status) and unchecked (never sent). A member without a choice follows the walk's rules.
  @Field(key: 'group-selection')
  QueuePromptGroupSelection? groupSelection;

  /// A process item: the work of a process step (the prompt Proceed queues, its process-move marker, what a step queues with processItem: true). It does not count towards the quest refresh and triggers no due refresh.
  @Field(key: 'process-item')
  bool? processItem;

  /// The repeat count resolved from a variable name or a <prefix>* walk (runtime).
  @Field(key: 'resolved-repeat-count')
  num? resolvedRepeatCount;

  /// A <prefix>* walk: the todo the current repetition runs.
  @Field(key: 'repeat-todo-id')
  String? repeatTodoId;

  /// The longest a turn of the item waits for its own background work, in minutes; 0 = no wait.
  @Field(key: 'background-wait-limit-minutes', minimum: 0)
  num? backgroundWaitLimitMinutes;

  /// While a turn of the sending item waits for its background work: since when, the limit, the running tasks (runtime).
  @Field(key: 'background-wait')
  QueuePromptBackgroundWait? backgroundWait;

  /// The messages the user wrote to the item's waiting turn from the item (tomAi_waitFor or its background work), with the agent's answer where known (runtime).
  @Field(key: 'wait-messages')
  List<QueuePromptWaitMessage>? waitMessages;

  /// While a turn of the sending item waits in tomAi_waitFor: the reason, since and until when (runtime).
  @Field(key: 'waiting-for')
  QueuePromptWaitingFor? waitingFor;

  /// Interrupt for continuation, soft (vscimpb112): while sending, the request and the held tool result; on an interrupted item, what the lost or hard-interrupted turn held, for the resend.
  @Field(key: 'soft-interrupt')
  QueuePromptSoftInterrupt? softInterrupt;

  /// The conversation the item's current turn runs in (the Agent SDK session id from its first message).
  @Field(key: 'turn-session-id')
  String? turnSessionId;

  /// The item was hard-interrupted or its turn lost: its resend starts with the interrupted note and continues the conversation turn-session-id names.
  @Field(key: 'interrupt-note')
  bool? interruptNote;

  /// A prompt of the item is in flight; after a VS Code restart or window reload the item is resent (its last dispatched stage), not started afresh (pefix14).
  @Field(key: 'awaiting-answer')
  bool? awaitingAnswer;

  /// The item's turn was cut short by a restart or reload; its resend carries the restart note (pefix14).
  @Field(key: 'restart-resume')
  bool? restartResume;

  /// Direct API / Local LLM: the file holding the conversation a soft interrupt held, continued after a restart.
  @Field(key: 'held-conversation-file')
  String? heldConversationFile;

  /// The transport this prompt goes out on; absent: the item's, else the queue default.
  @Field(values: ['anthropic'])
  String? transport;

  /// The Anthropic profile the prompt runs with.
  @Field(key: 'anthropic-profile-id')
  String? anthropicProfileId;

  /// The Anthropic (or Local LLM) configuration the prompt runs with.
  @Field(key: 'anthropic-config-id')
  String? anthropicConfigId;

  /// The role the item's stages run as (a folder of _ai/roles/): after its todo's role, before the process step's role, the run's default role and the chat variable role.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? role;

  /// The item's guideline choices (the item level, under its todo's): an aspect section (a folder name under `_ai/aspect_guidelines/`) mapped to an option's short name, or to `remove`. A section without an entry inherits from the higher levels. Several choices are a list: it replaces the levels below's choices, or adds to them when every entry starts with `+` (`[+react]`); a single choice stays a string.
  @Field(keyPattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$')
  @OneOf([
    Shape.string(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$'),
    Shape.listOf(Shape.string(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$'), unique: true),
  ])
  Map<String, Object>? guidelines;

  /// The named session the item runs in: its name, or the spec it is created from on first dispatch.
  @OneOf([Shape.string(), QueueSessionSpec])
  Object? session;

  /// The process position the item runs as (a Proceed prompt and what it queued): the quest, its process state, the Proceed it belongs to, the stack level and the run.
  @Field(key: 'process-run')
  QueuePromptProcessRun? processRun;

  /// The process run of the quest the item belongs to (its lane and queue tab); absent: default.
  String? run;

  /// The older key of a process-move marker (read; the queue writes `control: {kind: process-move, move}`): never sent to a model; when the queue reaches it with its step's items done it moves the process.
  @Field(key: 'process-move')
  QueuePromptProcessMove? processMove;

  /// A control item (src/utils/queueControlItems.ts): never sent to a model. When its lane reaches it with every earlier item of its run sent it starts / pauses / interrupts / resumes a run (`run: '*'`: every run of every open window but its own), silences or unsilences the workspace, notifies the user, waits (for a todo, a run, a barrier, a time, the user, notification names, a release phase todo's phase hold), writes notification names, sets a chat variable, a guideline choice or night mode, proceeds a run's process, refreshes the quest or delivers an item to another quest; a process move (`move`) moves the quest's process once its step's items are done.
  QueuePromptControl? control;

  /// A wait-time control item: when it stops waiting (ISO), fixed when its lane reached it.
  @Field(key: 'control-until')
  String? controlUntil;

  /// A wait-user control item: when its checkpoint opened (ISO).
  @Field(key: 'control-opened-at')
  String? controlOpenedAt;

  /// A control item's requests to other windows it waits on (their replies), kept over a reload of the window: run again, it waits for these instead of sending again.
  @Field(key: 'control-requests')
  List<QueuePromptControlRequest>? controlRequests;

  /// How a control item's requests to other windows ended, for its body (kept once it is done).
  @Field(key: 'control-report')
  List<QueuePromptControlReportEntry>? controlReport;

  /// The member of its walked group (a GROUP item's, a group process's) the item pauses at: when the walk or loop would start it, or a member after it, the run's auto-send goes off and the mark is cleared.
  @Field(key: 'pause-at-todo')
  String? pauseAtTodo;

  /// The prompt sent after a window reload, queued by that window (vscimpb109).
  @Field(key: 'reload-prompt')
  QueuePromptReloadPrompt? reloadPrompt;

  /// The answer the direct (Anthropic) transport returned for this prompt.
  @Field(key: 'answer-text')
  String? answerText;

  /// A chat send shown in the queue: where it was sent from.
  @Field(key: 'chat-source')
  String? chatSource;

  /// Where the prompt came from (09_cex9): its run, session, the base of a fresh session, fresh, profile, template, role, guideline choices, mode (now, when-reached) and queue place (end, top, next). While the item is sent: its run's chat variables prompt-origin-*.
  @Field(key: 'prompt-origin')
  QueuePromptPromptOrigin? promptOrigin;

  /// The prompt process the item runs through (09_cex9, set by the extension).
  @Field(key: 'item-process')
  QueuePromptItemProcess? itemProcess;

  /// A chat send shown in the queue: the window that runs it.
  @Field(key: 'chat-window-id')
  String? chatWindowId;

  /// Queued with a queue button of the @CHAT panel (Save to Queue, Queue next): the subpanel (anthropic). The queue editor's From the chat panel filter shows these and the chat sends.
  @Field(key: 'from-chat-panel')
  String? fromChatPanel;

  /// The todo the main prompt's dispatch set in-progress, and the status it overwrote (put back when the run ends without an answer).
  @Field(key: 'todo-claim')
  QueuePromptTodoClaim? todoClaim;

  /// What the claimed todo's chat variables and the `todo` variable were before its iteration set them: written back to `run` when the claim is settled or released ('' removes a variable).
  @Field(key: 'todo-chat-restore')
  QueuePromptTodoChatRestore? todoChatRestore;

  /// The main prompt's answer of each repetition (a walk: per todo).
  @Field(key: 'repetition-answers')
  List<QueuePromptRepetitionAnswer>? repetitionAnswers;

  /// The latest main answer's turn ended with background work still running.
  @Field(key: 'answer-background-left')
  bool? answerBackgroundLeft;

  /// Continuations a <prefix>* walk iteration gets when its todo is not completed after the turn.
  @Field(key: 'walk-continuations', minimum: 0)
  num? walkContinuations;

  /// While the entry is `todo-blocked`: the todo it is held at and what that waits for.
  @Field(key: 'blocked-on')
  String? blockedOn;

  /// While the entry is `todo-blocked`: the id of the todo it is held at.
  @Field(key: 'blocked-todo')
  String? blockedTodo;

  /// Held at its end with open members (todo-blocked): a walk over a group or a process item over a group had nothing left to send while members were neither completed nor cancelled. It sends no group end and releases nothing waiting for it until they are done or the user accepts them.
  @Field(key: 'group-open')
  QueuePromptGroupOpen? groupOpen;

  /// The user accepted the open members: the walk or process finishes, the group stays open and its notes say so.
  @Field(key: 'group-open-accepted')
  bool? groupOpenAccepted;

  /// The entry's hold (todo-blocked or decision-needed) switched its run's auto-send off: the queue switches it on again once the hold is over, unless the run's auto-resume-held is off or its auto-send was set since.
  @Field(key: 'hold-paused-run')
  bool? holdPausedRun;

  /// Items were placed in front of the held entry and its hold had switched the run's auto-send off: the queue switched it on again so they are sent. Once they are done the entry's gate runs again; held again, the run's auto-send goes off again.
  @Field(key: 'hold-lent-auto-send')
  bool? holdLentAutoSend;

  /// Todos the user skipped on the held entry (Continue): its walk passes them.
  @Field(key: 'skipped-todos')
  List<String>? skippedTodos;

  /// Todos the user runs anyway on the held entry (Run anyway): their blockers do not hold.
  @Field(key: 'ignore-block-todos')
  List<String>? ignoreBlockTodos;

  /// A walk iteration still unfinished after its continuations: why the item stopped.
  @Field(key: 'needs-attention')
  String? needsAttention;

  /// Free-form metadata attributes for tracking UI state and other data
  @UnionOf([JsonType.object])
  Object? metadata;

  /// Runtime execution tracking state
  QueueExecutionState? execution;
}

class QueuePromptFileRef {
  /// Path to a *.queue.yaml file
  @Field(required: true)
  String file = '';

  /// Prompt ID within the referenced file (optional, defaults to main-prompt)
  @Field(key: 'prompt-id')
  String? promptId;
}

/// Maps a decision value to a prompt to continue with
class QueueCaseMapping {
  /// Value to match (regex allowed). Special value 'default' matches all unmatched values.
  @Field(required: true)
  String value = '';

  /// Reference to the prompt to execute when this value matches
  @Field(key: 'prompt-ref', required: true)
  @OneOf([Shape.string(), QueuePromptFileRef])
  late Object promptRef;
}

/// Who queued the item: the calling agent's quest, run and session (tomAi_addQueueItem, tomAi_sendItemToQuest), or the run and session the user chose in the todo panel. A todo the item completes sends its done notification (its notify_prompt) next into this run and session, unless its on_done notify sends it to the filed-by quest and run.
class QueuePromptQueuedBy {
  @Field(required: true)
  String quest = '';

  @Field(required: true)
  String run = '';

  /// Unset: the run's queue default session.
  String? session;

  /// The todo panel that queued it had its Done notification box on: a todo without a notify_prompt sends the configured done-notification template.
  @Field(constValue: true)
  bool? withTemplate;
}

/// A process item (collab_execution 04_cex4): it runs the process `id` on the todo `todo` (`<quest>/<id>` or a bare id of the item's quest), prompt after prompt; the todo's `processes` entry holds the position, marked `queuedBy` with this item. `input`: what a prompt process works on.
class QueuePromptProcess {
  @Field(required: true)
  String id = '';

  @Field(required: true)
  String todo = '';

  /// The todo the item was queued for when it runs on a generated wrapper around it (`todo` is then the wrapper), `<quest>/<id>`.
  String? wraps;

  QueuePromptProcessInput? input;
}

class QueuePromptProcessInput {
  @Field(required: true, values: ['prompt', 'todo', 'group', 'release-todo', 'issue'])
  String kind = '';

  String? text;

  String? issue;
}

/// The item's leases (06_cex5): what it holds per scope (`held`: scope item, group, todo or hold, the holder, the resources and repositories), what it waits for (`wait`), what runs without a lease after Proceed anyway (`notProtected`) or uncoordinated (`notCoordinated`), the packages the listing does not know (`unknownPackages`), the units taken (`taken`), the current todo and the todo after which the group's hold goes (`currentTodo`, `freeAfter`), the action its unit decides (`action`) and a group unit's id (`group`).
class QueuePromptLeaseWork {
  List<QueuePromptLeaseWorkHeld>? held;

  bool? proceedAnyway;

  List<String>? notProtected;

  List<String>? notCoordinated;

  List<String>? unknownPackages;

  @UnionOf([JsonType.object])
  Object? wait;

  List<String>? taken;

  String? currentTodo;

  String? freeAfter;

  @Field(values: ['claim', 'check', 'none'])
  String? action;

  String? group;
}

@Open()
class QueuePromptLeaseWorkHeld {}

/// The branches the item's unit works on (06_cex3): the unit they were made for (`preparedFor`), the plan (`plan`: kind, id, release, endsWithUnit), each repository's worktree (`worktrees`), the merge item or merge todo appended for a branch that ends with the unit (`mergeItem`, `mergeTodo`).
class QueuePromptBranchWork {
  String? preparedFor;

  @UnionOf([JsonType.object])
  Object? plan;

  Map<String, String>? worktrees;

  String? mergeItem;

  String? mergeTodo;
}

/// What a process item has done: its status, the prompts it sent, the levels it ran (each with status and prompts), how it found the todo's entry (`started`), the prompt in flight and its answer (`sent`), the levels whose input template went out, a loop step's progress by position, the judge of a gate.
class QueuePromptProcessProgress {
  @Field(required: true, values: ['running', 'finished', 'aborted'])
  String status = '';

  @Field(required: true, minimum: 0)
  int prompts = 0;

  @Field(required: true)
  List<QueuePromptProcessProgressLevel> levels = [];

  QueuePromptProcessProgressStarted? started;

  QueuePromptProcessProgressSent? sent;

  List<String>? inputSent;

  /// The phase holds the user passed with Proceed anyway: `<release phase todo>#<phase>`.
  List<String>? phaseHoldPassed;

  Map<String, QueuePromptProcessProgressLoopEntry>? loops;

  QueuePromptProcessProgressJudge? judge;

  /// What the process item did, in order (its nested display): prompts with their answers, a between-prompts slot's items, the judge queued, a decision taken; the last 80.
  List<QueuePromptProcessProgressHistory>? history;
}

class QueuePromptProcessProgressLevel {
  @Field(required: true)
  String process = '';

  @Field(required: true, values: ['running', 'finished', 'aborted'])
  String status = '';

  @Field(required: true, minimum: 0)
  int prompts = 0;
}

class QueuePromptProcessProgressStarted {
  @Field(required: true)
  bool created = false;

  JsonValue? position;

  String? at;
}

class QueuePromptProcessProgressSent {
  @Field(required: true)
  String position = '';

  @Field(required: true, values: ['pending', 'answered', 'failed'])
  String answer = '';
}

class QueuePromptProcessProgressLoopEntry {
  @Field(required: true)
  Map<String, String> finished = {};

  @Field(required: true, minimum: 0)
  int iterations = 0;

  @Field(minimum: 0)
  int? startMembers;

  @Field(minimum: 0)
  int? lastPhase;
}

class QueuePromptProcessProgressJudge {
  @Field(required: true)
  String position = '';

  @Field(required: true, values: ['queued', 'finished', 'user-first'])
  String status = '';

  String? item;

  /// Who decides (07_cex4); default the judge.
  @Field(values: ['judge', 'coordinator', 'questKeeper'])
  String? deputy;

  /// The decision: gate, repeat, decision, subprocess.
  String? kind;

  /// When the question went to the deputy (its patience counts from here).
  String? since;

  /// With user-first: when the user's first chance ends and the deputy takes over.
  String? until;
}

class QueuePromptProcessProgressHistory {
  @Field(required: true, values: ['prompt', 'slot', 'judge', 'decision'])
  String kind = '';

  String? at;

  @Field(required: true)
  String position = '';

  String? todo;

  @Field(minimum: 0)
  int? depth;

  String? prompt;

  String? answer;

  List<QueuePromptProcessProgressHistoryItem>? items;

  String? text;
}

class QueuePromptProcessProgressHistoryItem {
  @Field(required: true)
  String id = '';

  @Field(required: true, values: ['child', 'message', 'next', 'judge'])
  String why = '';
}

/// Why a process item is held (shown in its header): run-busy, a todo hold, a lease wait, a phase hold, an open ask, a child's Wait, needs attention, a failed child.
class QueuePromptProcessHold {
  @Field(
    required: true,
    values: [
      'run-busy',
      'todo-blocked',
      'decision-needed',
      'lease-wait',
      'phase-hold',
      'wait',
      'needs-attention',
      'ask-user',
      'child-failed',
      'group-open',
    ],
  )
  String kind = '';

  @Field(required: true)
  String text = '';

  String? since;
}

/// Held at its end with open members (todo-blocked): a walk over a group or a process item over a group had nothing left to send while members were neither completed nor cancelled. It sends no group end and releases nothing waiting for it until they are done or the user accepts them.
class QueuePromptGroupOpen {
  /// The group (a group todo's id, or `<prefix>*`).
  @Field(required: true)
  String group = '';

  /// The groups (`<quest>/<id>`) whose notes an acceptance writes.
  List<String>? groups;

  /// The open members, with the reason each was passed.
  @Field(required: true)
  List<QueuePromptGroupOpenMember> members = [];

  /// When it began to hold (ISO).
  String? since;

  /// Its Needs attention entry.
  String? attention;
}

/// An open member of a group the item is held at, with the reason it was passed.
class QueuePromptGroupOpenMember {
  @Field(required: true)
  String id = '';

  @Field(
    required: true,
    values: [
      'user action',
      'unchecked by hand',
      'skipped by hand',
      'needs attention',
      'blocked',
      'decision-needed',
      'reference missing',
      'run elsewhere',
      'not reached',
    ],
  )
  String reason = '';

  /// For blocked: what blocks it.
  String? detail;
}

/// A process item's process `settings`, applied to its run while it runs (collab_execution 04_cex7): the run, the settings, the switches a mechanism took, when; restored when it ends, is aborted or removed, applied again on a reload.
class QueuePromptProcessSettings {
  @Field(required: true)
  String run = '';

  @Field(required: true)
  @UnionOf([JsonType.object])
  late Object settings;

  List<String>? applied;

  String? at;
}

/// A step's child: queued by a prompt of the process item `item` into its own lane without a position, at the position `position`.
class QueuePromptProcessChild {
  @Field(required: true)
  String item = '';

  @Field(required: true)
  String position = '';
}

/// A message item's payload (collab_execution 07_cex2, utils/agentMessages.ts): an exchange's ask / tell / wait, an event (from the extension, opening no exchange) or a supervisor's reminder; always with message: true.
class QueuePromptAgentMessage {
  @Field(required: true, values: ['ask', 'tell', 'wait', 'event', 'reminder', 'deputy-question'])
  String kind = '';

  /// <quest>/<run> of the sender, or extension.
  @Field(required: true)
  String from = '';

  /// The exchange it delivers (x-<yymmdd>-<n>).
  @Field(key: 'exchange-id')
  String? exchangeId;

  String? group;

  /// The message's data (any JSON value); a combined event's: the list of its events' data.
  JsonValue? data;

  /// An event's release <product>@<version>: the events of one release for one run wait as one item.
  String? release;

  /// How many events were joined into the item.
  @Field(minimum: 2)
  int? events;

  /// A reminder's exchanges.
  List<String>? exchanges;

  /// The message as written, without the head and the answer line of the item's text.
  String? body;
}

/// A walk's stage item (no longer created: a walk sends its stages itself, walk-stage-runs): a GROUP walk's group start or group end, or a todo's finished prompt; the todo it belongs to.
class QueuePromptWalkStage {
  @Field(required: true, values: ['group-start', 'group-end', 'todo-finished'])
  String kind = '';

  @Field(required: true, minLength: 1)
  String quest = '';

  @Field(required: true, minLength: 1)
  String todo = '';
}

/// What a walk item has done of its stages: the group start and end, the todos whose finished prompt it sent, a single todo's review.
class QueuePromptWalkStagesDone {
  bool? start;

  bool? end;

  @Field(itemMinLength: 1)
  List<String>? finished;

  bool? review;
}

class QueuePromptWalkStageRun {
  @Field(required: true, values: ['group-start', 'group-end', 'todo-finished', 'review'])
  String kind = '';

  @Field(required: true, minLength: 1)
  String quest = '';

  @Field(required: true, minLength: 1)
  String todo = '';

  @Field(required: true)
  String text = '';

  /// When the stage was first sent.
  @Field(required: true)
  String at = '';

  String? answer;

  @Field(key: 'answered-at')
  String? answeredAt;

  /// The role the stage runs as (a review: the reviewer).
  String? role;

  /// The session the stage runs in (a review: the reviewer's).
  String? session;
}

/// The ask tool call the item's turn waits in (tomAi_askUser, tomAi_askUserPicker, tomAi_askInMdBrowser), kept while it is open: after a window reload the ask is shown again and its answer continues the item in its session.
class QueuePromptOpenAsk {
  @Field(required: true, values: ['tomAi_askUser', 'tomAi_askUserPicker', 'tomAi_askInMdBrowser'])
  String tool = '';

  /// The tool's input as the turn called it.
  @Field(required: true)
  @UnionOf([JsonType.object])
  late Object input;

  /// The window that shows the ask; a reload or another window takes it over once that window is gone.
  @Field(key: 'window-id')
  String? windowId;

  @Field(key: 'started-at')
  String? startedAt;
}

/// A GROUP item's members chosen by hand: checked (sent whatever their status) and unchecked (never sent). A member without a choice follows the walk's rules.
class QueuePromptGroupSelection {
  List<String>? checked;

  List<String>? unchecked;
}

/// While a turn of the sending item waits for its background work: since when, the limit, the running tasks (runtime).
class QueuePromptBackgroundWait {
  /// ISO timestamp
  String? since;

  @Field(key: 'limit-minutes')
  num? limitMinutes;

  /// ISO timestamp
  @Field(key: 'limit-from')
  String? limitFrom;

  bool? unlimited;

  List<QueuePromptBackgroundWaitItem>? items;
}

class QueuePromptBackgroundWaitItem {
  String? id;

  String? kind;

  String? description;

  String? command;

  @Field(key: 'output-file')
  String? outputFile;
}

class QueuePromptWaitMessage {
  /// ISO timestamp
  @Field(required: true)
  String at = '';

  @Field(required: true, values: ['waitFor', 'background'])
  String into = '';

  @Field(required: true)
  String text = '';

  String? answer;

  bool? resumed;
}

/// While a turn of the sending item waits in tomAi_waitFor: the reason, since and until when (runtime).
class QueuePromptWaitingFor {
  String? reason;

  String? details;

  /// ISO timestamp
  String? since;

  /// ISO timestamp
  String? until;
}

/// Interrupt for continuation, soft (vscimpb112): while sending, the request and the held tool result; on an interrupted item, what the lost or hard-interrupted turn held, for the resend.
class QueuePromptSoftInterrupt {
  /// ISO timestamp
  @Field(key: 'requested-at')
  String? requestedAt;

  /// ISO timestamp
  @Field(key: 'held-at')
  String? heldAt;

  @Field(values: ['tool', 'question', 'wait'])
  String? kind;

  String? tool;

  @Field(key: 'held-result')
  String? heldResult;
}

class QueueSessionSpec {
  @Field(required: true)
  String name = '';

  String? basedOn;

  String? mode;

  String? profile;
}

/// The process position the item runs as (a Proceed prompt and what it queued): the quest, its process state, the Proceed it belongs to, the stack level and the run.
class QueuePromptProcessRun {
  @Field(required: true)
  String quest = '';

  @Field(required: true)
  @UnionOf([JsonType.object])
  late Object state;

  String? proceedId;

  num? level;

  String? run;
}

/// The older key of a process-move marker (read; the queue writes `control: {kind: process-move, move}`): never sent to a model; when the queue reaches it with its step's items done it moves the process.
class QueuePromptProcessMove {
  @Field(required: true)
  String kind = '';

  @UnionOf([JsonType.string, JsonType.number])
  Object? level;

  @Field(required: true)
  String label = '';

  @Field(required: true)
  String to = '';
}

/// A control item (src/utils/queueControlItems.ts): never sent to a model. When its lane reaches it with every earlier item of its run sent it starts / pauses / interrupts / resumes a run (`run: '*'`: every run of every open window but its own), silences or unsilences the workspace, notifies the user, waits (for a todo, a run, a barrier, a time, the user, notification names, a release phase todo's phase hold), writes notification names, sets a chat variable, a guideline choice or night mode, proceeds a run's process, refreshes the quest or delivers an item to another quest; a process move (`move`) moves the quest's process once its step's items are done.
class QueuePromptControl {
  @Field(
    required: true,
    values: [
      'process-move',
      'run-start',
      'run-pause',
      'run-interrupt',
      'run-resume',
      'silence',
      'unsilence',
      'notify',
      'wait-todo',
      'wait-run',
      'barrier',
      'wait-time',
      'wait-user',
      'set-variable',
      'set-aspect',
      'night-mode',
      'proceed',
      'heartbeat',
      'send-to-quest',
      'notify-names',
      'wait-notifications',
      'phase-hold',
    ],
  )
  String kind = '';

  /// The quest of the target window (another open window of this machine); unset: this window; '*' every open window (set-aspect, night-mode); send-to-quest: the quest delivered to.
  String? quest;

  /// The target run; '*' every run of every open window but the item's own (pause, interrupt).
  String? run;

  /// run-interrupt / silence: cancel the running turns now instead of holding them at their next hold point.
  bool? hard;

  /// notify: the message; ${quest}, ${run}, ${itemTitle}, ${itemOutcome}, ${todoId}, ${todoTitle}, ${todoStatus}. wait-user: what you are to do before Continue.
  String? text;

  /// notify / wait-user: the bold subject line.
  String? title;

  /// wait-todo: the todo, <quest>/<id> or <id> of this quest.
  String? todo;

  /// wait-run: an item of this window, waited for until it is sent.
  String? item;

  /// barrier: the rendezvous' name; set-variable: the chat variable.
  String? name;

  /// barrier: how many lanes must reach it.
  @Field(minimum: 2)
  int? count;

  /// wait-time: HH:MM (the next such time) or a date-time.
  String? at;

  /// wait-time: how many minutes from when the lane reaches it.
  num? minutes;

  /// set-variable: the value ('' deletes).
  String? value;

  /// set-aspect: the aspect.
  String? aspect;

  /// set-aspect: its choice ('' back to the inherited one).
  String? choice;

  /// night-mode: on or off.
  bool? on;

  /// send-to-quest: tomAi_sendItemToQuest's arguments without quest.
  @UnionOf([JsonType.object])
  Object? send;

  @Field(values: ['auto', 'vscode', 'telegram', 'statusbar'])
  String? channel;

  @Field(values: ['info', 'warning', 'error'])
  String? urgency;

  /// notify-names / wait-notifications: the notification names (letters, digits, `_`, `.`, `-`).
  List<String>? names;

  /// notify-names / wait-notifications: the release (`<product>@<version>`) the names belong to.
  String? release;

  /// notify-names: any JSON written with each name.
  JsonValue? data;

  /// wait-notifications: minutes after which the wait turns to error and needs attention; unset: no timeout.
  num? timeoutMinutes;

  /// phase-hold: the release todo.
  String? releaseTodo;

  /// phase-hold: the release phase todo.
  String? phaseTodo;

  /// phase-hold: the phase (0 the first) the hold stands before.
  @Field(minimum: 0)
  int? phase;

  QueuePromptControlMove? move;
}

@Open()
class QueuePromptControlMove {
  @Field(required: true)
  String kind = '';

  @UnionOf([JsonType.string, JsonType.number])
  Object? level;

  @Field(required: true)
  String label = '';

  @Field(required: true)
  String to = '';
}

class QueuePromptControlRequest {
  @Field(required: true)
  String id = '';

  @Field(required: true)
  String file = '';

  /// A window id, or `quest <id>` (whichever window of the quest is open).
  @Field(required: true)
  String to = '';

  @Field(key: 'sent-at')
  num? sentAt;

  /// The reply it read, recorded at once: a reload of the window keeps it (the reply file is removed once read).
  QueuePromptControlReply? reply;
}

/// The reply a control item's request read.
class QueuePromptControlReply {
  bool? ok;

  @Field(required: true)
  String window = '';

  String? quest;

  String? at;
}

/// How one of a control item's requests to another window ended.
class QueuePromptControlReportEntry {
  @Field(required: true)
  String to = '';

  @Field(required: true, values: ['confirmed', 'refused', 'unknown', 'withdrawn'])
  String state = 'confirmed';

  String? window;

  String? at;
}

/// The prompt sent after a window reload, queued by that window (vscimpb109).
class QueuePromptReloadPrompt {
  @Field(key: 'window-id', required: true)
  String windowId = '';
}

/// Where the prompt came from (09_cex9): its run, session, the base of a fresh session, fresh, profile, template, role, guideline choices, mode (now, when-reached) and queue place (end, top, next). While the item is sent: its run's chat variables prompt-origin-*.
class QueuePromptPromptOrigin {
  @Field(required: true)
  String run = '';

  String? session;

  @Field(key: 'base-session')
  String? baseSession;

  bool? fresh;

  String? profile;

  String? template;

  String? role;

  @UnionOf([JsonType.object])
  Object? guidelines;

  @Field(required: true, values: ['now', 'when-reached'])
  String mode = '';

  @Field(values: ['end', 'top', 'next'])
  String? place;
}

/// The prompt process the item runs through (09_cex9, set by the extension).
class QueuePromptItemProcess {
  @Field(required: true)
  String process = '';

  @Field(values: ['now', 'when-reached'])
  String? mode;
}

/// The todo the main prompt's dispatch set in-progress, and the status it overwrote (put back when the run ends without an answer).
class QueuePromptTodoClaim {
  @Field(required: true)
  String quest = '';

  @Field(required: true)
  String todo = '';

  @Field(key: 'prior-status')
  String? priorStatus;

  /// ISO timestamp
  @Field(key: 'claimed-at')
  String? claimedAt;

  bool? released;
}

/// What the claimed todo's chat variables and the `todo` variable were before its iteration set them: written back to `run` when the claim is settled or released ('' removes a variable).
class QueuePromptTodoChatRestore {
  @Field(required: true)
  String run = '';

  @Field(required: true)
  Map<String, String> values = {};
}

class QueuePromptRepetitionAnswer {
  /// The todo id, or the repetition number.
  @Field(required: true)
  String key = '';

  @Field(required: true)
  String text = '';

  /// ISO timestamp
  @Field(required: true)
  String at = '';

  @Field(key: 'background-left')
  bool? backgroundLeft;

  num? continuations;

  List<String>? earlier;

  /// The profile the repetition ran with when its todo named one.
  String? profile;
}

/// Runtime execution tracking
class QueueExecutionState {
  /// ISO timestamp when the prompt was sent
  @Field(key: 'sent-at', type: 'date-time')
  String? sentAt;

  /// Error message if execution failed
  String? error;

  /// Number of follow-ups already sent
  @Field(key: 'follow-up-index', defaultValue: 0)
  num? followUpIndex;

  /// The item's run (a fresh start is a new run).
  @Field(key: 'run-id')
  String? runId;

  /// The iteration count within the run.
  @Field(key: 'iteration-seq')
  num? iterationSeq;

  /// Rate-limit waiting: the instant the item retries.
  @Field(key: 'waiting-until')
  String? waitingUntil;

  /// Rate-limit waiting: the reset as the provider stated it.
  @Field(key: 'waiting-reset-label')
  String? waitingResetLabel;

  /// Rate-limit waiting: the profile whose limit parked the item; only items that would run on it are held, and a turn that succeeds on it releases the item.
  @Field(key: 'waiting-profile')
  String? waitingProfile;

  /// Rate-limit waiting: the limit that parked the item (five_hour, seven_day, seven_day_opus, seven_day_sonnet, ...).
  @Field(key: 'waiting-limit-type')
  String? waitingLimitType;

  /// A stage stopped by a rejected subscription limit: the profile, the limit, its reset and the message (tom_vscode_extension src/utils/outOfBudget.ts).
  @Field(key: 'subscription-limit')
  QueueExecutionStateSubscriptionLimit? subscriptionLimit;

  /// Backoff retry: the attempt number.
  @Field(key: 'retry-attempt')
  num? retryAttempt;

  /// Backoff retry: the instant of the next attempt.
  @Field(key: 'retry-until')
  String? retryUntil;

  /// Every stage the item sent, oldest first (at most 200): its label, when, and the user message and system prompt as sent, as references into the queue folder's sent-prompts/ (tom_vscode_extension src/utils/sentPrompts.ts). The Recent Prompts panel's As sent view.
  @Field(key: 'sent-prompts')
  List<QueueExecutionStateSentPrompt>? sentPrompts;

  /// The last stage dispatched (its expanded text, transport and target), replayed by Resend.
  @Field(key: 'last-dispatched')
  QueueExecutionStateLastDispatched? lastDispatched;

  /// An interruption the last send ran into (rate limit, quota, overload, cancel, interrupt).
  QueueExecutionStateWarning? warning;
}

/// A stage stopped by a rejected subscription limit: the profile, the limit, its reset and the message (tom_vscode_extension src/utils/outOfBudget.ts).
class QueueExecutionStateSubscriptionLimit {
  @Field(key: 'profile-id', required: true)
  String profileId = '';

  @Field(key: 'profile-name')
  String? profileName;

  String? model;

  @Field(required: true)
  String session = '';

  @Field(required: true)
  String message = '';

  @Field(required: true)
  String at = '';

  @Field(key: 'limit-type', required: true)
  String limitType = '';

  /// ISO reset instant, when stated.
  @Field(key: 'resets-at')
  String? resetsAt;

  /// The reset as shown: the provider's wording, else local time.
  @Field(key: 'reset-label', required: true)
  String resetLabel = '';

  /// The profile the Continue on profile picker starts on: the stopped profile's fallback.
  @Field(key: 'suggested-profile-id')
  String? suggestedProfileId;

  /// The user chose Resume at reset.
  @Field(key: 'at-reset')
  bool? atReset;
}

class QueueExecutionStateSentPrompt {
  @Field(required: true)
  String label = '';

  @Field(key: 'sent-at', required: true)
  String sentAt = '';

  @Field(key: 'prompt-ref', pattern: r'^[0-9a-f]{20}$')
  String? promptRef;

  @Field(key: 'system-ref', pattern: r'^[0-9a-f]{20}$')
  String? systemRef;

  @Field(key: 'prompt-chars')
  num? promptChars;

  @Field(key: 'system-chars')
  num? systemChars;
}

/// The last stage dispatched (its expanded text, transport and target), replayed by Resend.
class QueueExecutionStateLastDispatched {
  @Field(required: true, values: ['prePrompt', 'main', 'followUp', 'walkStage'])
  String kind = '';

  @Field(key: 'pre-prompt-index')
  num? prePromptIndex;

  @Field(key: 'follow-up-index')
  num? followUpIndex;

  @Field(key: 'walk-stage-index')
  num? walkStageIndex;

  @Field(key: 'expanded-text', required: true)
  String expandedText = '';

  @Field(required: true, values: ['anthropic'])
  String transport = '';

  @Field(key: 'anthropic-profile-id')
  String? anthropicProfileId;

  @Field(key: 'anthropic-config-id')
  String? anthropicConfigId;

  @Field(key: 'iteration-key')
  String? iterationKey;

  /// ISO timestamp
  @Field(key: 'dispatched-at')
  String? dispatchedAt;
}

/// An interruption the last send ran into (rate limit, quota, overload, cancel, interrupt).
class QueueExecutionStateWarning {
  String? kind;

  String? message;

  /// ISO timestamp
  String? at;
}

/// Schema for prompt queue YAML files (*.queue.yaml). Supports entry files (*.entry.queue.yaml) and template files (*.template.queue.yaml).
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('queue/{host}_{workspace}_{stamp}-{token}_{quest}.{laneKind}.entry.queue.yaml', tracked: false)
@WriteDiscipline(WriteMode.lockedRevision)
@SchemaIdentity('https://tom.ai/schemas/yaml/queue-entry.schema.json', version: '1')
class QueueEntry {
  /// File-level metadata
  @Field(required: true)
  late QueueEntryMetadata meta;

  /// Ordered list of prompts in this queue file
  @Field(key: 'prompt-queue', required: true)
  List<QueuePrompt> promptQueue = [];
}

// No hand-kept schema describes this file (`.tom/json-schema/panels/queue.schema.json` is the old Prompt Queue panel
// state `{updated, autoSend, items}`, a different file). The doc comments follow the extension's code:
// storage/queueFileStorage.ts (QueueSettings), utils/runQueueSettings.ts (RunQueueSettings, RUN_QUEUE_SETTING_KEYS,
// applyRunQueueKeys, runQueueSettingsToKeys, questRunsInFile), utils/deputySetting.ts, utils/workType.ts.

/// The deputy setting of a run: who answers an agent's ask of a queued process when the user does not.
class QueueDeputySetting {
  /// `user` (wait for the user), or the deputy that answers: `judge`, `coordinator` or `questKeeper`.
  @Field(required: true, values: ['user', 'judge', 'coordinator', 'questKeeper'])
  String who = '';

  /// With a deputy: minutes before it takes over; 0 at once. The reader also takes `after-minutes`.
  @Field(minimum: 0)
  int? afterMinutes;

  /// The older spelling of `afterMinutes`, read only.
  @Field(key: 'after-minutes', minimum: 0)
  int? afterMinutesKebab;
}

/// The run's work type: the process that runs a queued todo, a queued prompt and a chat prompt of the run — a process
/// id or `none` each; unset: the quest's.
class QueueWorkTypeSettings {
  /// The process that runs a queued todo of the run, or `none`.
  @Field(minLength: 1)
  String? todo;

  /// The process that runs a queued prompt of the run, or `none`.
  @Field(minLength: 1)
  String? queuedPrompt;

  /// The process that runs a chat prompt of the run, or `none`.
  @Field(minLength: 1)
  String? chatPrompt;
}

/// The queue settings of one process run (a lane), as the file keys them: complete, an unset optional value written
/// as `""` (read back as unset).
class QueueRunSettings {
  /// The run sends its pending items by itself (built-in default true).
  @Field(key: 'auto-send-enabled')
  bool? autoSendEnabled;

  /// The run starts sending when an item is added (built-in default false).
  @Field(key: 'auto-start-enabled')
  bool? autoStartEnabled;

  /// The run pauses after an item (built-in default true).
  @Field(key: 'auto-pause-enabled')
  bool? autoPauseEnabled;

  /// The run continues after a pause by itself (built-in default false).
  @Field(key: 'auto-continue-enabled')
  bool? autoContinueEnabled;

  /// A run paused by a hold of one of its items (a blocked todo, an open decision) goes on by itself once the hold is
  /// over (the blocker completed, the todo out of decision-needed). Default on.
  @Field(key: 'auto-resume-held')
  bool? autoResumeHeld;

  /// A standard run's lane (planning, quest-keeper, quest-master) got its send defaults once: Auto-Start and
  /// auto-send on, Auto-Pause off. Set, a later change of them is the user's and is kept. Unset (`""`) on every other
  /// run.
  @Field(key: 'standard-lane-defaults')
  @OneOf([Shape.boolean(), Shape.constant('')])
  Object? standardLaneDefaults;

  /// Continuations a walk iteration gets while its todo is not completed (default 2). The reader also takes a
  /// numeric string and rounds.
  @Field(key: 'walk-continuations', minimum: 0)
  int? walkContinuations;

  /// The Anthropic profile new items of the run take; `""` unset.
  @Field(key: 'default-anthropic-profile-id')
  String? defaultAnthropicProfileId;

  /// The Anthropic configuration new items of the run take; `""` unset.
  @Field(key: 'default-anthropic-config-id')
  String? defaultAnthropicConfigId;

  /// The session new items run in; `""` = the run's own `default` session.
  @Field(key: 'default-agent-sdk-session')
  String? defaultAgentSdkSession;

  /// The prompt template new items take (a userMessageTemplate id); `""` unset.
  @Field(key: 'default-message-template-id')
  String? defaultMessageTemplateId;

  /// The role the run's items run as when neither their todo nor they name one and no process step does; `""` means
  /// the default role `default`.
  @Field(key: 'default-role')
  String? defaultRole;

  /// The run's guideline choices: aspect → a choice, `remove`, or a list of choices (replacing; `+` on every entry:
  /// adding). `{}` (or `""`, read only) clears them.
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1))])
  Map<String, Object>? guidelines;

  /// The run is hidden in the Prompt Queue editor and the Runs list; it sends as usual. `""` unset: the standard runs
  /// but `default` are hidden; a release lane is never hidden.
  @OneOf([Shape.boolean(), Shape.constant('')])
  Object? hidden;

  /// The run's work type; `{}` or `""` clears it.
  @Field(key: 'work-type')
  @OneOf([QueueWorkTypeSettings, Shape.constant('')])
  Object? workType;

  /// The automatic merge: the merge todo or item appended to a unit whose branch ends with it. `""` unset: on.
  @Field(key: 'branches-auto-merge')
  @OneOf([Shape.boolean(), Shape.constant('')])
  Object? branchesAutoMerge;

  /// The lease switch of the run: `on`, `off`, or unset (`inherit` or `""`: the quest's `leases.enabled`, else the
  /// workspace default).
  @Field(values: ['on', 'off', 'inherit', ''])
  String? leases;

  /// The deputy setting of the run: `{who, afterMinutes}`, a bare `who` (read only), or `""` unset (the quest's, the
  /// workspace's, else wait for the user).
  @OneOf([
    QueueDeputySetting,
    Shape.constant('user'),
    Shape.constant('judge'),
    Shape.constant('coordinator'),
    Shape.constant('questKeeper'),
    Shape.constant(''),
  ])
  Object? deputy;

  /// The review setting of the run: `review`, `no_review`, or unset (`default` or `""`: the quest's, the
  /// workspace's, else the built-in).
  @Field(values: ['review', 'no_review', 'default', ''])
  String? review;
}

/// The reload prompt of one scope: the prompt queued after a window reload, and whether it is on.
class QueueReloadPromptSetting {
  /// Whether the prompt is queued after a reload.
  bool? enabled;

  /// The prompt text.
  String? prompt;
}

/// The queue settings of every window of this machine: the run settings of each quest (`runs-by-quest`), the old
/// shared run settings (`runs`) and, at the top level, the start values of a run without settings of its own (also
/// the `default` run's when it has no entry; only Make default writes them). One file per machine in the queue
/// folder; each window rewrites it, changing only its own quest's runs. A writer keeps the top-level keys it does
/// not know (it merges over the file as read).
/// Running state (DP-part-ts-api-4): written atomically under its lock file, the revision (the file's content hash)
/// compared before the write so a stale writer is refused and reads again.
@StoredIn('queue/queue-settings.yaml', tracked: false)
@WriteDiscipline(WriteMode.lockedRevision)
@Open()
class QueueSettings {
  /// The old shared queue settings of each process run, keyed like the run settings; read by a quest without an
  /// entry in `runs-by-quest`, never written any more.
  Map<String, QueueRunSettings>? runs;

  /// The run settings of each quest: `<quest>` → `<run>` → the run's settings (a QueueRunSettings record). A window
  /// writes only its own quest's runs, and only those it changed.
  @Field(key: 'runs-by-quest')
  @UnionOf([JsonType.object])
  Map<String, Object>? runsByQuest;

  /// Old shape (Queue per run is always on now); ignored.
  @Field(key: 'queue-per-run')
  bool? queuePerRun;

  /// Old shape (a paused run is one whose auto-send is off); ignored.
  @Field(key: 'held-runs')
  List<String>? heldRuns;

  /// Start value: the run sends its pending items by itself.
  @Field(key: 'auto-send-enabled')
  bool? autoSendEnabled;

  /// Start value: the run starts sending when an item is added.
  @Field(key: 'auto-start-enabled')
  bool? autoStartEnabled;

  /// Start value: the run pauses after an item.
  @Field(key: 'auto-pause-enabled')
  bool? autoPauseEnabled;

  /// Start value: the run continues after a pause by itself.
  @Field(key: 'auto-continue-enabled')
  bool? autoContinueEnabled;

  /// Start value: a run paused by a hold (a blocked todo, an open decision) goes on by itself once the hold is over
  /// (default true).
  @Field(key: 'auto-resume-held')
  bool? autoResumeHeld;

  /// Start value: continuations a walk iteration gets while its todo is not completed (default 2).
  @Field(key: 'walk-continuations', minimum: 0)
  int? walkContinuations;

  /// The reload prompt per scope: a quest id, or `__workspace__` for the workspace-level default.
  @Field(key: 'reload-prompt-by-scope')
  Map<String, QueueReloadPromptSetting>? reloadPromptByScope;

  /// Start value: the Anthropic profile new items take.
  @Field(key: 'default-anthropic-profile-id')
  String? defaultAnthropicProfileId;

  /// Start value: the Anthropic configuration new items take.
  @Field(key: 'default-anthropic-config-id')
  String? defaultAnthropicConfigId;

  /// Start value: the queue-level default Agent SDK session.
  @Field(key: 'default-agent-sdk-session')
  String? defaultAgentSdkSession;

  /// Start value: the queue-level default message-wrapping template (a userMessageTemplate id).
  @Field(key: 'default-message-template-id')
  String? defaultMessageTemplateId;

  /// Start value: the role a run's items run as (`""`: the default role `default`).
  @Field(key: 'default-role')
  String? defaultRole;
}

// No hand-kept schema describes this file. The doc comments follow the extension's code: utils/questInbox.ts
// (InboxItem, serializeInboxItem, parseInboxItem, writeInboxFile, claimInboxFile, rejectClaimedFile). Its nested
// records are the queue entry's (the same writers: agentMessageMetaToYaml, queuedByToYaml, the control item, the
// process item); they are imported from the queue entry's definition.

/// Who sent an inbox item.
class QueueInboxSender {
  /// The sender's quest.
  @Field(required: true, minLength: 1)
  String quest = '';

  /// The sender's process run; unset: `default`.
  String? run;

  /// The sending window's id.
  @Field(key: 'window-id')
  String? windowId;

  /// The sending host.
  String? host;

  /// When it was sent (ISO).
  @Field(key: 'sent-at', type: 'date-time')
  String? sentAt;
}

/// A new session in the target quest: based on one it has, or fresh with a name.
class QueueInboxNewSession {
  /// The session it starts from; unset: a fresh session (it needs a name then).
  @Field(key: 'based-on')
  String? basedOn;

  /// Unset: a temporary session, deleted once the item and its notification are done.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*(?:@[A-Za-z0-9][A-Za-z0-9_-]*)?$')
  String? name;

  /// The session's lifetime; the legacy `fork-from-base` is `per-prompt`.
  @Field(values: ['continue', 'per-prompt', 'per-iteration', 'fork-from-base'])
  String? lifetime;

  /// Anthropic profile id the session is created with.
  String? profile;

  /// Whether its turns go into the host trail and memory; unset: the base's setting, without a base true.
  @Field(key: 'contributes-to-trail-and-memory')
  bool? contributesToTrailAndMemory;
}

/// A prompt sent into the queue of another quest's window on this machine (tomAi_sendItemToQuest, a done notification
/// for another quest, a message item): what the sender says about the item, everything else the target queue's
/// default. Written atomically by the sender (a dot-named temporary file renamed into place); the target window
/// claims it by renaming it to `<file>.claimed-<claimant>`, turns it into a normal queue item and deletes the claimed
/// file; a claimed file that cannot be read is set aside as `<file>.rejected`.
@StoredIn('queue/{host}_{workspace}_{stamp}-{token}.inbox.queue.yaml', tracked: false, name: 'unclaimed')
@StoredIn(
  'queue/{host}_{workspace}_{stamp}-{token}.inbox.queue.yaml.claimed-{claimant}',
  tracked: false,
  name: 'claimed',
)
@StoredIn('queue/{host}_{workspace}_{stamp}-{token}.inbox.queue.yaml.rejected', tracked: false, name: 'rejected')
@When.present('session', then: [Require.absent('newSession')])
@WriteDiscipline(WriteMode.atomicCreateRename)
class QueueInboxItem {
  /// The inbox format's marker, always 1.
  @Field(required: true, constValue: 1)
  int inbox = 1;

  /// Who sent the item.
  @Field(required: true)
  late QueueInboxSender from;

  /// The prompt; `${senderQuest}` / `${senderRun}` become the sender's quest and run. A control item's queue text,
  /// a message item's body.
  @Field(required: true, minLength: 1)
  String text = '';

  /// The target quest's process run the item is queued in; unset: `default`.
  String? run;

  /// The item's repeat count in the target queue: a number, a chat variable, or `<prefix>*` (a todo walk there).
  @Field(key: 'repeat-count')
  @OneOf([Shape.integer(minimum: 1), Shape.string(minLength: 1)])
  Object? repeatCount;

  /// The target quest's todos the item runs.
  @Field(key: 'todo-id-pattern')
  String? todoIdPattern;

  /// How the process of a queued todo, group or walk was chosen.
  @Field(key: 'process-choice', values: ['none', 'workType', 'explicit'])
  String? processChoice;

  /// The work type pin: a process id or `none`.
  @Field(key: 'work-type')
  String? workType;

  /// The item is a done notification of an item in the sender's quest (its id there).
  @Field(key: 'notification-of')
  String? notificationOf;

  /// The quest the item's done notification is posted to; unset: the target quest itself.
  @Field(key: 'done-notification-quest')
  String? doneNotificationQuest;

  /// The process run the done notification is queued in.
  @Field(key: 'done-notification-run')
  String? doneNotificationRun;

  /// The prompt template the item takes.
  String? template;

  /// The Anthropic profile the item runs with.
  @Field(key: 'anthropic-profile-id')
  String? anthropicProfileId;

  /// The done-notification prompt, queued once the item is done or fails for good.
  @Field(key: 'done-notification-prompt')
  String? doneNotificationPrompt;

  /// Pause the target queue after the item; written only when true.
  @Field(key: 'pause-after', constValue: true)
  bool? pauseAfter;

  /// `next`: queued to be sent next, between a running loop's iterations; `top`: at the front of its run's queue,
  /// behind the item running; unset: at the end.
  @Field(values: ['next', 'top'])
  String? position;

  /// The transport the item runs on; unset: the target queue's default.
  @Field(values: ['anthropic'])
  String? transport;

  /// An item of the target's informed session: queued at the front of its lane there.
  @Field(key: 'keeper-kind', values: ['read-in', 'compaction', 'reseed', 'what-changed', 'heartbeat'])
  String? keeperKind;

  /// A message item: queued at the front of its lane there, `text` its body.
  @Field(key: 'agent-message')
  QueuePromptAgentMessage? agentMessage;

  /// Who queued it: where a todo it completes sends its done notification.
  @Field(key: 'queued-by')
  QueuePromptQueuedBy? queuedBy;

  /// A control item instead of a prompt: `text` is its queue text.
  QueuePromptControl? control;

  /// A process item: the process and the target quest's todo it runs on.
  QueuePromptProcess? process;

  /// An existing session of the target quest.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*(?:@[A-Za-z0-9][A-Za-z0-9_-]*)?$')
  String? session;

  /// The role the item runs as there (a folder of `_ai/roles/`).
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? role;

  /// The item's guideline choices there: aspect → a choice, `remove`, or a list of choices.
  @Field(keyPattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$')
  @OneOf([
    Shape.string(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$'),
    Shape.listOf(Shape.string(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$')),
  ])
  Map<String, Object>? guidelines;

  /// A new session in the target quest, created before the item is queued; not with `session`.
  @Field(key: 'new-session')
  QueueInboxNewSession? newSession;
}
