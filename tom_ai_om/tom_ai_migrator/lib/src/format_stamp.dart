/// The format stamp of a workspace: `_ai/format-version.yaml`, the format major every `_ai` and workspace file of the
/// workspace is in and the date it was reached. The Tom AI extension writes it when its migrations bring the files to a
/// version (`aiFormatVersion.ts`); the migrator reads it the same way and writes it after each of its steps.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// The stamp's file name in the `_ai` folder.
const String formatStampFile = 'format-version.yaml';

/// A workspace's format stamp.
class FormatStamp {
  /// Creates a stamp.
  const FormatStamp(this.version, this.date);

  /// The format major the files are in.
  final int version;

  /// The date (`YYYY-MM-DD`) the files reached [version].
  final String date;

  @override
  bool operator ==(Object other) => other is FormatStamp && other.version == version && other.date == date;

  @override
  int get hashCode => Object.hash(version, date);

  @override
  String toString() => 'format $version ($date)';
}

/// What reading a stamp found.
sealed class StampRead {
  const StampRead(this.file);

  /// The stamp file looked at.
  final String file;
}

/// A stamp with a version.
final class StampFound extends StampRead {
  /// The found stamp.
  const StampFound(super.file, this.stamp);

  /// The stamp.
  final FormatStamp stamp;
}

/// No stamp file: the extension's format migration never ran for these files.
final class StampMissing extends StampRead {
  /// The file was not there.
  const StampMissing(super.file);
}

/// A stamp file without a readable version (a whole number of at least 1).
final class StampUnreadable extends StampRead {
  /// The file holds no version.
  const StampUnreadable(super.file, this.reason);

  /// Why it does not read.
  final String reason;
}

/// Reads the stamp of the `_ai` folder [aiDir], as the extension does: `version` a whole number of at least 1,
/// `date` a string (anything else kept as its text).
StampRead readFormatStamp(String aiDir) {
  final file = p.join(aiDir, formatStampFile);
  final f = File(file);
  if (!f.existsSync()) return StampMissing(file);
  final Object? doc;
  try {
    doc = loadYaml(f.readAsStringSync());
  } on YamlException catch (e) {
    return StampUnreadable(file, 'not YAML: ${e.message}');
  }
  final version = doc is Map ? doc['version'] : null;
  final number = version is int ? version : int.tryParse('${version ?? ''}');
  if (number == null || number < 1) return StampUnreadable(file, 'no version (a whole number of at least 1)');
  final date = doc is Map ? doc['date'] : null;
  return StampFound(file, FormatStamp(number, date == null ? '' : '$date'));
}

/// The stamp's text, byte for byte as the extension writes it (`aiFormatStampText`), so either may write it last.
String formatStampText(FormatStamp stamp) =>
    '# The format version of the _ai files, written by npm run migrate:ai-formats\n'
    '# (tom_vscode_extension/src/utils/aiFormatVersion.ts). Do not edit by hand.\n'
    'version: ${stamp.version}\n'
    "date: ${RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(stamp.date) ? stamp.date : "'${stamp.date}'"}\n";

/// Writes [stamp] into the `_ai` folder [aiDir].
void writeFormatStamp(String aiDir, FormatStamp stamp) =>
    File(p.join(aiDir, formatStampFile)).writeAsStringSync(formatStampText(stamp));

/// [now]'s local date, `YYYY-MM-DD`.
String localDate(DateTime now) =>
    '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
