// The POM journals with a JSON form on disk and the lease table (04a_agkit6): the Q&A trail (`*.qa.yaml`, mirroring
// the hand-kept `.tom/json-schema/ai/qa-trail.schema.json`), the Needs-attention store (`~/.tom/attention/`, as the
// extension's `doc/needs_attention_store.md` documents it) and the lease table (the JSON message of the commit the git
// ref `refs/tom-leases/table` points at; compare-and-swap, no schema file).
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

import '../../json_value.dart';

// The POM runtime state: the Q&A trail of a quest (04a_agkit6). One YAML file per ask and per answer of
// tomAi_answerUser in `_ai/quests/<quest>/question_and_answers/`, written by the host that asked or answered
// (tom_vscode_extension src/utils/qaTrail.ts): created with an exclusive create (`wx`, a name taken gets `-2`, `-3`,
// ...), completed in place with `writeFileAtomic` (temporary file and rename; src/utils/atomicWrite.ts); a host deletes
// its own oldest files past `trail.compact.maxEntries`. The record mirrors the hand-kept
// `.tom/json-schema/ai/qa-trail.schema.json` (the schema comparison).
//
// The doc comments carry the hand-kept schema's descriptions word for word (they become the generated schema's
// descriptions), angle brackets of placeholders such as `<quest>` included; members the hand-kept schema leaves
// undocumented stay undocumented here. The definition's own documentation lints are off in this file.

/// An MD Browser ask's document: as shown, and as answered when it still existed (the file itself may be deleted).
class QaTrailDocument {
  @Field(required: true)
  String path = '';

  @Field(required: true)
  String text = '';

  String? answeredText;

  bool? truncated;
}

/// A question's resolution.
class QaTrailAnswer {
  /// What came back, verbatim (a timeout's fallback included).
  @Field(required: true)
  String text = '';

  /// Who or what resolved it: vscode, telegram, timeout, cancel, queue item, …
  @Field(required: true)
  String by = '';

  /// ISO time.
  @Field(required: true)
  String at = '';

  /// What the answer set off: the prompt it queued, the process move.
  String? outcome;
}

class QaTrailSuggestedPrompt {
  @Field(required: true)
  String label = '';

  @Field(required: true)
  String text = '';
}

/// _ai/quests/<quest>/question_and_answers/<yyyymmdd_hhmmss>_<description>.qa.yaml: one ask (tomAi_askUser, tomAi_askUserPicker, tomAi_askInMdBrowser, an intercepted AskUserQuestion, a message into a waiting turn) or one answer of tomAi_answerUser. Written by the host that asked or answered (src/utils/qaTrail.ts); an ask's file is written when it opens and completed when it resolves. Only its host rewrites it.
@StoredIn('quests/{quest}/question_and_answers/{timestamp}_{description}.qa.yaml')
@WriteDiscipline(WriteMode.atomicReread)
@SchemaIdentity('https://tom.al-the-bear.dev/schemas/ai/qa-trail.schema.json', version: '1')
class QaTrail {
  @Field(required: true, constValue: 'tom-qa-trail')
  String format = 'tom-qa-trail';

  @Field(required: true, minimum: 1)
  int formatVersion = 1;

  /// The entry's id: the Q&A journal's block id (q-<request id> for an ask, g-… for an answer).
  @Field(required: true, minLength: 1)
  String id = '';

  /// question: an ask put to the user; answer: an answer of tomAi_answerUser.
  @Field(required: true, values: ['question', 'answer'])
  String kind = 'question';

  /// A question: open until it resolves, then answered (by the user) or closed (timed out, cancelled, the panel closed). An answer: given.
  @Field(required: true, values: ['open', 'answered', 'closed', 'given'])
  String status = 'open';

  @Field(required: true, minLength: 1)
  String quest = '';

  /// The machine that wrote it; only it rewrites the file.
  @Field(required: true, minLength: 1)
  String host = '';

  /// The process run of the asking (answering) turn.
  @Field(required: true, minLength: 1)
  String run = '';

  String? session;

  /// The todo the asking (answering) queue item ran, when it ran one.
  String? todo;

  /// The queue item of the asking (answering) turn.
  String? queueItem;

  /// The tool that asked or answered.
  @Field(required: true, minLength: 1)
  String tool = '';

  /// ISO time it was asked (given).
  @Field(required: true)
  String time = '';

  @Field(required: true)
  String title = '';

  /// A question's texts, in order, with their question blocks (an MD Browser ask: the document's path).
  List<String>? questions;

  /// The choices offered (button / item labels).
  List<String>? choices;

  /// An MD Browser ask's document: as shown, and as answered when it still existed (the file itself may be deleted).
  QaTrailDocument? document;

  /// A question's resolution.
  QaTrailAnswer? answer;

  /// An answer's: the user's question, quoted.
  String? userQuestion;

  /// An answer's text, Markdown.
  String? text;

  List<QaTrailSuggestedPrompt>? suggestedPrompts;

  /// <quest>/<id> — <title> of each suggested todo.
  List<String>? suggestedTodos;
}

// The POM runtime state: the Needs-attention store (04a_agkit6). A machine-wide folder `~/.tom/attention/` (Windows
// `%USERPROFILE%\.tom\attention\`) that any program writes, so a script finds it with no VS Code running; every Tom AI
// window of the machine lists it in the Q&A editor. The contract is tom_vscode_extension doc/needs_attention_store.md;
// the writers are the extension (src/services/attentionStore.ts, the window: src/handlers/qaAttention.ts,
// src/handlers/entryActionRunner.ts; the agent: src/tools/needs-attention-tools.ts) and the tom_build_base command line
// (lib/src/attention/attention_store.dart, attention_tool.dart). No hand-kept schema exists; the doc comments follow
// the contract document.
//
// Every JSON file of the store is written atomically: a temporary file in the same folder whose name starts with a dot
// (`.<id>.json.<pid>.tmp`), renamed over the target (src/utils/atomicWrite.ts `writeFileAtomic`; Dart `_writeAtomic`);
// readers skip dot names. Not modelled (no fields): `notified/<id>`, an empty marker the first window that tells USER
// NOTIFICATIONS about the item creates exclusively (`wx`, `claimAttentionNotice`). Items, closed items, answers and
// markers older than 30 days are deleted by whichever reader comes next (`pruneAttentionStore`); an open item in the
// NA Archive is kept. The folder belongs to one machine: nothing is relayed between hosts, nothing is under version
// control.

/// Where an item comes from: the host it was posted on and, as known, the quest, run, program, folder and process.
@Open()
class AttentionSource {
  /// The short host name of the machine the item was posted on.
  @Field(required: true)
  String host = '';

  /// The quest the item belongs to; a `wait` item is listed under it in the Questions tab.
  String? quest;

  /// The process run of [quest]; with it a `wait` item makes that run wait for the user.
  String? run;

  /// The program's name (`tomAi_needsAttention` for an agent).
  String? script;

  /// The folder the program ran in.
  String? cwd;

  /// The program's process id.
  int? pid;
}

/// A button of an item: `{id, label, kind, ...}`, the Q&A editor's one action set every kind of entry carries
/// (src/utils/entryActions.ts). Dismiss is always there and is not listed.
@Open()
@When.equals('kind', 'run', then: [Require.present('command')])
@When.equals('kind', 'copy', then: [Require.present('command')])
@When.equals('kind', 'queueTodo', then: [Require.present('todo')])
@When.equals('kind', 'sendPrompt', then: [Require.present('prompt')])
@When.equals('kind', 'sendToQuestMaster', then: [Require.present('prompt')])
@When.equals('kind', 'suggestTodo', then: [Require.present('record')])
@When.equals('kind', 'fileIntoGroup', then: [Require.present('record')])
class AttentionAction {
  /// Letters, digits, `.`, `_`, `-` (at most 128), not starting with a dot; unique in its item; never `dismiss`
  /// (reserved).
  @Field(required: true, pattern: r'^(?!dismiss$)[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$')
  String id = '';

  /// The button's text.
  @Field(required: true, minLength: 1)
  String label = '';

  /// What a click does: `answer` only records the click; `run` runs `command` in a terminal of the clicked window;
  /// `copy` copies `command`; `queueTodo` queues `todo`; `sendPrompt` / `sendToQuestMaster` queue `prompt`;
  /// `suggestTodo` / `fileIntoGroup` add the todo `record`.
  @Field(
    required: true,
    values: ['suggestTodo', 'fileIntoGroup', 'queueTodo', 'sendPrompt', 'sendToQuestMaster', 'answer', 'run', 'copy'],
  )
  String kind = 'answer';

  /// `run` / `copy`: the command line.
  String? command;

  /// `run`: the folder it runs in.
  String? cwd;

  /// `run`: the shell the terminal starts (default the user's).
  String? shell;

  /// `queueTodo`: `<quest>/<todo id>`.
  @Field(pattern: r'^[^/\s]+/[^/\s]+$')
  String? todo;

  /// `sendPrompt` / `sendToQuestMaster`: the prompt.
  String? prompt;

  /// The quest it goes to (default the entry's, else the window's).
  String? quest;

  /// `queueTodo` / `sendPrompt`: the run preselected (default the entry's).
  String? run;

  /// `queueTodo` / `sendPrompt` / `sendToQuestMaster`: the queue place preselected (default `end`; a todo: the
  /// queue-place switch).
  @Field(values: ['end', 'top', 'next'])
  String? position;

  /// `suggestTodo` / `fileIntoGroup`: the complete todo record, as tomAi_createQuestTodo takes it (with its `id`).
  Map<String, JsonValue>? record;

  /// `suggestTodo`: the todo file it names in its quest.
  String? file;

  /// `fileIntoGroup`: the group todo it joins; unset: picked.
  String? group;
}

/// An item of the Needs-attention store: what needs the user — a CI run waiting on a stale lock, a command only the
/// user can run, a todo to queue. An open item is `items/<id>.json`, written by the script or agent that posts it; a
/// closed one `closed/<id>.json` (the extension and tom_build_base write it with `closed: true` and `updated`, then
/// remove the file from `items/`). An item with `closed: true` is closed wherever it lies. A reader ignores keys it
/// does not know; a file that does not read as an item is skipped (not deleted while younger than 30 days).
@StoredIn('.tom/attention/items/{id}.json', base: PathBase.home, format: FileFormat.json, tracked: false, name: 'open')
@StoredIn(
  '.tom/attention/closed/{id}.json',
  base: PathBase.home,
  format: FileFormat.json,
  tracked: false,
  name: 'closed',
)
@WriteDiscipline(WriteMode.atomicReread)
@Open()
class AttentionItem {
  /// The format version: `1`.
  @Field(required: true, minimum: 1)
  int version = 1;

  /// The file name without `.json`: letters, digits, `.`, `_`, `-`, not starting with a dot, at most 128 characters.
  /// Unique on the machine; `att-<yymmdd>-<hhmmss>-<4 random>` is the form the extension makes.
  @Field(required: true, pattern: r'^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$')
  String id = '';

  /// When it was posted, an ISO time. The tab lists the newest first.
  @Field(required: true, type: 'date-time')
  String created = '';

  /// When it last changed.
  @Field(type: 'date-time')
  String? updated;

  /// Where it comes from.
  @Field(required: true)
  AttentionSource source = AttentionSource();

  /// One line: what needs the user.
  @Field(required: true, minLength: 1)
  String title = '';

  /// The details, Markdown.
  @Field(mediaType: 'text/markdown')
  String? text;

  /// `notify` (the default): for later review, in the Needs attention tab. `wait`: a program waits for the answer — a
  /// question of the Questions tab, its run waiting for the user.
  @Field(values: ['notify', 'wait'], defaultValue: 'notify')
  String? mode;

  /// The buttons, in order. Dismiss is always there and is not listed.
  List<AttentionAction>? actions;

  /// `true`: the item is closed. A reader treats it as closed wherever it lies.
  bool? closed;

  /// The ids of the todos the user created from the item with the Q&A editor's Create todo…, written by the window:
  /// the item was taken up. A program does not write it.
  List<String>? todos;

  /// The Q&A editor's NA Archive: the user moved this open `notify` item off the Needs attention tab, with a reminder
  /// or none. Written by the window; an item in the archive is never pruned. A `wait` item is never archived.
  AttentionArchiveMark? archived;

  /// When the item came back from the NA Archive (its reminder was due), an ISO time: it is new again from then, and
  /// its age counts from then.
  @Field(type: 'date-time')
  String? reminded;
}

/// An open item's place in the Q&A editor's NA Archive: since when, and when it comes back.
@Open()
class AttentionArchiveMark {
  /// When it was archived, an ISO time.
  @Field(required: true, type: 'date-time')
  String at = '';

  /// When it comes back to the Needs attention tab, an ISO time; absent: no reminder, it stays until restored.
  @Field(type: 'date-time')
  String? remindAt;
}

/// Who answered: the window clicked, its host, and the remote device when the click came through the remote view.
@Open()
class AttentionAnswerBy {
  /// The window id of the window that was clicked.
  @Field(required: true)
  String window = '';

  /// The host name of that window's machine (`os.hostname()`).
  @Field(required: true)
  String host = '';

  /// The remote device the click came from (the remote view; src/handlers/entryActionRunner.ts).
  String? device;
}

/// The user's click on an item, `answers/<id>.json`, written by the window. A waiting program polls for the file (once
/// a second is enough), acts on it and then closes its item.
@StoredIn('.tom/attention/answers/{id}.json', base: PathBase.home, format: FileFormat.json, tracked: false)
@WriteDiscipline(WriteMode.atomicReread)
@Open()
class AttentionAnswer {
  /// The id of the item answered (the file name without `.json`).
  @Field(required: true, pattern: r'^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$')
  String id = '';

  /// The action's id, or `dismiss` when the user dismissed the item.
  @Field(required: true, minLength: 1)
  String action = '';

  /// When the user clicked, an ISO time.
  @Field(required: true, type: 'date-time')
  String at = '';

  /// Who answered.
  @Field(required: true)
  AttentionAnswerBy by = AttentionAnswerBy();
}

/// The windows' read marker, `seen.json`: the items created after it are counted new. Moved up only, never back.
@StoredIn('.tom/attention/seen.json', base: PathBase.home, format: FileFormat.json, tracked: false)
@WriteDiscipline(WriteMode.atomicReread)
@Open()
class AttentionSeen {
  /// The `created` time of the newest item shown, an ISO time.
  @Field(required: true, type: 'date-time')
  String seen = '';
}

// The POM runtime state: the lease table of a repository (04a_agkit6). Who works on which resources, so two runs —
// also on two machines — do not work on the same ones (tom_vscode_extension src/utils/leaseTable.ts, the format and
// the rules; src/services/leaseStore.ts, the store; src/services/releaseLease.ts, the release lease).
//
// Storage: one ref per repository in its remote, `refs/tom-leases/table`, pointing at one parentless commit with git's
// empty tree (4b825dc642cb6eb9a060e54bf8d69288fbee4904), author and committer `Tom AI leases
// <leases@tom-ai.invalid>`, whose commit MESSAGE is the table as JSON (`JSON.stringify(table, null, 2)` plus a newline).
// No file and no blob holds it, and there is no history: the machine's resource log is the history. A reader fetches
// it into the private ref `refs/tom-leases-local/table` (`git fetch --no-tags --no-write-fetch-head origin
// +refs/tom-leases/table:refs/tom-leases-local/table`) and reads `git log -1 --format=%B`; no ref yet reads as an empty
// table. A writer makes a new commit (`git commit-tree <empty tree> -m <table>`) and pushes it with
// `--force-with-lease=refs/tom-leases/table:<sha read>` (compare-and-swap; a lost race reads again, at most 5 attempts),
// one writer per repository on a machine (a lock directory in the extension's global storage, stale after 60 s).
// Which repositories: repos.yaml entries of kind code, fork, ai and binaries; named resources (the release lease
// `named://release/<product>@<line>`) live in the table of the repository chosen for them (the root's).
//
// The reader (`parseLeaseTable`) refuses the whole table — no claim writes over it — for bad JSON, another format, a
// lease without its fields or a resource the notation refuses; it ignores unknown keys and the writer drops them
// (`formatLeaseTable` writes only the known ones), so the records are closed. No schema file is generated (gitRef).

/// Whose work a lease protects: the window on its machine, the quest and run (lane), and the queue item, todo, group
/// or feature it works for. A release lease's holder is the release todo (`todo`) in the release's lane (`run`,
/// `rel-<product>-<major>_<minor>_<patch>`), with `item`, `group` and `feature` null. Two holders are the same work
/// when they name the same group of the same quest, the same feature, or else the same item of the same window, quest
/// and run on the same machine: the same holder never conflicts with itself.
class LeaseHolder {
  /// The machine's short host name, lower case (`host1`).
  @Field(required: true, minLength: 1)
  String machine = '';

  /// The window id (`w-<8 hex>`).
  @Field(required: true, minLength: 1)
  String window = '';

  /// The quest the work belongs to.
  @Field(required: true, minLength: 1)
  String quest = '';

  /// The process run (lane) the work runs in.
  @Field(required: true, minLength: 1)
  String run = '';

  /// The queue item the lease was claimed for; null when none (written as null).
  String? item;

  /// The todo the work is on (a release lease: the release todo); null when none.
  String? todo;

  /// The group todo whose walk holds the lease; null when none.
  String? group;

  /// The feature the work is for; null when none.
  String? feature;
}

/// One lease: the resources one holder works on, since when, and when it was last renewed. A window renews its leases
/// every 15 minutes; a lease is stale after 30 minutes without renewal, and a stale lease still holds — only the user
/// frees it. A release lease is an ordinary lease on the resource `named://release/<product>@<line>`: its product,
/// line, release todo and lane are read from the resource and the holder, not stored.
class Lease {
  /// The lease's id: `l-<claim time, ISO without milliseconds>-<machine>-<4 random letters or digits>`.
  @Field(required: true, minLength: 1)
  String id = '';

  /// The resources held, in the resource notation's normal form: `git://<server>/<owner>/<repository>[@<branch>][#<path>]`
  /// (a path ending in `/` a folder), `git-release://<server>/<owner>/<repository>/releases/<tag>[/<asset>]`,
  /// `named://<name>`. Two resources overlap when one path is a prefix of the other by whole segments.
  @Field(required: true, itemMinLength: 1)
  List<String> resources = [];

  /// `work`, or `merge` for a release-branch merge.
  @Field(required: true, values: ['work', 'merge'])
  String purpose = 'work';

  /// Whose work the lease protects.
  @Field(required: true)
  LeaseHolder holder = LeaseHolder();

  /// When the lease was claimed, an ISO time.
  @Field(required: true, type: 'date-time')
  String claimedAt = '';

  /// When the lease was last renewed (or claimed), an ISO time; 30 minutes past it the lease is stale.
  @Field(required: true, type: 'date-time')
  String renewedAt = '';
}

/// The lease table of a repository: `{format: 1, leases: [...]}`, the commit message of the parentless empty-tree commit
/// `refs/tom-leases/table` points at in the repository's remote (`{repository}` the repository's repos.yaml path),
/// written by compare-and-swap on that ref.
@StoredIn('{repository}/refs/tom-leases/table', base: PathBase.tomRoot, format: FileFormat.gitRef)
@WriteDiscipline(WriteMode.gitCompareAndSwap)
class LeaseTable {
  /// The table's format: `1`. A table of another format is unreadable (no claim writes over it).
  @Field(required: true, constValue: 1)
  int format = 1;

  /// The leases, in the order they were claimed.
  @Field(required: true)
  List<Lease> leases = [];
}
