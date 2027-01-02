// The doc comments carry the hand-kept schemas' descriptions word for word (they become the generated schemas'
// descriptions), angle brackets of placeholders such as `<quest>` included; members the hand-kept schemas leave
// undocumented stay undocumented here. The definition's own documentation lints are off in this file.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

class ProcessDefinitionInput {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String name = '';

  /// What it holds: a document, a list of documents, a folder.
  @Field(values: ['document', 'documents', 'folder'])
  String? kind;

  String? description;

  /// An input the starting step must fill.
  bool? required;
}

class ProcessDefinitionSettingsBranches {
  /// The automatically appended merge todo or item.
  bool? autoMerge;
}

class ProcessDefinitionSettingsReleaseMaster {
  /// The interval of the release_master's quiet check; 0 off.
  @Field(minimum: 0)
  int? quietCheckMinutes;
}

/// The what-changed prompts to the quest keeper: the master switch and one per trigger.
class ProcessDefinitionSettingsWhatChanged {
  bool? enabled;

  bool? finishedTodo;

  bool? finishedGroup;

  bool? releasePhaseFinished;

  bool? releaseTagged;

  bool? merge;
}

/// The built-in mechanisms' switches the process sets while one of its items runs in a run (applied at run level, restored when the process ends). Only the known switches and values (src/utils/processSettings.ts); the revisioning mode is no setting (it is the declaration revisioning_mode), and branch creation and the phase hold have no switch.
class ProcessDefinitionSettings {
  /// The review todo of a group: no_review when the process has its own review step.
  @Field(values: ['review', 'no_review', 'default'])
  String? review;

  /// Claiming leases automatically; off still checks and waits.
  @Field(values: ['on', 'off'])
  String? leases;

  /// The deputy setting (07_cex4): user — every ask an agent of the process's items raises waits for the user; no deputy answers it, whatever the run's, quest's or workspace's setting says.
  @Field(values: ['user'])
  String? deputy;

  ProcessDefinitionSettingsBranches? branches;

  // No longer written: main's extension dropped the release master's quiet check (relevt2) and its schema refuses the
  // key. Kept declared within format 16 so an older process file still reads (DP-part-definition-4; the schema
  // comparison's allowance names it).
  ProcessDefinitionSettingsReleaseMaster? releaseMaster;

  /// The what-changed prompts to the quest keeper: the master switch and one per trigger.
  ProcessDefinitionSettingsWhatChanged? whatChanged;

  /// The quest keeper's heartbeat entries by their time (HH:MM), enabled or not.
  @Field(keyPattern: r'^([01]\d|2[0-3]):[0-5]\d$')
  Map<String, bool>? heartbeat;
}

/// Per process type (release for a release-todo process, group, todo, prompt), the aspect choices its prompts get, in the level format: a choice, a list of choices (replacing), a list with "+" on every entry (adding), or remove. Aspect and choice names are checked against the aspect store; an aspect the extension sets is refused.
class ProcessDefinitionGuidelines {
  /// An aspect map in the level format: aspect → a choice, a list of choices, a list with "+" on every entry, or remove.
  @Field(keyPattern: r'^[^/\n\r]+$')
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1), minItems: 1)])
  Map<String, Object>? release;

  /// An aspect map in the level format: aspect → a choice, a list of choices, a list with "+" on every entry, or remove.
  @Field(keyPattern: r'^[^/\n\r]+$')
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1), minItems: 1)])
  Map<String, Object>? group;

  /// An aspect map in the level format: aspect → a choice, a list of choices, a list with "+" on every entry, or remove.
  @Field(keyPattern: r'^[^/\n\r]+$')
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1), minItems: 1)])
  Map<String, Object>? todo;

  /// An aspect map in the level format: aspect → a choice, a list of choices, a list with "+" on every entry, or remove.
  @Field(keyPattern: r'^[^/\n\r]+$')
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1), minItems: 1)])
  Map<String, Object>? prompt;
}

class ProcessDefinitionOutput {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String name = '';

  /// What it holds: a document, a list of documents, a folder.
  @Field(values: ['document', 'documents', 'folder'])
  String? kind;

  String? description;

  /// An output that must be set before the process finishes as a subprocess.
  bool? required;

  /// The value when none was set: a text with ${input.<name>}, e.g. ${input.folder}/consolidated.md.
  String? value;
}

class ProcessDefinitionFollowUp {
  /// The process to continue in (its id under _ai/processes/).
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String process = '';

  /// The phase to continue at; default the process's first phase.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? phase;

  /// The step of that phase to continue at (with phase); default its first step.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? step;

  /// Shown with the option: what continuing there is for.
  String? description;

  /// The chat variables the follow-up relies on; their values are recorded with the switch (the run's chat variables stay as they are).
  @Field(pattern: r'^[A-Za-z0-9_.-]+$')
  List<String>? carry;

  /// The call context: name → text, resolved by the placeholder engine when the switch is made (file names, comments); the follow-up's prompts read each as ${origin.<name>}, and ${process-origin} names where it came from.
  Map<String, String>? context;
}

class ProcessPhaseFollowUp {
  /// The process to continue in (its id under _ai/processes/).
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String process = '';

  /// The phase to continue at; default the process's first phase.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? phase;

  /// The step of that phase to continue at (with phase); default its first step.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? step;

  /// Shown with the option: what continuing there is for.
  String? description;

  /// The chat variables the follow-up relies on; their values are recorded with the switch (the run's chat variables stay as they are).
  @Field(pattern: r'^[A-Za-z0-9_.-]+$')
  List<String>? carry;

  /// The call context: name → text, resolved by the placeholder engine when the switch is made (file names, comments); the follow-up's prompts read each as ${origin.<name>}, and ${process-origin} names where it came from.
  Map<String, String>? context;
}

@OnePresent(['path', 'paths', 'fromVariable'])
class ProcessSubstepDocument {
  /// One file: workspace-relative (or absolute); placeholders: ${<chat variable>} (e.g. ${idea-document}, ${quest}), ${input.<name>}, ${output.<name>}, ${dirname:<variable>} (the folder of a path a variable holds). A .md file opens in the MD Browser, a .process.yaml under _ai/processes/ in the process editor, any other file in its default editor.
  @Field(minLength: 1)
  String? path;

  /// A group of files under the label, each a path with placeholders as `path` has them.
  @Field(itemMinLength: 1, minItems: 1)
  List<String>? paths;

  /// A group: the chat variable of the run that holds the files, comma-separated workspace-relative paths (e.g. design-files). Empty or unset: the label with none yet.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9._-]*$')
  String? fromVariable;

  /// What the link says (a group: its heading); default: the file name.
  String? label;
}

class ProcessSubstep {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String id = '';

  String? name;

  /// Markdown.
  String? description;

  /// What is to be done when it starts: the part of the prompt a process action (Next, Repeat, Gate passed, ...) adds for it.
  String? prompt;

  /// The named session it runs in (a <name>.session.json of the quest's history folder); inherited from its step and phase when unset. A name, or the name with the session it is based on, its lifetime and its profile (so a missing session is created from the definition).
  @OneOf([
    Shape.string(
      pattern:
          r'^([A-Za-z0-9]|\$\{(phase|step|substep)-iteration\})([A-Za-z0-9_-]|\$\{(phase|step|substep)-iteration\})*$',
    ),
    ProcessSessionSpec,
  ])
  Object? session;

  /// The role doing it: a folder name under _ai/roles/.
  String? role;

  bool? repeatable;

  @Field(minimum: 1)
  int? maxIterations;

  /// Done by the user, not by an agent (reviewing, answering, approving): runs no prompt — no prompt or session allowed — and Proceed asks the user to confirm it is done. Not on a gate, nor on a step with sub-steps (flag the sub-steps); the validator enforces both.
  bool? userAction;

  /// The processes that may start from here as a subprocess: a level on the quest's process stack that hands a result back. A closed list: nothing else starts from this position. A sub-step without lists of its own takes its step's.
  @OneOf([Shape.string(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$'), ProcessListEntry])
  List<Object>? subprocesses;

  /// The processes that may start from here as a branch: a level on the quest's process stack that hands nothing back. A closed list, like subprocesses.
  @OneOf([Shape.string(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$'), ProcessListEntry])
  List<Object>? branches;

  /// The documents this position puts in front of the user (a review step's): the PROCESS view shows each under its label — one file as a link, a group as its label with a link per file — and the process tools name them. A sub-step without its own takes its step's.
  List<ProcessSubstepDocument>? documents;
}

/// A loop step: runs `process` on each member — over: groups (the groups of the input release todo; only in a process of input release-todo, naming a process of input group) or over: todos (the todos of the input group; only in a group process, naming a todo process). The named process is a todo-execution process and works in every revisioning mode this one declares. The step has no prompt, sub-steps, decision or processes of its own; not on a gate or post-gate step.
class ProcessLoop {
  @Field(required: true, values: ['groups', 'todos'])
  String over = '';

  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String process = '';

  /// Default: three times the members at the loop's start.
  @Field(minimum: 1)
  int? maxIterations;
}

@OnePresent(['path', 'paths', 'fromVariable'])
class ProcessStepDocument {
  /// One file: workspace-relative (or absolute); placeholders: ${<chat variable>} (e.g. ${idea-document}, ${quest}), ${input.<name>}, ${output.<name>}, ${dirname:<variable>} (the folder of a path a variable holds). A .md file opens in the MD Browser, a .process.yaml under _ai/processes/ in the process editor, any other file in its default editor.
  @Field(minLength: 1)
  String? path;

  /// A group of files under the label, each a path with placeholders as `path` has them.
  @Field(itemMinLength: 1, minItems: 1)
  List<String>? paths;

  /// A group: the chat variable of the run that holds the files, comma-separated workspace-relative paths (e.g. design-files). Empty or unset: the label with none yet.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9._-]*$')
  String? fromVariable;

  /// What the link says (a group: its heading); default: the file name.
  String? label;
}

class ProcessStepFollowUp {
  /// The process to continue in (its id under _ai/processes/).
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String process = '';

  /// The phase to continue at; default the process's first phase.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? phase;

  /// The step of that phase to continue at (with phase); default its first step.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? step;

  /// Shown with the option: what continuing there is for.
  String? description;

  /// The chat variables the follow-up relies on; their values are recorded with the switch (the run's chat variables stay as they are).
  @Field(pattern: r'^[A-Za-z0-9_.-]+$')
  List<String>? carry;

  /// The call context: name → text, resolved by the placeholder engine when the switch is made (file names, comments); the follow-up's prompts read each as ${origin.<name>}, and ${process-origin} names where it came from.
  Map<String, String>? context;
}

class ProcessDecisionTarget {
  /// `<phase>/<step>`, `<phase>` (its first step), or a step of the decision step's own phase.
  @Field(required: true, pattern: r'^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)?$')
  String to = '';

  /// What the choice says; default `Go to <where>`.
  String? label;

  /// auto: when this target is taken; user, judge: shown with it.
  @OneOf([ProcessVariableCondition, ProcessJudgeCondition])
  Object? when;
}

/// A decision step: it runs when the step before it has finished and chooses where the process goes next — any step or phase of the process, earlier or later. No sub-steps and no userAction; not on a gate or a post-gate step (the validator enforces these and that every target exists).
class ProcessDecision {
  /// auto: the extension takes the first target whose `when:` holds (a target without one always holds), the user decides when none does; user (default): the Decide… dialog; judge: Proceed runs the step's prompt and the agent chooses (tomAi_setProcessState `decide`).
  @Field(values: ['auto', 'user', 'judge'])
  String? mode;

  /// Gate, or decision in user mode: who decides it. user: the user only, never an agent or a deputy; agent (the default): an agent may, at once or after the user had the first chance for userFirst minutes, by its deputy. The validator reports a gate without it as info.
  @Field(values: ['user', 'agent'])
  String? decidedBy;

  /// With decidedBy agent: the minutes the user gets the first chance before the deputy decides; absent or 0: the deputy at once. Refused with decidedBy user.
  @Field(values: [0, 1, 3, 5, 15, 30, 60, 120])
  int? userFirst;

  /// With decidedBy agent: who decides for the user; default judge. Refused with decidedBy user.
  @Field(values: ['judge', 'coordinator', 'questKeeper'])
  String? deputy;

  @Field(required: true, minItems: 1)
  List<ProcessDecisionTarget> targets = [];
}

class ProcessStep {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String id = '';

  String? name;

  /// Markdown.
  String? description;

  /// What is to be done when it starts: the part of the prompt a process action (Next, Repeat, Gate passed, ...) adds for it.
  String? prompt;

  /// The named session it runs in (a <name>.session.json of the quest's history folder); inherited from its step and phase when unset. A name, or the name with the session it is based on, its lifetime and its profile (so a missing session is created from the definition).
  @OneOf([
    Shape.string(
      pattern:
          r'^([A-Za-z0-9]|\$\{(phase|step|substep)-iteration\})([A-Za-z0-9_-]|\$\{(phase|step|substep)-iteration\})*$',
    ),
    ProcessSessionSpec,
  ])
  Object? session;

  /// The role doing it; with sub-steps, the role of those that name none.
  String? role;

  bool? repeatable;

  @Field(minimum: 1)
  int? maxIterations;

  /// May be left out: the PROCESS view offers Leave out at its start, and leaving it out is recorded in the process state with its reason. Not on a gate (the validator refuses it there).
  bool? optional;

  /// Runs only when this holds. Not on a gate (the validator refuses it there).
  @OneOf([ProcessVariableCondition, ProcessJudgeCondition])
  Object? when;

  /// A step with sub-steps is no action of its own but a group of them.
  @Field(minItems: 1)
  List<ProcessSubstep>? substeps;

  /// Done by the user, not by an agent (reviewing, answering, approving): runs no prompt — no prompt or session allowed — and Proceed asks the user to confirm it is done. Not on a gate, nor on a step with sub-steps (flag the sub-steps); the validator enforces both.
  bool? userAction;

  /// Gate only: where a failed gate goes — the id of one of the phase's steps (or the gate's own id). Unset: the gate is run again. The validator refuses it on other steps and checks the id.
  String? onFail;

  /// A loop step: runs `process` on each member — over: groups (the groups of the input release todo; only in a process of input release-todo, naming a process of input group) or over: todos (the todos of the input group; only in a group process, naming a todo process). The named process is a todo-execution process and works in every revisioning mode this one declares. The step has no prompt, sub-steps, decision or processes of its own; not on a gate or post-gate step.
  ProcessLoop? loop;

  /// Gate only: who passes it — user (the user only) or agent (the default). The validator refuses it on other steps.
  @Field(values: ['user', 'agent'])
  String? decidedBy;

  /// With decidedBy agent: the minutes the user gets the first chance before the deputy decides; absent or 0: the deputy at once. Refused with decidedBy user.
  @Field(values: [0, 1, 3, 5, 15, 30, 60, 120])
  int? userFirst;

  /// With decidedBy agent: who decides for the user; default judge. Refused with decidedBy user.
  @Field(values: ['judge', 'coordinator', 'questKeeper'])
  String? deputy;

  /// The processes that may start from here as a subprocess: a level on the quest's process stack that hands a result back. A closed list: nothing else starts from this position. A sub-step without lists of its own takes its step's.
  @OneOf([Shape.string(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$'), ProcessListEntry])
  List<Object>? subprocesses;

  /// The processes that may start from here as a branch: a level on the quest's process stack that hands nothing back. A closed list, like subprocesses.
  @OneOf([Shape.string(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$'), ProcessListEntry])
  List<Object>? branches;

  /// The documents this position puts in front of the user (a review step's): the PROCESS view shows each under its label — one file as a link, a group as its label with a link per file — and the process tools name them. A sub-step without its own takes its step's.
  List<ProcessStepDocument>? documents;

  /// Follow-up processes (vscimpb47): where the quest may continue when this level ends — another process (or this one) at a named phase and step, the first ones by default. Offered as an option of the decision at the end of the level (a step with follow-ups ends at a decision; the process's at the end of its last phase); the user picks it, the position switches there in the same run, its chat variables kept, and the switch is recorded (state `origins`, the Q&A journal). The validator checks that the process, phase and step exist.
  List<ProcessStepFollowUp>? followUps;

  /// A decision step: it runs when the step before it has finished and chooses where the process goes next — any step or phase of the process, earlier or later. No sub-steps and no userAction; not on a gate or a post-gate step (the validator enforces these and that every target exists).
  ProcessDecision? decision;

  /// A goto step: when the process reaches it, it goes on at this step or phase (`<phase>/<step>`, `<phase>` or a step of this phase) — an automatic decision with one target. Not with `decision`, sub-steps or userAction; not on a gate or post-gate step (the validator enforces these and that the target exists).
  @Field(pattern: r'^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)?$')
  String? goto;
}

class ProcessPostGateTodo {
  @Field(required: true, minLength: 1)
  String title = '';

  String? description;
}

@OnePresent(['path', 'paths', 'fromVariable'])
class ProcessPostGateDocument {
  /// One file: workspace-relative (or absolute); placeholders: ${<chat variable>} (e.g. ${idea-document}, ${quest}), ${input.<name>}, ${output.<name>}, ${dirname:<variable>} (the folder of a path a variable holds). A .md file opens in the MD Browser, a .process.yaml under _ai/processes/ in the process editor, any other file in its default editor.
  @Field(minLength: 1)
  String? path;

  /// A group of files under the label, each a path with placeholders as `path` has them.
  @Field(itemMinLength: 1, minItems: 1)
  List<String>? paths;

  /// A group: the chat variable of the run that holds the files, comma-separated workspace-relative paths (e.g. design-files). Empty or unset: the label with none yet.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9._-]*$')
  String? fromVariable;

  /// What the link says (a group: its heading); default: the file name.
  String? label;
}

class ProcessPostGateFollowUp {
  /// The process to continue in (its id under _ai/processes/).
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String process = '';

  /// The phase to continue at; default the process's first phase.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? phase;

  /// The step of that phase to continue at (with phase); default its first step.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? step;

  /// Shown with the option: what continuing there is for.
  String? description;

  /// The chat variables the follow-up relies on; their values are recorded with the switch (the run's chat variables stay as they are).
  @Field(pattern: r'^[A-Za-z0-9_.-]+$')
  List<String>? carry;

  /// The call context: name → text, resolved by the placeholder engine when the switch is made (file names, comments); the follow-up's prompts read each as ${origin.<name>}, and ${process-origin} names where it came from.
  Map<String, String>? context;
}

class ProcessPostGate {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String id = '';

  String? name;

  /// Markdown.
  String? description;

  /// What is to be done when it starts: the part of the prompt a process action (Next, Repeat, Gate passed, ...) adds for it.
  String? prompt;

  /// The named session it runs in (a <name>.session.json of the quest's history folder); inherited from its step and phase when unset. A name, or the name with the session it is based on, its lifetime and its profile (so a missing session is created from the definition).
  @OneOf([
    Shape.string(
      pattern:
          r'^([A-Za-z0-9]|\$\{(phase|step|substep)-iteration\})([A-Za-z0-9_-]|\$\{(phase|step|substep)-iteration\})*$',
    ),
    ProcessSessionSpec,
  ])
  Object? session;

  String? role;

  bool? repeatable;

  @Field(minimum: 1)
  int? maxIterations;

  /// May be left out: the PROCESS view offers Leave out at its start, and leaving it out is recorded in the process state with its reason. Not on a gate (the validator refuses it there).
  bool? optional;

  /// Runs only when this holds. Not on a gate (the validator refuses it there).
  @OneOf([ProcessVariableCondition, ProcessJudgeCondition])
  Object? when;

  @Field(minItems: 1)
  List<ProcessSubstep>? substeps;

  /// Todos done after the gate passed, before the next phase starts.
  List<ProcessPostGateTodo>? todos;

  /// Quest todos whose id starts with this prefix belong to the step too.
  String? todoPrefix;

  /// Done by the user, not by an agent (reviewing, answering, approving): runs no prompt — no prompt or session allowed — and Proceed asks the user to confirm it is done. Not on a gate, nor on a step with sub-steps (flag the sub-steps); the validator enforces both.
  bool? userAction;

  /// The processes that may start from here as a subprocess: a level on the quest's process stack that hands a result back. A closed list: nothing else starts from this position. A sub-step without lists of its own takes its step's.
  @OneOf([Shape.string(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$'), ProcessListEntry])
  List<Object>? subprocesses;

  /// The processes that may start from here as a branch: a level on the quest's process stack that hands nothing back. A closed list, like subprocesses.
  @OneOf([Shape.string(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$'), ProcessListEntry])
  List<Object>? branches;

  /// The documents this position puts in front of the user (a review step's): the PROCESS view shows each under its label — one file as a link, a group as its label with a link per file — and the process tools name them. A sub-step without its own takes its step's.
  List<ProcessPostGateDocument>? documents;

  /// Follow-up processes (vscimpb47): where the quest may continue when this level ends — another process (or this one) at a named phase and step, the first ones by default. Offered as an option of the decision at the end of the level (a step with follow-ups ends at a decision; the process's at the end of its last phase); the user picks it, the position switches there in the same run, its chat variables kept, and the switch is recorded (state `origins`, the Q&A journal). The validator checks that the process, phase and step exist.
  List<ProcessPostGateFollowUp>? followUps;
}

@DependentRequired('postGate', ['gate'])
@ListBound('steps', minItems: 1, unlessPresent: 'gate')
class ProcessPhase {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String id = '';

  String? name;

  /// Markdown.
  String? description;

  /// What is to be done when it starts: the part of the prompt a process action (Next, Repeat, Gate passed, ...) adds for it.
  String? prompt;

  /// The named session it runs in (a <name>.session.json of the quest's history folder); inherited from its step and phase when unset. A name, or the name with the session it is based on, its lifetime and its profile (so a missing session is created from the definition).
  @OneOf([
    Shape.string(
      pattern:
          r'^([A-Za-z0-9]|\$\{(phase|step|substep)-iteration\})([A-Za-z0-9_-]|\$\{(phase|step|substep)-iteration\})*$',
    ),
    ProcessSessionSpec,
  ])
  Object? session;

  bool? repeatable;

  @Field(minimum: 1)
  int? maxIterations;

  /// May be left out: the PROCESS view offers Leave out at its start, and leaving it out is recorded in the process state with its reason. Not on a gate (the validator refuses it there).
  bool? optional;

  /// Runs only when this holds. Not on a gate (the validator refuses it there).
  @OneOf([ProcessVariableCondition, ProcessJudgeCondition])
  Object? when;

  /// Follow-up processes (vscimpb47): where the quest may continue when this level ends — another process (or this one) at a named phase and step, the first ones by default. Offered as an option of the decision at the end of the level (a step with follow-ups ends at a decision; the process's at the end of its last phase); the user picks it, the position switches there in the same run, its chat variables kept, and the switch is recorded (state `origins`, the Q&A journal). The validator checks that the process, phase and step exist.
  List<ProcessPhaseFollowUp>? followUps;

  /// The phases that may follow this one: phase ids, or {phase | end: true, when, label}. The decision at its end offers each whose condition does not fail. Unset: the following phase (the end after the last); []: the process ends after it. The validator checks that every phase is reached and every path can end.
  @AnyOf([Shape.string(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$'), ProcessPhaseTransition])
  List<Object>? next;

  @Field(required: true)
  List<ProcessStep> steps = [];

  /// The quality gate that ends the phase. Optional: a phase without one ends after its last step (one step in one phase without a gate is a single-prompt process).
  ProcessStep? gate;

  /// Optional step after the gate passed; only with a gate (the validator refuses it without one).
  ProcessPostGate? postGate;
}

/// A process: phases of steps (some grouping sub-steps), each phase ending with an optional quality-gate step and, after a gate, optionally a post-gate step whose todos are done before the next phase starts. Lives at _ai/processes/<id>/<id>.process.yaml beside <id>.md, the process description. Checked by validateProcessDefinition (src/utils/processDefinition.ts), which also enforces what a schema cannot: ids unique within their scope, maxIterations only with repeatable, onFail only on a gate and naming a step of its phase, a process listed at most once in a step's subprocesses / branches.
@StoredIn('processes/{process}/{process}.process.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom-ai.dev/schemas/process.schema.json', version: '1')
class ProcessDefinition {
  /// The process id; also its folder and file name.
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String id = '';

  /// Display name.
  String? name;

  /// What the process is for: who may pick it. todo-execution, queued-prompt-execution, chat-prompt-execution, issue-acceptance and the standard runs' categories (release-master, quest-master, quest-keeper, planning) run work they are handed; user-process is worked through by the user; other is the rest. Unset: [other]. A category's default process is the process whose id is the category's name. x-<name> is free for experiments.
  @Field(minItems: 1, unique: true)
  @AnyOf([
    Shape.string(
      values: [
        'todo-execution',
        'queued-prompt-execution',
        'chat-prompt-execution',
        'issue-acceptance',
        'release-master',
        'quest-master',
        'quest-keeper',
        'planning',
        'user-process',
        'other',
      ],
    ),
    Shape.string(pattern: r'^x-[a-z0-9][a-z0-9-]*$'),
  ])
  List<Object>? categories;

  /// The author's group within a category: the second level of the process pickers. Free text; optional.
  @Field(minLength: 1)
  String? group;

  /// What a queued process works on (beside `inputs`, the named inputs of a subprocess). Unset: {kind: prompt}, the user's text. The kind is the process type: a todo-execution process takes release-todo (one release phase todo of a release), group or todo; the prompt categories and the standard runs' categories take prompt; issue-acceptance takes issue. The todo it names is the todo the process runs on; that todo's `processes` entry holds the process's position and variables.
  ProcessWorkInput? input;

  /// Only on a todo-execution process: the revisioning mode(s) it works in — main, or the release branch strictly or freely.
  @Field(key: 'revisioning_mode')
  @OneOf([
    Shape.string(values: ['main', 'releasebranch-strict', 'releasebranch-free']),
    Shape.listOf(Shape.string(values: ['main', 'releasebranch-strict', 'releasebranch-free']), minItems: 1, unique: true),
  ])
  Object? revisioningMode;

  /// The built-in mechanisms' switches the process sets while one of its items runs in a run (applied at run level, restored when the process ends). Only the known switches and values (src/utils/processSettings.ts); the revisioning mode is no setting (it is the declaration revisioning_mode), and branch creation and the phase hold have no switch.
  ProcessDefinitionSettings? settings;

  /// Per process type (release for a release-todo process, group, todo, prompt), the aspect choices its prompts get, in the level format: a choice, a list of choices (replacing), a list with "+" on every entry (adding), or remove. Aspect and choice names are checked against the aspect store; an aspect the extension sets is refused.
  ProcessDefinitionGuidelines? guidelines;

  /// One line; the full description is the process's .md file.
  String? summary;

  /// The session every prompt of the process runs in unless a phase, step or sub-step names its own (the innermost applies). E.g. {name: tomspecs, mode: per-prompt, profile: opus-5-5-agent-sdk-mm}: every Proceed prompt starts fresh, without iteration placeholders in session names.
  @OneOf([
    Shape.string(
      pattern:
          r'^([A-Za-z0-9]|\$\{(phase|step|substep)-iteration\})([A-Za-z0-9_-]|\$\{(phase|step|substep)-iteration\})*$',
    ),
    ProcessSessionSpec,
  ])
  Object? session;

  /// What the process takes when a step starts it (subprocesses: / branches:). Its prompts see each as ${input.<name>}.
  List<ProcessDefinitionInput>? inputs;

  /// What it hands back to the step that started it as a subprocess, as ${sub.<process>.<name>}: set with tomAi_setProcessState {outputs}, or the default value.
  List<ProcessDefinitionOutput>? outputs;

  /// The custom chat variables a run of this process keeps as its run parameters (e.g. `design`, `design-mode`). The PROCESS view's Reset Process (and tomAi_resetProcess with mode `process`) clears these and puts the run back to the process's first position.
  @Field(pattern: r'^[A-Za-z0-9_.-]+$', unique: true)
  List<String>? runParameters;

  /// Follow-up processes (vscimpb47): where the quest may continue when this level ends — another process (or this one) at a named phase and step, the first ones by default. Offered as an option of the decision at the end of the level (a step with follow-ups ends at a decision; the process's at the end of its last phase); the user picks it, the position switches there in the same run, its chat variables kept, and the switch is recorded (state `origins`, the Q&A journal). The validator checks that the process, phase and step exist.
  List<ProcessDefinitionFollowUp>? followUps;

  @Field(required: true, minItems: 1)
  List<ProcessPhase> phases = [];
}

class FlowFacetStatus {
  /// The status as a `processes` entry's `status` writes it.
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String id = '';

  /// The status as the panel shows it.
  @Field(required: true)
  String label = '';

  /// An end status: the process is over once it reaches it, and `endMapping` sets the core status.
  @Field(defaultValue: false)
  bool? end;
}

class FlowFacetTransition {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String from = '';

  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String to = '';

  /// Who may make it: an agent, the user, or a tool (a writer that moves it by itself).
  @Field(required: true, values: ['agent', 'user', 'tool'], minItems: 1, unique: true)
  List<String> by = [];

  /// A reopen: the transition leaves an end status, and the todo's core status goes back to `in-progress`. Only a transition marked so may leave an end status.
  @Field(defaultValue: false)
  bool? reopen;
}

/// A process's flow facet, `_ai/processes/<id>/<id>.flow.yaml`: the statuses a process's state takes in a todo's `processes` entry, the transitions between them and who may make each, and what each end status makes of the todo's core status. A process with a facet and no prompts is a state-only process (e.g. `negotiation`, `tracking`, `pull-request`, `issue`). The extension bundles this schema; `_ai/schemas/validate_todo_corpus.py` reads the facets to check the `processes` entries of the todos.
@StoredIn('processes/{process}/{process}.flow.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity(
  'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/flow-facet/1.0/flow-facet.schema.json',
  version: '1',
)
class FlowFacet {
  @Field(key: r'$schema')
  String? schema;

  /// The process id: the folder `_ai/processes/<id>/` the facet lies in.
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String id = '';

  /// The statuses, in display order.
  @Field(required: true, minItems: 1)
  List<FlowFacetStatus> statuses = [];

  /// The status a new `processes` entry starts in; one of `statuses`.
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String start = '';

  /// The moves allowed, each from a status to a status, with who may make it. A transition out of an end status must be marked `reopen: true` (an issue reopened).
  @Field(required: true)
  List<FlowFacetTransition> transitions = [];

  /// Each end status to the core status it sets when the process reaches it, e.g. `agreed: completed`, `refused: failed`.
  @Field(
    required: true,
    values: ['not-started', 'in-progress', 'blocked', 'decision-needed', 'failed', 'completed', 'cancelled'],
  )
  Map<String, String> endMapping = {};

  /// How many moves a `processes` entry's `history` keeps, newest last.
  @Field(minimum: 1, defaultValue: 10)
  int? historyLimit;
}

/// A condition the extension decides from a chat variable: `{var, equals | notEquals | in | set}`.
@OnePresent(['equals', 'notEquals', 'inValues', 'set'])
class ProcessVariableCondition {
  /// A chat variable: `spec-mode`, `custom.spec-mode`, `input.folder`.
  @Field(key: 'var', required: true, pattern: r'^[A-Za-z0-9_.-]+$')
  String variable = '';

  String? equals;

  String? notEquals;

  @Field(key: 'in', minItems: 1)
  List<String>? inValues;

  /// true: runs when the variable has a value; false: when it has none.
  bool? set;
}

/// A condition the agent judges at Proceed: `{judge: text}`.
class ProcessJudgeCondition {
  /// The condition, as text the agent judges at Proceed.
  @Field(required: true, pattern: r'\S')
  String judge = '';
}

/// What a queued process works on: its input's kind and the template the first prompt receives it through.
class ProcessWorkInput {
  @Field(required: true, values: ['prompt', 'todo', 'group', 'release-todo', 'issue'])
  String kind = '';

  /// The input template the first prompt receives the input through (a template id).
  @Field(minLength: 1)
  String? template;
}

/// A named session spelled out: its name, the session it is based on, its lifetime and its profile.
class ProcessSessionSpec {
  /// A session name: letters, digits, "_" and "-"; ${phase-iteration}, ${step-iteration} and ${substep-iteration} are filled in, so every iteration gets its own session.
  @Field(
    required: true,
    pattern:
        r'^([A-Za-z0-9]|\$\{(phase|step|substep)-iteration\})([A-Za-z0-9_-]|\$\{(phase|step|substep)-iteration\})*$',
  )
  String name = '';

  /// A session name: letters, digits, "_" and "-"; ${phase-iteration}, ${step-iteration} and ${substep-iteration} are filled in, so every iteration gets its own session.
  @Field(
    pattern:
        r'^([A-Za-z0-9]|\$\{(phase|step|substep)-iteration\})([A-Za-z0-9_-]|\$\{(phase|step|substep)-iteration\})*$',
  )
  String? basedOn;

  /// The session's lifetime: continue (default), per-prompt (every prompt starts again, from the base or fresh), per-iteration (one conversation per queue iteration). fork-from-base is the old name of per-prompt.
  @Field(values: ['continue', 'per-prompt', 'per-iteration', 'fork-from-base'])
  String? mode;

  /// The Anthropic profile a missing session is created with (its prompts run with it unless the queue item names its own).
  @Field(minLength: 1)
  String? profile;
}

/// A process a position may start, with why and the inputs it fills.
class ProcessListEntry {
  @Field(required: true, pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String process = '';

  /// Why or when to start it (shown where it is offered).
  String? description;

  /// The process's declared inputs filled from this position: input name → a text the placeholder engine resolves when the level starts (the step's chat and process variables, ${sub.<process>.<name>}).
  Map<String, String>? inputs;
}

/// Where a phase goes next: a phase or the end, with its label and condition.
class ProcessPhaseTransition {
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? phase;

  @Field(constValue: true)
  bool? end;

  String? label;

  /// When a phase or step runs. The key says who decides: `{var, equals | notEquals | in | set}` is decided by the extension from the chat variables (a custom one by its name, `custom.<name>`, the built-ins, `input.<name>` of a nested level) — a forward move passes a phase or step whose test fails by and records it; a variable that is not set decides nothing except `set`, and the agent judges it. `{judge: text}` is judged by the agent at Proceed, which leaves the phase or step out with tomAi_setProcessState {leaveOut: why} when it does not hold.
  @OneOf([ProcessVariableCondition, ProcessJudgeCondition])
  Object? when;
}
