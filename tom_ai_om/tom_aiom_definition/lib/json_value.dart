/// Any JSON value: a field of this type takes whatever the file holds there
/// (the schema's `{}`). The generator's rules declare it opaque, so it is
/// never expanded; it lives outside `lib/src/` and is no concept.
library;

/// Any JSON value (an opaque field type of the definition).
class JsonValue {}
