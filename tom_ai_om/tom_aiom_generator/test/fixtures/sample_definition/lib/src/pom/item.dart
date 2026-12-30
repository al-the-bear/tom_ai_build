import 'package:tom_om_generator_base/annotations.dart';

/// The kinds of an item.
enum ItemKind {
  /// An issue.
  issue,

  /// A mail.
  mail,

  /// A note.
  note,
}

/// A reference by path.
class PathRef {
  /// The path.
  @Field(required: true)
  String path = '';
}

/// A reference by URL.
class UrlRef {
  /// The URL.
  @Field(required: true)
  String url = '';
}

/// A pointer entry: an item kept in another file.
class ItemPointer {
  /// The item's id.
  @Field(required: true)
  String id = '';

  /// Where the item is.
  @Field(required: true)
  String ref = '';
}

/// Another name of an item, in one of two forms.
class ItemAlias {
  /// The name: an item id or an issue id.
  @Field(required: true)
  @AnyOf([Shape.string(pattern: r'^[a-z]+$'), Shape.string(pattern: r'^[A-Z]+-[a-z]+$')])
  String name = '';
}

/// An item: every construct of the vocabulary the emitters type.
@StoredIn('quests/{quest}/items.{quest}.yaml', name: 'own')
@StoredIn('quests/{quest}/items-archived.{quest}.yaml', name: 'archived')
@WriteDiscipline(WriteMode.documentEdit)
@Targets([LanguageTarget.dart, LanguageTarget.typescript, LanguageTarget.schema])
@When.contains(
  'kinds',
  'issue',
  then: [Require.pattern('id', r'^[A-Z]+-[a-z]+$')],
  otherwise: [Require.pattern('id', r'^[a-z][a-z0-9_-]*$')],
)
@When.contains('kinds', ItemKind.mail, then: [Require.present('mailTo')])
@When.equals('state', 'closed', then: [Require.present('closedOn')], otherwise: [Require.absent('closedOn')])
@When.equals(
  'state',
  'linked',
  then: [
    Require.oneOf('link', [PathRef, UrlRef]),
  ],
)
@When.present('ref', refuse: true)
class Item {
  /// The id.
  @Field(required: true)
  String id = '';

  /// Its kinds.
  List<ItemKind>? kinds;

  /// Its state.
  String? state;

  /// When it was closed.
  @Field(key: 'closed_on')
  String? closedOn;

  /// Whom a mail goes to.
  @Field(key: 'mail_to')
  String? mailTo;

  /// What a linked item links to.
  Object? link;

  /// A pointer entry's reference; never on a full item.
  String? ref;

  /// The day of the month: a number or the last day.
  @OneOf([Shape.integer(minimum: 1, maximum: 31), Shape.constant('last')])
  Object? day;

  /// What it refers to: a path or a URL.
  @OneOf([PathRef, UrlRef])
  Object? reference;

  /// The kinds it sets: one, or a list.
  @AnyOf([ItemKind, Shape.listOf(ItemKind)])
  Object? sets;

  /// A free body: an object or a string.
  @UnionOf([JsonType.object, JsonType.string])
  Object? body;

  /// The choice per aspect: a choice, or a list of added choices.
  @Field(keyPattern: r'^[a-z][a-z_]*$')
  @OneOf([Shape.string(pattern: r'^[^+]'), Shape.listOf(Shape.string(pattern: r'^\+'))])
  Map<String, Object>? guidelines;

  /// Variables by name: strings, numbers or booleans.
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? values;

  /// Counts by name.
  Map<String, int>? counts;

  /// Places by name.
  Map<String, PathRef>? places;

  /// Notes, in Markdown.
  @Field(mediaType: 'text/markdown')
  String? notes;

  /// The answer a settled item has.
  @Field(constValue: 'yes')
  String? settled;
}

/// A list of items: an entry with `ref` is a pointer, any other a full item.
@StoredIn('quests/{quest}/item_lists.{quest}.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@Targets([LanguageTarget.dart, LanguageTarget.typescript, LanguageTarget.schema])
class ItemList {
  /// The entries.
  @When.present('ref', thenIs: ItemPointer, elseIs: Item)
  List<Object> items = [];

  /// The entries by name, references as paths or URLs.
  @OneOf([PathRef, UrlRef])
  List<Object>? links;

  /// Other names of the entries.
  List<ItemAlias>? aliases;
}
