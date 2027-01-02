package tom_som_runtime;

import java.util.Collections;
import java.util.HashMap;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * The embedded members of a document's model, bound to the document ({@link
 * SpecDocument#setEmbeddedBinding}) so that every write of one goes through
 * the canonical writing (SOM §11.3 rule 7) — a port of the Dart {@code
 * SpecEmbeddedBinding}:
 *
 * <pre>{@code doc.setEmbeddedBinding(new SpecEmbeddedBinding(model, schemas));}</pre>
 *
 * With a binding, {@link SpecDocument#setContent} reads a non-empty value
 * written at an embedded member as YAML, checks it against the member's schema
 * and stores it canonically ({@link #canonical}); a value that does not read
 * or does not pass is refused with a {@link SpecEmbeddedException} and nothing
 * is written. {@link SpecDocument#fromYaml(String, SomMetaTree)} binds a
 * document whose tree has an embedded member ({@link #ofTree}).
 */
public final class SpecEmbeddedBinding {
  /** The model whose members are bound; {@code null} for a binding of a tree. */
  public final SpecModel model;

  /** The metadata tree whose members are bound; {@code null} for a binding of a model. */
  public final SomMetaTree tree;

  /** Finds the members' JSON Schemas. */
  public final SpecSchemaResolver schemas;

  private final Map<String, SpecEmbeddedContent> defs = new HashMap<>();

  /** Binds {@code model}'s embedded members; {@code schemas} {@code null} is the bundled copies. */
  public SpecEmbeddedBinding(SpecModel model, SpecSchemaResolver schemas) {
    this(model, null, schemas);
  }

  /** Binds {@code model}'s embedded members, their schemas found among the bundled copies. */
  public SpecEmbeddedBinding(SpecModel model) {
    this(model, null, null);
  }

  private SpecEmbeddedBinding(SpecModel model, SomMetaTree tree, SpecSchemaResolver schemas) {
    this.model = model;
    this.tree = tree;
    this.schemas = schemas != null ? schemas : new SpecSchemaResolver();
  }

  /**
   * Binds the embedded members of the root {@code tree} describes — what a
   * typed facade holds; {@code schemas} {@code null} is the bundled copies.
   */
  public static SpecEmbeddedBinding ofTree(SomMetaTree tree, SpecSchemaResolver schemas) {
    return new SpecEmbeddedBinding(null, tree, schemas);
  }

  /** {@link #ofTree(SomMetaTree, SpecSchemaResolver)} with the bundled copies. */
  public static SpecEmbeddedBinding ofTree(SomMetaTree tree) {
    return ofTree(tree, null);
  }

  /** Whether {@code tree} holds an embedded member anywhere. */
  public static boolean treeHasEmbedded(SomMetaTree tree) {
    return hasEmbedded(tree.root, Collections.newSetFromMap(new IdentityHashMap<>()));
  }

  private static boolean hasEmbedded(SomMetaNode n, Set<SomMetaNode> seen) {
    if (!seen.add(n)) {
      return false;
    }
    if (n.contentType != null && n.contentType.isEmbedded()) {
      return true;
    }
    for (SomMetaNode c : n.children) {
      if (!c.recursive && hasEmbedded(c, seen)) {
        return true;
      }
    }
    return n.elementNode != null && hasEmbedded(n.elementNode, seen);
  }

  /** The definition of the embedded member at {@code path}; {@code null} for any other path. */
  public SpecEmbeddedContent contentAt(String path) {
    if (defs.containsKey(path)) {
      return defs.get(path);
    }
    SpecEmbeddedContent def;
    if (model != null) {
      def = SpecEmbedded.specEmbeddedContentAt(model, path);
    } else {
      SomMetaNode node = tree.byPath(path);
      def =
          node == null || !SomMetaKind.CONTENT.equals(node.kind)
              ? null
              : SpecEmbeddedContent.ofMeta(node.contentType);
    }
    defs.put(path, def);
    return def;
  }

  /**
   * The section id the entries of the member at {@code path} are addressed
   * under ({@link SpecEmbedded#specEmbeddedSectionId}).
   */
  public String sectionIdAt(SpecDocument doc, String path) {
    if (model != null) {
      return SpecEmbedded.specEmbeddedSectionId(model, doc, path);
    }
    int slash = path.lastIndexOf('/');
    if (slash <= 0) {
      return path;
    }
    String owner = path.substring(0, slash);
    String stored = doc.itemSectionId(owner);
    if (stored != null) {
      return stored;
    }
    SomMetaNode node = tree.byPath(owner);
    if (node != null && node.sectionId != null) {
      return node.sectionId;
    }
    if (node != null && node.classSectionId != null) {
      return node.classSectionId;
    }
    return owner.substring(owner.lastIndexOf('/') + 1);
  }

  /**
   * The canonical text of {@code text} written at the embedded member {@code
   * path} of {@code doc}, checked as {@link SpecEmbedded#setEmbedded} checks a
   * value; {@code text} itself when {@code path} is no embedded member.
   *
   * @throws SpecEmbeddedException {@code embeddedParse} when {@code text} is
   *     not YAML (rendition text, a parse error) or a review mark in it stands
   *     outside a text value (the canonical writing would not keep it as
   *     written); {@code embeddedSchema}, {@code embeddedDuplicateKey} or
   *     {@code embeddedSchemaNotFound} when the value does not pass
   */
  public String canonical(SpecDocument doc, String path, String text) {
    SpecEmbeddedContent def = contentAt(path);
    if (def == null) {
      return text;
    }
    SpecEmbeddedParse parsed = SpecEmbedded.readOrThrow(path, text);
    List<SpecEmbeddedFinding> refusing =
        SpecEmbedded.refusing(
            SpecEmbeddedCheck.checkValue(
                parsed.value, def, schemas, sectionIdAt(doc, path), parsed::lineOf));
    if (!refusing.isEmpty()) {
      throw new SpecEmbeddedException(
          refusing.get(0).code, path, refusing.get(0).message, refusing);
    }
    String out =
        SpecEmbedded.writeEmbeddedYaml(parsed.value, SpecEmbedded.embeddedSchemaView(def, schemas));
    if (!SpecEmbedded.sameMarks(text, out)) {
      throw new SpecEmbeddedException(
          DocSpecsViolation.RULE_EMBEDDED_PARSE,
          path,
          "a review mark stands outside a text value of the YAML; the value cannot be written"
              + " canonically");
    }
    return out;
  }
}
