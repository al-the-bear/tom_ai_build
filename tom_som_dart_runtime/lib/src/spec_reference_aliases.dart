/// The other names a reference may give an entry (`tom_specs_model_rules.md`
/// §6.2, rule 8): a reference to a `<X>.@sectionId` registry resolves to an
/// entry named by its section id, by the number its headline starts with
/// (`UC-01` for the entry headed `UC-01 — Create a tenant`), or by its whole
/// headline (`Platform administrator`), when exactly one entry of the
/// field's registries carries that name.
library;

/// The number an entry's headline starts with — letters, a hyphen and digits,
/// then a space or the end (`FR-74 — Item sharing` → `FR-74`) — or null.
String? specHeadlineNumber(String headline) =>
    _headlineNumber.firstMatch(headline)?.group(1);

final _headlineNumber = RegExp(r'^\s*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?=\s|$)');

/// The aliases of the entries [headlines] (entry id → its headline): each
/// headline number and each whole headline (trimmed) that exactly one entry
/// carries, mapped to that entry's id. A name that is itself an entry's id,
/// or that two entries carry, names no entry by alias.
Map<String, String> specReferenceAliases(Map<String, String> headlines) {
  final owners = <String, Set<String>>{};
  for (final MapEntry(key: id, value: headline) in headlines.entries) {
    final text = headline.trim();
    if (text.isEmpty) continue;
    (owners[text] ??= {}).add(id);
    final number = specHeadlineNumber(text);
    if (number != null && number != text) (owners[number] ??= {}).add(id);
  }
  return {
    for (final MapEntry(key: name, value: ids) in owners.entries)
      if (ids.length == 1 && !headlines.containsKey(name)) name: ids.single,
  };
}
