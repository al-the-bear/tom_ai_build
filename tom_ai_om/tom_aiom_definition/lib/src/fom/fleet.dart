import 'package:tom_om_generator_base/annotations.dart';

/// How a bash command is started on a host.
enum FleetShell {
  /// Plain bash (macOS, Linux).
  bash,

  /// Wrapped in Git Bash (Windows).
  gitbash,
}

/// The fleet setup of a Tom root: the machines the root is cloned on, how
/// each is reached, which one drives the fleet runs and which build the
/// binaries. Every tom_* skill reads it (the host it runs on is found by its
/// hostname patterns); a root without it stops with a pointer to
/// /tom_setup_workspace, which writes it. It belongs to the user's own setup
/// and is never part of the workspace template. A key the definition does not
/// name is allowed: the readers pass it over.
@StoredIn('.tom/fleet.yaml', base: PathBase.tomRoot)
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/yaml/fleet/fleet.schema.json', version: '1')
@Open()
class FleetFile {
  /// Format version of this file: 1 today.
  @Field(required: true, minimum: 1)
  int version = 1;

  /// The id of the host fleet runs (tom_full_reconcile*,
  /// tom_create_all_binaries) are driven from; it holds an SSH key to every
  /// other host. The skills name it in their messages and the run report
  /// names the host that drove; nothing stops a run started elsewhere, so
  /// 'one driver at a time' is a rule the user keeps.
  @Field(required: true, pattern: r'^[a-z0-9][a-z0-9_-]*$')
  @RefersTo(FleetHost)
  String driver = '';

  /// The machines, in the order fleet runs walk them. One host is enough: a
  /// workspace on one machine lists only that one.
  @Field(required: true, minItems: 1)
  List<FleetHost> hosts = [];

  /// Extended regular expressions (grep -E, case-insensitive) of further
  /// names private to this fleet - a provider's host name, a machine outside
  /// the fleet - that tom_release refuses in a published file, besides what it
  /// derives from the hosts (ids, hostnames, SSH users and their networks,
  /// roots, home folder paths).
  @Field(key: 'private_names', itemMinLength: 1)
  List<String>? privateNames;
}

/// One machine of the fleet.
@Open()
class FleetHost {
  /// A host id: lower case letters, digits, '-' and '_'. repos.yaml's
  /// `hosts:` lists name these ids.
  @Field(required: true, pattern: r'^[a-z0-9][a-z0-9_-]*$')
  String id = '';

  /// Shell glob patterns (case-insensitive) the host's `hostname -s`
  /// matches, e.g. `*macbook*` or `buildbox*`. The first host with a matching
  /// pattern is the machine a skill runs on; a `.tom/machine_id` file
  /// overrides it.
  @Field(required: true, minItems: 1, itemMinLength: 1)
  List<String> hostnames = [];

  /// A complete `user@address` destination, reachable from the driver (an
  /// address on a VPN, not an ~/.ssh/config alias, so it is the same from
  /// every host). Absent on a host that is never reached over SSH (a
  /// single-machine workspace).
  @Field(pattern: r'^[^@\s]+@[^@\s]+$')
  String? ssh;

  /// The Tom root as that host's shell sees it (Git Bash form `/c/...` on
  /// Windows).
  @Field(required: true, minLength: 1)
  String root = '';

  /// How a bash command is started there: `bash` (macOS, Linux) or `gitbash`
  /// (Windows: wrapped in Git Bash). Default `bash`.
  @Field(defaultValue: FleetShell.bash)
  FleetShell? shell;

  /// Whether the host carries the `_ai` clone and takes part in the AI
  /// reconcile. Default false.
  @Field(defaultValue: false)
  bool? ai;

  /// Whether the host is the preferred binaries builder of its platform.
  /// Default false.
  @Field(defaultValue: false)
  bool? build;

  /// The binaries platform the host builds (a folder of tom_binaries/tom); a
  /// host without one never builds.
  @Field(values: ['darwin-arm64', 'darwin-x64', 'linux-x64', 'linux-arm64', 'win32-x64'])
  String? platform;
}
