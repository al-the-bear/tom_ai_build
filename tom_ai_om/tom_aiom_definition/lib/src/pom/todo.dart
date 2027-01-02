// The hand-kept todo schema documents only some of its fields; this file
// documents the same fields, no more, so the generated schema says what the
// hand-kept one says. The definition's own documentation lint is off here.
// ignore_for_file: public_member_api_docs

import 'package:tom_om_generator_base/annotations.dart';

import '../../json_value.dart';

/// A todo id (tom_todo_model `tomTodoIdPattern`).
const todoIdPattern = r'^(?:[a-z][a-z0-9_äñößü-]*|[0-9][a-z0-9_äñößü-]*[a-zäñößü][a-z0-9_äñößü-]*)$';

/// An issue item's id (`$defs/issueId`, tom_todo_model `tomIssueIdPattern`).
const issueIdPattern = r'^[A-Z][A-Z0-9]{1,5}-[a-z][a-l][a-zßäñöü][a-x][A-Za-zÄÖÜäöüŒœ]{2}[a-z]?$';

/// A dependency change's id (`$defs/dependencyChangeId`).
const dependencyChangeIdPattern = r'^DEP-[1-9][0-9]*$';

/// An aspect section or choice name in `guidelines`.
const guidelineNamePattern = r'^[^/\s](?:[^/\n\r]*[^/\s])?$';

/// What happens when a todo meets an event: `on_done`'s actions and the dependency update.
enum TodoEventAction {
  /// Sets the targets free.
  unblock,

  /// Sends the done notification to the filed-by quest and run.
  notify,

  /// Runs the release's dependency update.
  // ignore: constant_identifier_names
  dependency_update,
}

/// A button a decision offers in the Q&A editor: what clicking it does.
class TodoDecisionAction {
  @Field(required: true, pattern: r'^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$')
  String id = '';

  @Field(required: true, minLength: 1)
  String label = '';

  @Field(
    required: true,
    values: ['suggestTodo', 'fileIntoGroup', 'queueTodo', 'sendPrompt', 'sendToQuestMaster', 'answer', 'run', 'copy'],
  )
  String kind = '';

  @UnionOf([JsonType.object])
  Object? record;

  String? quest;

  String? file;

  String? group;

  String? todo;

  String? prompt;

  String? run;

  @Field(values: ['end', 'top', 'next'])
  String? position;

  String? command;

  String? cwd;

  String? shell;
}

/// A decision a todo still needs: the open question behind a `decision-needed` status.
class TodoDecision {
  /// One line naming what has to be decided. Shown when the entry is collapsed, so it must be identifiable on its own.
  @Field(required: true)
  String summary = '';

  /// The full question: its context and the options.
  @Field(key: 'decision_needed')
  String? decisionNeeded;

  /// The user's answer. Absent until they give one — that absence is what makes the decision open.
  String? decision;

  /// Buttons on the decision in the Q&A editor's Decisions tab (the editor's one action set): an `answer` action writes its label as the decision; `suggestTodo`, `fileIntoGroup`, `queueTodo`, `sendPrompt`, `sendToQuestMaster`, `run` and `copy` act as on every Q&A entry.
  @Field(maxItems: 8)
  List<TodoDecisionAction>? actions;
}

/// Reference to a document or resource
@AnyPresent(['path', 'url', 'description'])
class TodoReference {
  /// Reference type (e.g., file, url, doc)
  String? type;

  /// Relative path to a file in the workspace
  String? path;

  /// External URL reference
  @Field(type: 'uri')
  String? url;

  /// Description of what this reference contains
  String? description;

  /// Line range or location hint (e.g., '45-60', 'near class Foo')
  String? lines;
}

/// A repeated todo's rule. Done, the todo does not become `completed`: it goes to `waiting-for-repeat` with `next_repeat` set from the rule (a calendar rule from its schedule, `after` from the moment it was done; `manual` sets none). `monthly` and `yearly` name exactly one day of the month: `day` (1-31, a shorter month takes its last day, or `last`), `nth` (1-5 or `last`) with `weekday`, or `working_day` (first / last, Monday to Friday). Ends after `count` repetitions or once the next one would fall after `until`.
class TodoRepeat {
  @Field(required: true, values: ['manual', 'after', 'daily', 'weekly', 'monthly', 'yearly'])
  String rule = '';

  /// Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the todo was done.
  @Field(minimum: 1)
  int? every;

  /// For `after`.
  @Field(values: ['days', 'weeks', 'months', 'years'])
  String? unit;

  /// For `weekly`.
  @Field(values: ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'], minItems: 1)
  List<String>? weekdays;

  /// For `monthly` / `yearly`: the day of the month, or its last day.
  @OneOf([Shape.integer(minimum: 1, maximum: 31), Shape.constant('last')])
  Object? day;

  /// For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.
  @OneOf([Shape.integer(minimum: 1, maximum: 5), Shape.constant('last')])
  Object? nth;

  @Field(values: ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'])
  String? weekday;

  /// For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.
  @Field(key: 'working_day', values: ['first', 'last'])
  String? workingDay;

  /// For `yearly`.
  @Field(minimum: 1, maximum: 12)
  int? month;

  /// The time of day, local; absent: the start of the day.
  @Field(pattern: r'^([01]\d|2[0-3]):[0-5]\d$')
  String? time;

  /// The last day a repetition may fall on.
  @Field(pattern: r'^\d{4}-\d{2}-\d{2}$')
  String? until;

  /// The number of repetitions after which the todo is completed for good.
  @Field(minimum: 1)
  int? count;
}

/// A reminder schedule: while the todo is open it rings at each moment the rule names (the `repeat` rule forms but `manual`; `after` counts from the reminder before, the first from the moment the rule was set), independent of `repeat`. Completed, cancelled and `waiting-for-repeat` todos ring nothing; when `repeat` brings the todo back, `next_remind` is computed again from then. Missed moments ring once, then `next_remind` moves to the next moment to come. Ends after `count` reminders or once the next one would fall after `until`.
class TodoRemind {
  @Field(required: true, values: ['after', 'daily', 'weekly', 'monthly', 'yearly'])
  String rule = '';

  /// Every N days / weeks / months / years (default 1); for `after`, N `unit`s after the reminder before.
  @Field(minimum: 1)
  int? every;

  /// For `after`.
  @Field(values: ['days', 'weeks', 'months', 'years'])
  String? unit;

  /// For `weekly`.
  @Field(values: ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'], minItems: 1)
  List<String>? weekdays;

  /// For `monthly` / `yearly`: the day of the month, or its last day.
  @OneOf([Shape.integer(minimum: 1, maximum: 31), Shape.constant('last')])
  Object? day;

  /// For `monthly` / `yearly`, with `weekday`: the nth (or last) such weekday of the month.
  @OneOf([Shape.integer(minimum: 1, maximum: 5), Shape.constant('last')])
  Object? nth;

  @Field(values: ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'])
  String? weekday;

  /// For `monthly` / `yearly`: the first or last working day (Monday to Friday) of the month.
  @Field(key: 'working_day', values: ['first', 'last'])
  String? workingDay;

  /// For `yearly`.
  @Field(minimum: 1, maximum: 12)
  int? month;

  /// The time of day, local; absent: the start of the day.
  @Field(pattern: r'^([01]\d|2[0-3]):[0-5]\d$')
  String? time;

  /// The last day a reminder may fall on.
  @Field(pattern: r'^\d{4}-\d{2}-\d{2}$')
  String? until;

  /// The number of reminders after which the schedule ends.
  @Field(minimum: 1)
  int? count;
}

/// Chat variables set in the todo's run while it runs: `values` maps a custom chat variable's name to its value; with `restore` (default true) each goes back to its previous value — or is removed when it had none — when the todo's iteration ends, `false` keeps them as set. The standard chat variable `todo` holds `<quest>/<id>` while the todo runs either way.
class TodoChatVariables {
  @Field(keyPattern: r'^[^.\s](?:[^.\n\r]*[^.\s])?$')
  @AnyOf([Shape.string(pattern: r'^[^\n\r]*$'), Shape.number(), Shape.boolean()])
  Map<String, Object>? values;

  bool? restore;
}

/// What happens when this todo is completed. `todos`: the targets (a bare id in this quest, `<quest>/<id>` in another). `action`: `unblock` sets the targets free (a group todo to `group`, any other to `not-started`, `decision-needed` with an open decision) without looking at their other conditions — a todo that must wait for its conditions names this one in its own `blocked_by` instead; `notify` sends the done notification to the quest and run in `filed_by` instead of the run that queued the todo. `instructions` are sent as a prompt to `quest` / `run`. `notify_prompt` is the done notification, sent to the run and session that queued the todo (the agent session that queued it with a tool, or the run and session chosen in the todo panel); without one the configured done-notification template is sent when the todo panel's Done notification box was on, or with `notify`. Every prompt is queued next in its run. For a group todo it all follows when its last member is completed. `report_to`: the document (`path#section`) the outcome is recorded in. `unblock` needs `todos`. Every part is optional.
class TodoOnDone {
  /// The quest the instructions are sent to. Default: this todo's quest.
  String? quest;

  /// The process run the instructions are sent to. Default: the run the todo is completed in (in another quest: its default run).
  String? run;

  /// The targets of `unblock`: a bare id in this todo's quest, `<quest>/<id>` in another.
  List<String>? todos;

  /// The actions, in order. Absent: none.
  @Field(values: ['unblock', 'notify'])
  List<String>? action;

  /// Sent as a prompt to `quest` / `run` when the todo is completed, with a header naming the todo and its answer.
  @Field(mediaType: 'text/markdown')
  String? instructions;

  /// Always queued in the same quest and run, directly after the todo; for a group it is the group-finished prompt.
  @Field(key: 'finished_prompt', mediaType: 'text/markdown')
  String? finishedPrompt;

  /// The done notification: sent to the run that queued the todo; with `notify` to the filed-by quest and run. Unset: the configured template when allowed, else none.
  @Field(key: 'notify_prompt')
  String? notifyPrompt;

  /// The document, `path#section`, the outcome is recorded in.
  @Field(key: 'report_to')
  String? reportTo;
}

/// What happens when a todo meets an event (a status or flow move, a member added).
class TodoOnEvent {
  @Field(required: true, values: ['status', 'flow', 'member_added'])
  String when = '';

  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? flow;

  String? from;

  String? to;

  @AnyOf([TodoEventAction, Shape.listOf(TodoEventAction)])
  Object? action;

  String? quest;

  String? run;

  String? instructions;
}

/// A process a todo carries: where it stands, its lane and its history.
class TodoProcessEntry {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String process = '';

  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? owner;

  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? run;

  JsonValue? position;

  Map<String, String>? variables;

  String? status;

  List<TodoProcessHistory>? history;
}

/// One move of a todo's process: its status (a state-only process) or its position, when, and by whom.
@When.present('status', then: [Require.absent('position')], otherwise: [Require.present('position')])
class TodoProcessHistory {
  String? status;

  JsonValue? position;

  @Field(required: true, pattern: r'^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2}))?$')
  String at = '';

  String? by;
}

/// Who filed this todo: the quest, process run, session and todo it was filed from, the queue item whose turn filed it (`item`, so a resend of that item lists what it filed already), and when (`yyyy-MM-ddTHH:MM` with `Z` or an offset). Every part is optional.
class TodoFiledBy {
  String? quest;

  String? run;

  String? session;

  String? todo;

  /// The queue item whose turn filed the todo.
  String? item;

  @Field(pattern: r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:\d{2})$')
  String? at;
}

/// A one-shot reminder of a todo.
@When.present('at', then: [Require.absent('before')], otherwise: [Require.present('before')])
class TodoReminder {
  /// An absolute instant with its offset.
  String? at;

  /// An ISO-8601 duration before `due` at `time`.
  String? before;

  /// With `before`: the time of day on the `due` day.
  @Field(pattern: r'^\d{2}:\d{2}$')
  String? time;

  @Field(key: 'snoozed_until')
  String? snoozedUntil;

  String? acknowledged;
}

/// A link from a todo to a related item.
class TodoRelated {
  /// An item reference: `[<document>]#<id>` or `<quest>/<id>`.
  @Field(required: true)
  String $ref = '';

  String? label;
}

/// A person or channel a todo is assigned to.
class TodoAddress {
  /// The email address or messaging handle, as written.
  @Field(required: true)
  String address = '';

  /// The display name.
  String? name;

  /// The contact record: `[<contacts document>]#<UID>`.
  String? contact;
}

/// A group a todo is a member of.
class TodoMembership {
  /// The list, journal or mindmap: `[<document>]#<id>`.
  @Field(required: true)
  String $ref = '';

  /// The order key (a journal's entry date).
  String? order;
}

/// When a dependency change is needed: the change items, features and stages that need it.
class TodoSpecNeededBy {
  JsonValue? changeItems;

  JsonValue? features;

  JsonValue? stages;

  JsonValue? byContract;

  JsonValue? byImplementation;

  JsonValue? release;
}

/// What a dependency change generated: the todo, its flow and status.
class TodoSpecGenerated {
  JsonValue? todo;

  JsonValue? flow;

  JsonValue? flowStatus;

  JsonValue? status;
}

/// The todo's link into the specifications, as tom_specs writes it: `provider`, `form`, `interface`, `neededBy`, `changeItems`, `generated`; other keys are kept as written.
@Open()
class TodoSpec {
  String? provider;

  @Field(values: ['change', 'candidate', 'negotiation', 'fork', 'product'])
  String? form;

  String? interface;

  TodoSpecNeededBy? neededBy;

  @Field(pattern: r'^[a-z][a-z0-9_]*@v?\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\d*$')
  List<String>? changeItems;

  List<TodoSpecGenerated>? generated;
}

/// The people extension. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
class TodoPeople {
  TodoAddress? from;

  List<TodoAddress>? to;

  List<TodoAddress>? cc;

  List<TodoAddress>? bcc;
}

/// The mail extension: an item with it is an email. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
class TodoMail {
  @Field(key: 'message_id')
  String? messageId;

  @Field(key: 'thread_id')
  String? threadId;

  @Field(key: 'in_reply_to')
  String? inReplyTo;

  @Field(key: 'mail_references')
  List<String>? mailReferences;

  String? sent;

  String? received;

  String? mailbox;

  @Field(key: 'mail_flags')
  List<String>? mailFlags;
}

/// Who reported an issue: a login or a name.
@AnyPresent(['login', 'name'])
class TodoIssueReporter {
  String? login;

  String? name;
}

/// The external report an issue item mirrors.
class TodoIssueReport {
  @Field(pattern: r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')
  String? repo;

  @Field(minimum: 1)
  int? number;

  String? url;
}

/// The regression tests an issue item names.
class TodoIssueTests {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_.-]*$')
  String project = '';

  String? module;

  List<String>? ids;

  @Field(pattern: r'^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2}))?$')
  String? scanned;

  @Field(key: 'spec_sections')
  List<String>? specSections;
}

/// How an issue item mirrors its report.
class TodoIssueMirror {
  String? status;

  @Field(pattern: r'^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2}))?$')
  String? at;
}

/// Where an issue item was migrated from.
class TodoIssueMigratedFrom {
  @Field(pattern: r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')
  String? repo;

  @Field(minimum: 1)
  int? number;

  List<String>? ids;
}

/// The issue extension of an `issue` item (build_tom issues_in_quests.md § 2.3). Its lifecycle runs in `processes` (the state-only process `issue`).
class TodoIssue {
  /// Default `normal`.
  @Field(values: ['critical', 'high', 'normal', 'low'])
  String? severity;

  TodoIssueReporter? reporter;

  TodoIssueReport? report;

  List<String>? labels;

  String? context;

  String? expected;

  @Field(key: 'root_cause')
  String? rootCause;

  String? resolution;

  @Field(key: 'duplicate_of')
  String? duplicateOf;

  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\s]+$')
  String? candidate;

  @Field(key: 'change_items', pattern: r'^[a-z][a-z0-9_]*@v?\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\d*$')
  List<String>? changeItems;

  List<TodoIssueTests>? tests;

  TodoIssueMirror? mirror;

  @Field(key: 'migrated_from')
  TodoIssueMigratedFrom? migratedFrom;
}

/// A single todo item
@When.contains(
  'itemTypes',
  ['issue', 'dependency-change'],
  then: [
    Require.anyOf('id', [Shape.string(pattern: issueIdPattern), Shape.string(pattern: dependencyChangeIdPattern)]),
  ],
  otherwise: [Require.pattern('id', todoIdPattern)],
)
@When.contains('itemTypes', 'issue', then: [Require.pattern('id', issueIdPattern)])
@When.contains('itemTypes', 'dependency-change', then: [Require.pattern('id', dependencyChangeIdPattern)])
@When.present('ref', ofType: JsonType.string, refuse: true)
class TodoRecord {
  /// Unique text identifier for the todo (lowercase letters, digits, hyphens and underscores; starts with a letter or a digit and holds at least one letter). A leading number names the todo's group and sorts it: `001_cleanup1_akki-x` is todo 1 of group `001_cleanup` (tom_todo_model tomTodoGroupOf; this pattern is its tomTodoIdPattern, held equal by the buildkit :check rule todos.model-schema). The five accented letters are the day-of-month codes 27-31 emitted by the mandatory `tomAi_generateIdPrefix` tool (a=2026.., a=Jan.., a=1..z=26 then ä ñ ö ß ü, a=00h..x=23h), so ids of the form `<baseId>_<prefix>-<description>` validate as generated. An issue item (`item_types` holding `issue`) has an issue id instead: `<KEY>-<date code><two letters>[<letter>]` (`$defs/issueId`, tom_todo_model `tomIssueIdPattern`). The pattern applies by the item's type (`allOf` below): the todo id pattern, or the issue id.
  @Field(required: true)
  String id = '';

  /// A reference entry (pointer) to a todo of another quest, `<quest>/<id>`: an entry with exactly `id` and `ref`, its id the record's (`$defs/pointer`). Never on a todo with other fields.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\s]+$')
  String? ref;

  /// Short descriptive title (optional)
  String? title;

  /// Full description of what needs to be done, as Markdown: CommonMark with the GitHub extensions (tables, task lists, strikethrough, autolinks).
  @Field(required: true, mediaType: 'text/markdown')
  String description = '';

  /// How the todo is done (Markdown): the description says what (ending with DONE WHEN), the notes how it went.
  @Field(key: 'work_analysis', mediaType: 'text/markdown')
  String? workAnalysis;

  /// Current status of the todo. `waiting-for-repeat`: a repeated todo (`repeat`) that was done and waits for its next repetition (`next_repeat`; a manual rule waits until it is repeated by hand); the repeated-todo controller moves it back to `not-started` when it is due. `decision-needed` means the `decisions` list holds at least one unanswered question: the todo cannot be started without guessing at it, and `prefix*` queue iteration refuses to run it. `group`: a todo group, not work itself — its members are listed in `comprised_of`; it becomes `completed` once every member is completed or cancelled, and `group` again when a member is reopened; `prefix*` queue iteration passes it. `none`: an item that is currently not treated as a todo (the item model's status for a section, a note or an idea); it stays out of the todo and reminder handling until it is given a todo status. `failed`: the todo's work did not succeed (typically set by a process's end, e.g. a negotiation refused); it is open and needs attention, a walk stops at it as at `decision-needed`, a todo it blocks stays blocked, and replanning sets it back to `not-started` or to `cancelled`.
  @Field(
    required: true,
    values: [
      'not-started',
      'in-progress',
      'blocked',
      'completed',
      'cancelled',
      'decision-needed',
      'failed',
      'waiting-for-repeat',
      'group',
      'none',
    ],
  )
  String status = '';

  /// Priority level
  @Field(values: ['low', 'medium', 'high', 'critical'])
  String? priority;

  /// Optional target/due date (YYYY-MM-DD). Shared todo-model field (Webwork C3 item due-date / DeepWork due date); date-only by design — timed obligations are appointments, not todos.
  @Field(type: 'date')
  String? due;

  /// Optional effort estimate as an ISO-8601 duration string (e.g. PT2H30M, P1D). Shared todo-model field used by DeepWork for slot sizing; required for a small todo tagged to a milestone.
  String? estimate;

  /// Tags for filtering and categorization
  List<String>? tags;

  /// The product the todo belongs to: a product id of the todo's quest (its `quest.yaml`). Required on a release todo and a candidates group; no default.
  @Field(pattern: r'^[a-z][a-z0-9_]*$')
  String? product;

  /// On a release todo: the release it serves, `<product>@<version>` (e.g. `tom_uam@1.1.0`). A release has exactly one release todo.
  @Field(pattern: r'^[a-z][a-z0-9_]*@v?\d[A-Za-z0-9._+-]*$')
  String? release;

  /// On a release phase todo: the id of the release process's phase it serves.
  @Field(key: 'release_phase', pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? releasePhase;

  /// The change item this todo is, `<product>@<version>#<change item id>`: the id of its entry in the release's `PRM` change set (`CHI-ITEM-<n>`), written when it is planned into a release's change set. The pattern accepts any list-item id; that it names an item of that release is the `PRM`'s check.
  @Field(key: 'change_item', pattern: r'^[a-z][a-z0-9_]*@v?\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\d*$')
  String? changeItem;

  /// Todo-specific scope (overrides global)
  TodoScope? scope;

  /// Open questions the user still has to answer before this todo can be started. An entry with no `decision` is unanswered; a todo holding one belongs in `status: decision-needed`. Archiving the todo copies this list into `decisions.<quest-id>.md` so the reasoning outlives the todo.
  List<TodoDecision>? decisions;

  /// Todo-specific references
  List<TodoReference>? references;

  /// IDs of todos that must be completed first
  List<String>? dependencies;

  /// IDs of todos or quest/todo pairs that block this item
  @Field(key: 'blocked_by')
  List<String>? blockedBy;

  /// The reverse of blocked_by: the live todos whose blocked_by names this one, as their id in the same quest or quest/todo from another. Derived, never written by hand: the extension's todo writers keep it in step with blocked_by after every write, and validate_todo_corpus.py reports a pair that does not match.
  List<String>? blocking;

  /// On a group todo (status `group`): its members, as todo ids in the same quest or quest/todo from another (as blocked_by names its blockers). Each member's part_of, the reverse, is derived and never stored. The group completes by itself once every member is completed or cancelled.
  @Field(key: 'comprised_of')
  List<String>? comprisedOf;

  /// On a group: its phases, each a non-empty list of member ids (as in `comprised_of`, also `<quest>/<id>`); every member is in exactly one phase, and a member depends only on members of earlier phases. A group without phases is one phase.
  @Field(itemMinItems: 1)
  List<List<String>>? phases;

  /// A group a process item filed around a single todo it was queued for, because the item's process works on a group (a wrapper, `auto_<date code>-<todo id>`): it is the item's for its run, not reviewed by default, completed and archived with its member. The todo panel shows it with an *auto* badge and hides it by default.
  bool? generated;

  /// What a group is in a release: `release` (the release todo: `release` and `product` required, a member of no group), `release_phase` (a release phase todo: `release_phase` required, a member of exactly one release todo and of no other group), `candidates` (the product's candidates group: `product` required, one per product), `change_set` (a release's change set while the release is planned or in work: `release` and `product` required, one per release, a member of its product's candidates group). Absent: an ordinary group.
  @Field(key: 'group_kind', values: ['release', 'release_phase', 'candidates', 'change_set'])
  String? groupKind;

  /// On a group: the process that runs it when it is queued (a process id), or `none`; the nearest group up the chain that sets it wins.
  @Field(key: 'work_type', pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? workType;

  /// Machine-readable publish conditions that block this item, each `<package> >= <x.y.z>` (or '>'). Met when pub.dev's latest version satisfies it. Read by the buildkit :check rule todos.blocks (SCE246); prose explaining the block stays in notes.
  @Field(key: 'blocked_until', pattern: r'^\s*[a-z0-9_]+\s*(>=|>)\s*\d+\.\d+\.\d+\s*$')
  List<String>? blockedUntil;

  /// The todo is the user's to do (looking at something, answering, deciding by hand): an agent only prepares and reports. A `<prefix>*` queue walk passes it by and goes on with the series; the todo panel marks it with a person icon. Absent or false: an agent's todo.
  @Field(key: 'user_action')
  bool? userAction;

  /// A repeated todo's rule. Done, the todo does not become `completed`: it goes to `waiting-for-repeat` with `next_repeat` set from the rule (a calendar rule from its schedule, `after` from the moment it was done; `manual` sets none). `monthly` and `yearly` name exactly one day of the month: `day` (1-31, a shorter month takes its last day, or `last`), `nth` (1-5 or `last`) with `weekday`, or `working_day` (first / last, Monday to Friday). Ends after `count` repetitions or once the next one would fall after `until`.
  TodoRepeat? repeat;

  /// When a `waiting-for-repeat` todo is due again, with its offset. Absent for a manual rule.
  @Field(key: 'next_repeat', pattern: r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:\d{2})$')
  String? nextRepeat;

  /// How many times the repeated todo has been done.
  @Field(key: 'repeat_count', minimum: 0)
  int? repeatCount;

  /// A reminder schedule: while the todo is open it rings at each moment the rule names (the `repeat` rule forms but `manual`; `after` counts from the reminder before, the first from the moment the rule was set), independent of `repeat`. Completed, cancelled and `waiting-for-repeat` todos ring nothing; when `repeat` brings the todo back, `next_remind` is computed again from then. Missed moments ring once, then `next_remind` moves to the next moment to come. Ends after `count` reminders or once the next one would fall after `until`.
  TodoRemind? remind;

  /// When the `remind` schedule rings next, with its offset. Written before the reminder is sent, so it rings once across windows, hosts and devices; absent once the schedule has ended.
  @Field(key: 'next_remind', pattern: r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:\d{2})$')
  String? nextRemind;

  /// How many reminders the `remind` schedule has sent.
  @Field(key: 'remind_count', minimum: 0)
  int? remindCount;

  /// A reminder is also delivered as `remind_prompt` to this quest and run.
  @Field(key: 'remind_target')
  String? remindTarget;

  /// The prompt a reminder delivers to `remind_target`.
  @Field(key: 'remind_prompt')
  String? remindPrompt;

  /// When the one reminder for `due` was sent, with its offset (written by the VS Code extension, so it is sent once across windows and hosts). Absent until it is sent; a change of `due` removes it.
  @Field(key: 'due_reminded', pattern: r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:\d{2})$')
  String? dueReminded;

  /// Additional context or notes
  @Field(mediaType: 'text/markdown')
  String? notes;

  /// Date the todo was created (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).
  @Field(pattern: r'^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2}))?$')
  String? created;

  /// Date the todo was last updated (YYYY-MM-DD); an item written by the item model with a time of day carries a UTC timestamp instead (YYYY-MM-DDTHH:MM:SSZ).
  @Field(pattern: r'^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2}))?$')
  String? updated;

  /// Date the todo was completed
  @Field(key: 'completed_date', type: 'date')
  String? completedDate;

  /// Who created the todo. Per-item counterpart of the file-level `author`. Distinct from `completed_by`: an author is recorded when the item is written, so a not-started todo legitimately has one.
  String? author;

  /// Who completed the todo
  @Field(key: 'completed_by')
  String? completedBy;

  /// The final answer (Markdown) of the prompt-queue run that executed and completed the todo; only the last run's answer is kept. Written by the VS Code extension when a `<prefix>*` walk's todo is completed, removed when the todo is archived. Not edited by hand.
  @Field(key: 'last_answer')
  String? lastAnswer;

  /// Date the todo was moved to the -archived sibling file
  @Field(type: 'date')
  String? archived;

  /// Date the todo was moved to the -deleted sibling file
  @Field(type: 'date')
  String? deleted;

  /// The role that carries the todo out when execution is agent-driven (Worktracker)
  @Field(key: 'execution_role')
  String? executionRole;

  /// The role that checks the todo's result (Worktracker)
  @Field(key: 'qa_role')
  String? qaRole;

  /// The role that orchestrates the execution bundle the todo belongs to (Worktracker)
  @Field(key: 'orchestration_role')
  String? orchestrationRole;

  /// The execution bundle the todo is grouped into (Worktracker)
  @Field(key: 'bundle_id')
  String? bundleId;

  /// The role the todo runs in: a folder name under `_ai/roles/`. A queued prompt for the todo runs as this role, before its queue item's role, the queuing process step's role and the chat variable `role`.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? role;

  /// The guideline aspects the todo chooses: an aspect section (a folder name under `_ai/aspect_guidelines/`) mapped to an option's short name, or to `remove` (nothing is sent for that section, whatever a higher level chose). A section the todo does not choose has no entry and inherits from the higher levels. Several choices are a list: it replaces the levels below's choices, or adds to them when every entry starts with `+` (`[+react]`); one list never mixes the two, and `remove` stands alone; a single choice stays a string.
  @Field(keyPattern: guidelineNamePattern)
  // Exclusive by their list keywords, as the hand-kept `oneOf`; written `@AnyOf` because the reader cannot tell two list
  // alternatives apart by their JSON type (`@OneOf` would be `alternativesIndistinct`), and `anyOf` of exclusive forms
  // accepts exactly what `oneOf` does.
  @AnyOf([
    Shape.string(pattern: guidelineNamePattern),
    Shape.listOf(
      Shape.string(pattern: r'^\+[^/\s+](?:[^/\n\r]*[^/\s])?$'),
      minItems: 1,
      unique: true,
      notContains: '+remove',
    ),
    Shape.listOf(
      Shape.string(pattern: r'^[^/\s+](?:[^/\n\r]*[^/\s])?$'),
      unique: true,
      whenContains: 'remove',
      maxItemsWhenContains: 1,
    ),
  ])
  Map<String, Object>? guidelines;

  /// A free-text Markdown guideline, sent after the aspect guidelines (`guidelines`) and summed along group → todo.
  @Field(key: 'guidelines_text')
  String? guidelinesText;

  /// The Anthropic profile the todo is done with (a profile id of the extension's configuration). A `<prefix>*` walk, a GROUP or TODO item and the todo panel's Send / Queue run the todo with it — every stage of its iteration — before the queue item's profile and the run's default. A profile the window does not have, or one of another conversation family than the walk's session (Agent SDK vs our own history), is an error naming the todo, when queuing and when its turn comes.
  @Field(pattern: r'^\S(?:[^\n\r]*\S)?$')
  String? profile;

  /// Chat variables set in the todo's run while it runs: `values` maps a custom chat variable's name to its value; with `restore` (default true) each goes back to its previous value — or is removed when it had none — when the todo's iteration ends, `false` keeps them as set. The standard chat variable `todo` holds `<quest>/<id>` while the todo runs either way.
  @Field(key: 'chat_variables')
  TodoChatVariables? chatVariables;

  /// How the unit queued at this level is revisioned; overrides the quest's setting and is not applied on a member running inside a queued unit.
  @Field(key: 'revisioning_mode', values: ['main', 'releasebranch-strict', 'releasebranch-free'])
  String? revisioningMode;

  /// Whether the work is reviewed; the most specific value that is not `default` wins.
  @Field(values: ['review', 'no_review', 'default'])
  String? review;

  /// Marks a review todo: the round it reviews (the extension appends it as a group's last member when the group's work starts and its review is on).
  @Field(key: 'review_round', minimum: 1)
  int? reviewRound;

  /// Marks a rework todo: the review round whose findings it fixes.
  @Field(key: 'rework_round', minimum: 1)
  int? reworkRound;

  /// The todo this one was derived from (Worktracker)
  @Field(key: 'derived_from')
  String? derivedFrom;

  /// The feedback that raised this todo (Worktracker)
  @Field(key: 'feedback_source')
  String? feedbackSource;

  /// What happens when this todo is completed. `todos`: the targets (a bare id in this quest, `<quest>/<id>` in another). `action`: `unblock` sets the targets free (a group todo to `group`, any other to `not-started`, `decision-needed` with an open decision) without looking at their other conditions — a todo that must wait for its conditions names this one in its own `blocked_by` instead; `notify` sends the done notification to the quest and run in `filed_by` instead of the run that queued the todo. `instructions` are sent as a prompt to `quest` / `run`. `notify_prompt` is the done notification, sent to the run and session that queued the todo (the agent session that queued it with a tool, or the run and session chosen in the todo panel); without one the configured done-notification template is sent when the todo panel's Done notification box was on, or with `notify`. Every prompt is queued next in its run. For a group todo it all follows when its last member is completed. `report_to`: the document (`path#section`) the outcome is recorded in. `unblock` needs `todos`. Every part is optional.
  @Field(key: 'on_done')
  TodoOnDone? onDone;

  /// The events the todo reacts to besides its completion (`on_done`): `when` a core status change (`status`), a flow status change (`flow`, optionally of one `flow` only) or a member added to the group (`member_added`); `from` / `to` narrow a status change; `action` takes `on_done`'s actions and `dependency_update`; `instructions` are sent to `quest` / `run`.
  @Field(key: 'on_event')
  List<TodoOnEvent>? onEvent;

  /// The run state file this todo was migrated from by the _ai format migration (format version 14), relative to the quest folder: `config/process-state.<quest>[.<run>].yaml`, kept in `config/migrated/`. Written by the migration; a state file a todo names is not migrated again.
  @Field(key: 'migrated_from')
  String? migratedFrom;

  /// The processes started on the todo, the only place their state is kept; one entry per process and owner. A process with prompts keeps its `position` (the process stack), `variables` (its run parameters) and lane `run`; a state-only process (a flow facet `_ai/processes/<id>/<id>.flow.yaml`, no prompts) keeps its `status`. `history`: `{status or position, at, by}`, newest last, capped at the facet's `historyLimit` (default 10).
  List<TodoProcessEntry>? processes;

  /// Who filed this todo: the quest, process run, session and todo it was filed from, the queue item whose turn filed it (`item`, so a resend of that item lists what it filed already), and when (`yyyy-MM-ddTHH:MM` with `Z` or an offset). Every part is optional.
  @Field(key: 'filed_by')
  TodoFiledBy? filedBy;

  /// The resources this todo claims in addition to its packages (`scope.projects`), in the resource notation `<type>://<server>[:<port>]/<part>`: `git://<server>/<owner>/<repository>[@<branch>][#<path>]` (a path ending in `/` is a folder; no globs), `git-release://<server>/<owner>/<repository>/releases/<tag>[/<asset>]`, `named://<name>` (tom_todo_model `TomTodoResource`). Older forms (`<owner>/<repository>[#<glob>]`, `github/…`, `ai:…`, `infra:…`) are read and mapped never narrower, and warned about. An empty list claims nothing; absent, the todo's `scope` (else the quest's defaults) says what it claims.
  List<String>? resources;

  /// The queue holds this todo's claims for its group (`hold: group`) across the following stages of the same walk item, until a `claim_free` todo is completed or the item ends.
  @Field(key: 'claim_hold')
  bool? claimHold;

  /// When this todo is completed, the queue releases everything its group holds.
  @Field(key: 'claim_free')
  bool? claimFree;

  /// A group todo's leases: whole-group holds every member's resources for the whole walk; unset (per-member, the default) each member claims its own while it runs, the group itself only what it names.
  @Field(values: ['whole-group', 'per-member'])
  String? leases;

  /// A group todo whose order matters: its walk never runs a later member while an earlier one waits for a lease (the default skips ahead to a member whose resources are free and comes back before the group ends).
  bool? ordered;

  /// The stored item types: `todo`, `reminder`, `issue`, `dependency-change` (a later type is kept as written). Absent means `[todo]`, which every workspace todo is; the computed types (`journal-entry`, `mindmap-node`, `email`) are never written. An `issue` item lives in a quest's `issues*.todo.yaml` file and carries the `issue` mapping; a `dependency-change` item is an entry of the dependency changes of a release's `PRM` (its id `DEP-<n>`, its specification fields under `spec`), never a todo file's entry. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional.
  @Field(key: 'item_types')
  List<String>? itemTypes;

  /// A one-line abstract. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  @Field(mediaType: 'text/markdown')
  String? summary;

  /// Flagged by the user. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  bool? flag;

  /// The day the item may be begun (YYYY-MM-DD). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  @Field(type: 'date')
  String? start;

  /// One-shot reminders, in the order they were added (Webwork D1 §3.5.1): each rings once at its moment (`at`, or `before` `due` at `time`), not before `snoozed_until`; `acknowledged` records that it rang or was dismissed (the VS Code extension writes it before it sends one, so it rings once across windows and hosts). Nothing rings on a completed or cancelled todo.
  List<TodoReminder>? reminders;

  /// Hierarchical categories, inherited along a document tree (a leading `+` adds to the inherited set). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  List<String>? categories;

  /// Cross references to other items that are not structure. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  List<TodoRelated>? related;

  /// Who is to do it. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  List<TodoAddress>? assignees;

  /// The lists, journals and mindmaps the item appears in besides its home. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  List<TodoMembership>? memberships;

  /// The external anchor `<scheme>:<rest>` the item came from (`mail:`, `msg:`, `web:`, `ical:` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  @Field(pattern: r'^[A-Za-z][A-Za-z0-9+.-]*:[\s\S]+$')
  String? source;

  /// The todo's link into the specifications, as tom_specs writes it: `provider`, `form`, `interface`, `neededBy`, `changeItems`, `generated`; other keys are kept as written.
  TodoSpec? spec;

  /// The issue link of a todo raised from an issue: the origin's correlation id.
  @Field(key: 'origin_correlation_id')
  String? originCorrelationId;

  /// The internal correlation id of a todo raised from an issue.
  @Field(key: 'internal_correlation_id')
  String? internalCorrelationId;

  /// Who edited it last, in the form of `author`. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  @Field(key: 'edited_by')
  String? editedBy;

  /// The MIME type of `body` (`text/markdown`, `application/vnd.tom.webwork.<name>+yaml`, `application/pdf` ...). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  @Field(key: 'body_type')
  String? bodyType;

  /// The content beyond the description, read according to `body_type`: a mapping for a Webwork type, a string for a text type, base64 text otherwise. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  @UnionOf([JsonType.object, JsonType.string])
  Object? body;

  /// How the body is shown (slide and list presentation). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  @UnionOf([JsonType.object])
  Object? presentation;

  /// The item is a template. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  bool? template;

  /// The container extension: ordered children, each a reference slot (`$ref`, `embedded`, `alias`) or an inline item (an item mapping starting with `id`). Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  List<TodoChild>? children;

  /// The people extension. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  TodoPeople? people;

  /// The mail extension: an item with it is an email. Item model field (tom_todo_model 4.0, Webwork D1 §3); optional, and no workspace tool writes it.
  TodoMail? mail;

  /// The issue extension of an `issue` item (build_tom issues_in_quests.md § 2.3). Its lifecycle runs in `processes` (the state-only process `issue`).
  TodoIssue? issue;
}

/// Scope definition for context
class TodoScope {
  /// The packages the todo touches: full project names, as the project listing has them (`scope.project`, one project name, is retired into this list: _ai format version 16)
  List<String>? projects;

  /// Module name within the project
  String? module;

  /// Functional area (e.g., auth, api, ui)
  String? area;

  /// Specific files this scope affects
  List<String>? files;

  /// Workspace-relative path (file OR directory) the scope is anchored to. Complements the named fields: `projects`/`module`/`area` say WHAT, `path` says WHERE. Use it when the location is a directory, which `files` (a list of files) cannot express.
  String? path;
}

/// A child of a container item: a reference slot (`$ref`, `embedded`, `alias`) or an inline item, kept as written.
@Open()
class TodoChild {}

/// A reference entry: a todo kept in another quest, `<quest>/<id>`, under its record's id.
class TodoPointer {
  @Field(required: true)
  @AnyOf([Shape.string(pattern: todoIdPattern), Shape.string(pattern: issueIdPattern)])
  String id = '';

  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\s]+$')
  String ref = '';
}

/// Schema for YAML todo files used in the Tom workspace. OPTIONAL MEANS OMITTED-OR-NULL. Every optional field admits an explicit `null` alongside its own type, and the two say the same thing: this todo has no value for it. Only the three required keys on a todo (`id`, `description`, `status`) refuse null, because there a null is a real error rather than an absence. The reason is the writers: hand-authored and MCP-written todos omit what they do not set, but the VS Code todo panel serialises every field it knows about and fills the unset ones with null, so a UI edit to one todo would otherwise plant violations that block an unrelated commit -- the pre-commit guard validates the whole staged file. Modelling optionality as key-absence alone made that a recurring break, one field at a time (`completed_date`, `completed_by`, then `title`), so the tolerance is stated for the whole shape rather than for the fields that have failed so far. `reference` is the deliberate exception: its `path` / `url` / `description` are held by an `anyOf`, so a present-but-null key there would satisfy a constraint it does not actually meet.
@StoredIn('quests/{quest}/todos.{quest}.todo.yaml', name: 'own')
@StoredIn('quests/{quest}/{topic}.todo.yaml', name: 'topic')
@StoredIn('quests/{quest}/todos-archived.{quest}.todo.yaml', name: 'archived')
@StoredIn('quests/{quest}/todos-deleted.{quest}.todo.yaml', name: 'deleted')
@StoredIn('quests/{quest}/todos-suggested.{quest}.todo.yaml', name: 'suggested')
@StoredIn('quests/{quest}/history/{host}/sessions/{session}/session-todos.todo.yaml', name: 'session', tracked: false)
@StoredIn('quests/{quest}/candidates.{quest}.todo.yaml', name: 'candidates')
@StoredIn('quests/{quest}/issues.{quest}.todo.yaml', name: 'issueItems')
@StoredIn('{workspaceFolder}/workspace.todo.yaml', base: PathBase.tomRoot, name: 'workspace')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity(
  'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.3/todo.schema.json',
  version: '1.3',
)
@Targets([LanguageTarget.typescript, LanguageTarget.schema])
class TodoFile {
  /// Quest ID this todo list is associated with
  String? quest;

  /// Global scope for all todos in this file
  TodoScope? scope;

  /// Global references relevant to all todos
  List<TodoReference>? references;

  /// Date the todo file was created (YYYY-MM-DD)
  @Field(type: 'date')
  String? created;

  /// Date the todo file was last updated (YYYY-MM-DD)
  @Field(type: 'date')
  String? updated;

  /// Author of the todo file
  String? author;

  /// List of todo items; an entry with `ref` is a reference entry (`$defs/pointer`).
  @Field(required: true)
  @When.present('ref', thenIs: TodoPointer, elseIs: TodoRecord)
  List<Object> todos = [];
}
