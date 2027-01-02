/// The migrator of a workspace's `_ai` and workspace files (`tommigrator`): reads the workspace's format stamp, finds
/// the format major its files are in and rewrites them in the latest major of the Tom AI Object Models.
library;

export 'src/format_stamp.dart';
export 'src/migration.dart';
export 'src/tommigrator_tool.dart';
