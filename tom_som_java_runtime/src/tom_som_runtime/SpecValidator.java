package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;

/**
 * Validates a concrete {@link SpecDocument}'s values against a {@link SpecModel}
 * via the {@link SpecReflection} resolver — a faithful port of
 * {@code spec_validator.dart} / {@code spec_validator.py}.
 *
 * <p>The check is over the values a document <i>holds</i>: every set path must
 * resolve to a node of a compatible kind, every form sub-key must name a real
 * form field, and every populated list must meet its {@code @Min} item count.
 */
public final class SpecValidator {
  private SpecValidator() {}

  /**
   * The link checks of one document ({@code tom_specs_model_rules.md} §9.7):
   * derived values, summaries, the two ends of a link, the link rows a text
   * names and the {@code @SameAs} copies; see {@link SpecLinkValidator}. The
   * findings sorted by path, then by code (declaration order), then by message.
   */
  public static List<SpecValidationError> validateLinks(SpecModel model, SpecDocument doc) {
    return SpecLinkValidator.validateLinks(model, doc);
  }

  private static SpecValidationError dangling(String path) {
    return new SpecValidationError(
        path, SpecValidationCode.DANGLING_PATH, "path does not resolve to any model node");
  }

  /**
   * Validates {@code doc} against {@code model}. Returns an empty list when the
   * document is valid; otherwise one error per problem, in a stable order: the
   * ten phases of SOM §9 (content paths, forms, lists, {@code @OneOf} cases,
   * references, stated counts, derived values, generation units, then the link
   * checks of {@link #validateLinks} as phases 9 and 10), the section ids
   * named in prose (phase 12), the shape of a use case (phase 13), then the
   * review-annotation findings — with the embedded members (phase 11) checked
   * against the bundled schema copies ({@link #validateDocument(SpecModel,
   * SpecDocument, SpecSchemaResolver)}).
   */
  public static List<SpecValidationError> validateDocument(SpecModel model, SpecDocument doc) {
    return validateDocument(model, doc, null);
  }

  /**
   * Validates {@code doc} against {@code model}. Returns an empty list when the
   * document is valid; otherwise one error per problem, in a stable order: the
   * ten phases of SOM §9 (content paths, forms, lists, {@code @OneOf} cases,
   * references, stated counts, derived values, generation units, then the link
   * checks of {@link #validateLinks} as phases 9 and 10), the embedded members
   * as phase 11, the section ids named in prose (phase 12), the shape of a use
   * case (phase 13), the review-annotation findings, then the heading change
   * ids ({@code changesMalformed}). A document whose
   * findings are all warnings ({@link SpecValidationError#isWarning}) is valid.
   *
   * <p>{@code schemas} finds the JSON Schemas of embedded members (SOM §11.3
   * rule 7); {@code null}: the copies bundled with the runtime, a workspace's
   * override folders given through its own resolver.
   */
  public static List<SpecValidationError> validateDocument(
      SpecModel model, SpecDocument stored, SpecSchemaResolver schemas) {
    // A document holding release change marks (SOM §11.9.3) is checked as the
    // release has it so far (its release view, the marks read accepted); the
    // embedded members, the review annotations and the heading change ids
    // stay on the document as stored.
    SpecDocument doc =
        holdsReleaseChangeMarks(stored)
            ? SpecChangeWriter.releaseView(stored, model, schemas)
            : stored;
    SpecReflection refl = new SpecReflection(model);
    List<SpecValidationError> errors = new ArrayList<>();

    // 1. Content/scalar/enum leaves.
    for (String path : new TreeSet<>(doc.contentPaths())) {
      SpecResolution res = refl.resolve(path);
      if (res == null) {
        errors.add(dangling(path));
        continue;
      }
      // A form node is the one non-leaf that legitimately carries content: it is
      // the form's preamble, the free text before the first field line (SOM
      // §11.4 rule 7), in the same slot a plain section's body uses.
      // A wrapper section (TextSection, ...) is the other: its class is not
      // exported, so it resolves to no class and its text is stored at its
      // own path, the way the YAML codec writes it.
      boolean isWrapperSection = res.kind == SpecNodeKind.SECTION && res.targetClass == null;
      if (!res.isValueLeaf() && res.kind != SpecNodeKind.FORM && !isWrapperSection) {
        errors.add(
            new SpecValidationError(
                path,
                SpecValidationCode.KIND_MISMATCH,
                "expected a value leaf but path resolves to " + res.kind.value));
        continue;
      }
      if (res.kind == SpecNodeKind.SCALAR) {
        String type = res.field != null ? res.field.type : null;
        String value = doc.content(path);
        if (!SpecTypedValues.somTypedTextReadable(type, value)) {
          errors.add(
              new SpecValidationError(
                  path,
                  SpecValidationCode.VALUE_TYPE_MISMATCH,
                  "holds \"" + value + "\", which is not readable as "
                      + SpecTypedValues.somScalarBase(type)));
        }
      }
    }

    // 2. Form sections.
    for (String path : new TreeSet<>(doc.formPaths())) {
      SpecResolution res = refl.resolve(path);
      if (res == null) {
        errors.add(dangling(path));
        continue;
      }
      if (res.kind != SpecNodeKind.FORM || res.field == null) {
        errors.add(
            new SpecValidationError(
                path,
                SpecValidationCode.KIND_MISMATCH,
                "expected a form section but path resolves to " + res.kind.value));
        continue;
      }
      Map<String, FormFieldSpec> declared = new HashMap<>();
      for (FormFieldSpec ff : res.field.formFields) {
        declared.put(ff.name, ff);
      }
      for (String name : new TreeSet<>(doc.formFieldNames(path))) {
        FormFieldSpec spec = declared.get(name);
        if (spec == null) {
          errors.add(
              new SpecValidationError(
                  path,
                  SpecValidationCode.UNKNOWN_FORM_FIELD,
                  "form field \"" + name + "\" is not declared on " + res.field.name));
          continue;
        }
        if (spec.enumValues.isEmpty()) {
          String text = typedValue(doc.formField(path, name), spec);
          // A stated count (countOf) is checked by countMismatch, a product or
          // rank (productOf, rankOf) by derivedValueMismatch; both already
          // report text that is no number, and one finding is enough.
          if (spec.countOf.isEmpty()
              && spec.productOf.isEmpty()
              && spec.rankOf == null
              && !SpecTypedValues.somTypedTextReadable(spec.type, text)) {
            errors.add(
                new SpecValidationError(
                    path,
                    SpecValidationCode.VALUE_TYPE_MISMATCH,
                    "form field \"" + name + "\" holds \"" + text
                        + "\", which is not readable as "
                        + SpecTypedValues.somScalarBase(spec.type)));
          }
          continue;
        }
        String value = typedValue(doc.formField(path, name), spec);
        // Absence is not a bad value.
        if (value == null || value.isEmpty()) {
          continue;
        }
        if (!spec.enumValues.contains(value)) {
          errors.add(
              new SpecValidationError(
                  path,
                  SpecValidationCode.ENUM_VALUE_UNKNOWN,
                  "form field \""
                      + name
                      + "\" holds \""
                      + value
                      + "\", which "
                      + spec.type
                      + " does not declare ("
                      + String.join(", ", spec.enumValues)
                      + ")"));
        }
      }
      // A form the document holds must fill its required fields; the declared
      // order makes the findings for one form stable.
      int slash = path.lastIndexOf('/');
      String owner = null;
      if (slash > 0) {
        SpecResolution ownerRes = refl.resolve(path.substring(0, slash));
        if (ownerRes != null && ownerRes.targetClass != null) {
          owner = ownerRes.targetClass.name;
        }
      }
      String formName = owner == null ? res.field.name : owner + "." + res.field.name;
      for (FormFieldSpec ff : res.field.formFields) {
        if (!ff.required) {
          continue;
        }
        String value = typedValue(doc.formField(path, ff.name), ff);
        if (value == null || value.trim().isEmpty()) {
          errors.add(
              new SpecValidationError(
                  path,
                  SpecValidationCode.MISSING_REQUIRED_FIELD,
                  "form field \"" + ff.name + "\" is required on " + formName + " but empty"));
        }
      }
    }

    // 3. Lists (container kind + @Min count on populated lists).
    for (String path : new TreeSet<>(doc.listPaths())) {
      SpecResolution res = refl.resolve(path);
      if (res == null) {
        errors.add(dangling(path));
        continue;
      }
      if (res.kind != SpecNodeKind.LIST || res.field == null) {
        errors.add(
            new SpecValidationError(
                path,
                SpecValidationCode.KIND_MISMATCH,
                "expected a list but path resolves to " + res.kind.value));
        continue;
      }
      Integer minimum = res.field.min;
      int count = doc.listItemCount(path);
      if (minimum != null && count < minimum) {
        errors.add(
            new SpecValidationError(
                path,
                SpecValidationCode.MIN_ITEMS,
                "list holds " + count + " item(s) but requires at least " + minimum));
      }
    }

    // 4. @OneOf/@Case closed choice (csmb6).
    //
    // The static tier checks the group is well formed; only here can we see
    // which case a document actually chose and whether the subsections it
    // populated are the ones that choice selects.
    errors.addAll(validateOneOfInstances(refl, doc));

    // 5. Cross-registry references (csrb3).
    //
    // A reference form field holds an id that must already be declared by some
    // entry of a target registry. The static tier has checked the `refersTo`
    // targets are resolvable; only here can we see whether the id a document
    // actually wrote is one the document also declares.
    errors.addAll(validateReferenceInstances(refl, doc));

    // 6. Stated counts (instance tier, vsctsa43).
    //
    // A form field declaring `countOf` states how many entries the document
    // holds; only the instance tier can count them.
    errors.addAll(validateCountInstances(refl, doc));

    // 7. Derived values (instance tier, uamtc10).
    //
    // A `productOf` field must hold the product of its operands, a `rankOf`
    // field must rank the instances of its form by their score.
    errors.addAll(validateDerivedValues(refl, doc));

    // 8. Generation units (SOM §11.2 `units`, instance-tier phase 8): the ids a
    // section names must be declared, a section carrying units must route
    // something, and the register itself must be well-formed.
    errors.addAll(validateGenerationUnits(refl, doc));

    // 9 and 10. The link checks of one document (`tom_specs_model_rules.md`
    // §9.7): phase 9 the derivations (@DerivedFrom, in dependency order),
    // phase 10 the links read against them (summaries, extracted links, inverse
    // ends, @SameAs copies). Phase 10 reads the values phase 9 derives and a
    // pending value is listed once for both, so the two report together, as
    // validateLinks returns them: sorted by path, then by code.
    errors.addAll(SpecLinkValidator.validateLinks(model, doc));

    // 11. Embedded members (SOM §11.3 rule 7): each filled embedded content
    // leaf, in path order, parsed and checked against its schema as DocSpecs
    // checks it.
    errors.addAll(validateEmbedded(model, refl, stored, schemas));

    // 12. Section ids named in prose (`danglingProseReference`): a `[ID]` or a
    // bare id of a registry the document reaches that names no section of it.
    errors.addAll(validateProseReferences(refl, doc));

    // 13. The shape of a use case: its step numbers, its extensions' labels,
    // branch and resume steps (`useCaseStepNumbering`, `extensionLabelMismatch`,
    // `extensionTargetForeign`, `resumeStepMissing`).
    errors.addAll(validateUseCases(refl, doc));

    // Last: review annotations (SOM §11.9.5): malformed, misplaced or duplicated
    // comment blocks, question blocks and inline marks. Findings, never parse
    // rejections — the rest of the document still validates.
    errors.addAll(new SpecReviewAnnotations(stored).validate());

    // And the heading change ids (SOM §11.2 `changes`, SOM §11.9.5
    // `changesMalformed`), in path order.
    errors.addAll(validateChanges(stored));

    return errors;
  }

  /**
   * One {@code changesMalformed} per section whose heading change ids are not a
   * list of distinct change items ({@link SpecChangeItems#CHANGE_ITEM_PATTERN}),
   * naming the first problem.
   */
  /** Whether a value of {@code doc} (content, form field or headline) holds a release change mark. */
  private static boolean holdsReleaseChangeMarks(SpecDocument doc) {
    for (String p : doc.contentPaths()) {
      if (SpecReviewAnnotations.hasReleaseChangeMarks(doc.content(p))) {
        return true;
      }
    }
    for (String p : doc.formPaths()) {
      for (String f : doc.formFieldNames(p)) {
        if (SpecReviewAnnotations.hasReleaseChangeMarks(doc.formField(p, f))) {
          return true;
        }
      }
    }
    for (String p : doc.headlinePaths()) {
      if (SpecReviewAnnotations.hasReleaseChangeMarks(doc.headline(p))) {
        return true;
      }
    }
    return false;
  }

  private static List<SpecValidationError> validateChanges(SpecDocument doc) {
    List<SpecValidationError> out = new ArrayList<>();
    for (String path : new TreeSet<>(doc.changesPaths())) {
      List<String> items = doc.changes(path);
      String problem = SpecChangeItems.changesProblem(items);
      if (problem == null) {
        continue;
      }
      out.add(
          new SpecValidationError(
              path,
              SpecValidationCode.CHANGES_MALFORMED,
              "heading change ids \"" + String.join(",", items) + "\": " + problem));
    }
    return out;
  }

  /** Phase 11: the findings of every filled embedded content leaf of {@code doc}. */
  private static List<SpecValidationError> validateEmbedded(
      SpecModel model, SpecReflection refl, SpecDocument doc, SpecSchemaResolver schemas) {
    List<SpecValidationError> out = new ArrayList<>();
    SpecSchemaResolver resolver = schemas;
    for (String path : new TreeSet<>(doc.contentPaths())) {
      SpecResolution res = refl.resolve(path);
      if (res == null || res.kind != SpecNodeKind.CONTENT) {
        continue;
      }
      SpecEmbeddedContent def = SpecEmbeddedContent.ofField(res.field);
      if (def == null) {
        continue;
      }
      if (resolver == null) {
        resolver = new SpecSchemaResolver();
      }
      String text = doc.content(path);
      for (SpecEmbeddedFinding f :
          SpecEmbeddedCheck.checkStored(
              text == null ? "" : text,
              def,
              resolver,
              SpecEmbedded.specEmbeddedSectionId(model, doc, path))) {
        out.add(
            new SpecValidationError(path, SpecValidationCode.ofValue(f.code), f.message, f.line));
      }
    }
    return out;
  }

  /**
   * The constant part of a qualified {@code EnumType.constant} {@code @Case}
   * token (or the whole string when it is not qualified).
   */
  private static String caseConstant(String token) {
    int dot = token.indexOf('.');
    return dot >= 0 ? token.substring(dot + 1) : token;
  }

  /**
   * Instance-tier {@code @OneOf}/{@code @Case} check (csmb6): for every
   * {@code @OneOf} container instance present in {@code doc}, verify the
   * populated case subsections match the chosen discriminator value.
   */
  private static List<SpecValidationError> validateOneOfInstances(
      SpecReflection refl, SpecDocument doc) {
    List<SpecValidationError> errors = new ArrayList<>();

    // Every section-instance path present in the document: each stored value
    // path plus all of its ancestor prefixes (a container's own discriminator
    // form lives at `<container>/content`, so the container path is always a
    // prefix of a populated path).
    Set<String> sectionPaths = new TreeSet<>();
    for (Set<String> group :
        List.of(doc.contentPaths(), doc.formPaths(), doc.listPaths(), doc.headlinePaths())) {
      for (String full : group) {
        String[] segs = full.split("/", -1);
        StringBuilder buf = new StringBuilder();
        for (int i = 0; i < segs.length; i++) {
          if (i > 0) {
            buf.append('/');
          }
          buf.append(segs[i]);
          sectionPaths.add(buf.toString());
        }
      }
    }

    for (String path : sectionPaths) {
      SpecResolution res = refl.resolve(path);
      SpecClass cls = res == null ? null : res.targetClass;
      if (cls == null) {
        continue;
      }
      SpecAnnotation oneOf = cls.annotation("OneOf");
      if (oneOf == null) {
        continue;
      }
      Object rawDiscriminator = oneOf.argument("discriminator");
      if (!(rawDiscriminator instanceof String)) {
        continue;
      }
      String discriminator = (String) rawDiscriminator;
      if (discriminator.isEmpty()) {
        continue;
      }

      // Read the chosen discriminator value from the container's own @Form.
      SpecField formHolder = null;
      for (SpecField f : cls.fields) {
        if (f.kind != SpecFieldKind.FORM) {
          continue;
        }
        for (FormFieldSpec ff : f.formFields) {
          if (ff.name.equals(discriminator)) {
            formHolder = f;
            break;
          }
        }
        if (formHolder != null) {
          break;
        }
      }
      if (formHolder == null) {
        continue; // static tier flagged the mismatch
      }
      // The discriminator is an enum: under review it reads as its old value.
      String chosen =
          SpecTypedValues.somTypedReading(
              doc.formField(path + "/" + refl.fieldSegment(formHolder), discriminator));
      if (chosen == null || chosen.isEmpty()) {
        continue; // no case chosen yet
      }

      // Inspect each case-bound subsection: present + not-selected → mismatch.
      List<String> presentForChosen = new ArrayList<>();
      for (SpecField f : cls.fields) {
        Set<String> caseConstants = new TreeSet<>();
        for (SpecAnnotation a : f.annotations) {
          if (a.name.equals("Case") && a.argument("value") instanceof String) {
            caseConstants.add(caseConstant((String) a.argument("value")));
          }
        }
        if (caseConstants.isEmpty()) {
          continue; // common subsection — always allowed
        }
        String childPath = path + "/" + refl.fieldSegment(f);
        if (!doc.hasValuesUnder(childPath)) {
          continue;
        }
        if (caseConstants.contains(chosen)) {
          presentForChosen.add(f.name);
        } else {
          errors.add(
              new SpecValidationError(
                  childPath,
                  SpecValidationCode.ONE_OF_CASE_MISMATCH,
                  "subsection \""
                      + f.name
                      + "\" is present but the chosen "
                      + discriminator
                      + "=\""
                      + chosen
                      + "\" does not select it (cases: "
                      + String.join(", ", caseConstants)
                      + ")"));
        }
      }
      if (presentForChosen.size() > 1) {
        Collections.sort(presentForChosen);
        errors.add(
            new SpecValidationError(
                path,
                SpecValidationCode.ONE_OF_CASE_MISMATCH,
                "chosen "
                    + discriminator
                    + "=\""
                    + chosen
                    + "\" selects more than one populated subsection ("
                    + String.join(", ", presentForChosen)
                    + ") — at most one case subsection may be present"));
      }
    }

    return errors;
  }

  /** One resolved form section: its path, the class it sits on, and its field. */
  private static final class FormInstance {
    final String path;
    final SpecClass cls;
    final SpecField field;

    FormInstance(String path, SpecClass cls, SpecField field) {
      this.path = path;
      this.cls = cls;
      this.field = field;
    }
  }

  /**
   * Instance-tier cross-registry reference check (csrb3): every id written into a
   * {@code refersTo} form field must be declared by some entry of one of its
   * target registries <i>in this document</i>.
   *
   * <p>The pass is two sweeps over the document's form sections, so it costs one
   * extra walk rather than a resolve per reference:
   *
   * <ol>
   *   <li><b>Declare.</b> Every form instance whose class carries
   *       {@code @SectionId(X)} and declares form field {@code f} contributes its
   *       value of {@code f} to the registry key {@code X.f}. Every item of a list
   *       whose element class carries {@code @SectionId(X)} additionally
   *       contributes its <i>effective</i> section id — stored, else positional,
   *       see {@link SpecSectionId#effectiveListItemSectionId} — to the reserved
   *       key {@code X.@sectionId}. That second half is what makes a registry
   *       keeping its id nowhere but the section id (a functional requirement)
   *       referenceable at all.
   *   <li><b>Resolve.</b> Every form instance holding a {@code refersTo} field
   *       checks its value against those sets. A value naming several ids writes
   *       them comma-separated, so each segment resolves independently. A
   *       field that does not declare {@code multiple} and holds more than one
   *       id is reported as {@code multipleReferences} (uamtc17), before the
   *       scope test; its ids are still resolved.
   * </ol>
   *
   * <p>A value is valid when it resolves in <b>any</b> listed registry: some
   * fields legitimately accept an id from more than one. An empty value is not a
   * dangling reference — it means "not filled in yet".
   *
   * <p><b>Cross-document references (csre2).</b> A reference whose target registry
   * the document's own root cannot reach is skipped rather than reported. Such a
   * reference is a <i>cross-document</i> one and the registry it names is absent
   * from the document by construction, not undeclared; see
   * {@link #registryScope}.
   */
  private static List<SpecValidationError> validateReferenceInstances(
      SpecReflection refl, SpecDocument doc) {
    List<SpecValidationError> errors = new ArrayList<>();
    Set<String> scope = registryScope(refl, doc);

    // Resolve every form path once; both sweeps read the same resolutions.
    //
    // A form resolution names the form *field*, not a class — the section id a
    // registry key is written against belongs to the class the form sits on, so
    // the owner is resolved from the parent path.
    List<FormInstance> forms = resolvedForms(refl, doc);

    // 1. Declare.
    ReferenceDeclarations decl = referenceDeclarations(refl, doc, forms);
    Map<String, Set<String>> declared = decl.declared;
    Map<String, Map<String, String>> headlines = decl.headlines;

    // The aliases of a field's `@sectionId` registries (rule 8): computed over
    // the union of its targets, so a name two of them carry names neither.
    Map<String, Map<String, String>> aliasCache = new HashMap<>();

    // 2. Resolve.
    for (FormInstance form : forms) {
      for (FormFieldSpec ff : form.field.formFields) {
        if (ff.refersTo.isEmpty()) {
          continue;
        }
        String value = typedValue(doc.formField(form.path, ff.name), ff);
        if (value == null || value.trim().isEmpty()) {
          continue;
        }

        // One id, unless the field says it holds several. Decidable without the
        // registries, so it is checked before the scope test below.
        if (!ff.multiple) {
          List<String> refIds = new ArrayList<>();
          for (String part : value.split(",", -1)) {
            String t = part.trim();
            if (!t.isEmpty()) {
              refIds.add(t);
            }
          }
          if (refIds.size() > 1) {
            errors.add(
                new SpecValidationError(
                    form.path,
                    SpecValidationCode.MULTIPLE_REFERENCES,
                    "form field \""
                        + ff.name
                        + "\" holds "
                        + refIds.size()
                        + " references ("
                        + String.join(", ", refIds)
                        + ") but takes one"));
          }
        }

        // Every target must be in scope, not merely one of them: a disjunction
        // says the id may come from any of the listed registries, so one absent
        // registry is enough to make "no registry declares it" unsound.
        boolean allInScope = true;
        for (String target : ff.refersTo) {
          if (!scope.contains(registrySectionId(target))) {
            allInScope = false;
            break;
          }
        }
        if (!allInScope) {
          continue;
        }

        for (String segment : value.split(",", -1)) {
          String id = segment.trim();
          if (id.isEmpty()) {
            continue;
          }
          boolean resolves = false;
          for (String target : ff.refersTo) {
            Set<String> ids = declared.get(target);
            if (ids != null && ids.contains(id)) {
              resolves = true;
              break;
            }
          }
          if (!resolves) {
            Map<String, String> aliases =
                aliasCache.computeIfAbsent(
                    String.join(",", ff.refersTo),
                    k -> {
                      Map<String, String> union = new LinkedHashMap<>();
                      for (String t : ff.refersTo) {
                        Map<String, String> h = headlines.get(t);
                        if (h != null) {
                          union.putAll(h);
                        }
                      }
                      return SpecReferenceAliases.specReferenceAliases(union);
                    });
            resolves = aliases.containsKey(id);
          }
          if (resolves) {
            continue;
          }
          errors.add(
              new SpecValidationError(
                  form.path,
                  SpecValidationCode.DANGLING_REFERENCE,
                  "form field \""
                      + ff.name
                      + "\" references \""
                      + id
                      + "\", which no entry of "
                      + (ff.refersTo.size() == 1 ? "registry" : "registries")
                      + " "
                      + String.join(", ", ff.refersTo)
                      + " declares"));
        }
      }
    }

    return errors;
  }

  /**
   * Instance-tier stated-count check (vsctsa43): every non-empty value of a
   * {@code countOf} form field must be a whole number equal to the number of
   * entries the document holds.
   *
   * <p>An <b>entry</b> is a list item whose element class carries
   * {@code @SectionId(X)}. A target {@code X} counts every such entry;
   * {@code X.f=v} counts only the entries one of whose own forms — a form member
   * of the entry, at {@code <item>/<member>} — holds {@code v} in form field
   * {@code f}, and {@code X.f=a|b} those holding either alternative. A target
   * is read as a {@link SpecPlaceFilter}. The count is the sum over the targets.
   * As with the reference check, a target whose section id the document's root
   * cannot reach — or that is no filter at all — makes the field undecidable
   * here, so it is skipped rather than reported, and an empty value is
   * completeness, not a count.
   */
  private static List<SpecValidationError> validateCountInstances(
      SpecReflection refl, SpecDocument doc) {
    List<FormInstance> forms = resolvedForms(refl, doc);
    boolean anyCounted = false;
    for (FormInstance form : forms) {
      for (FormFieldSpec ff : form.field.formFields) {
        if (!ff.countOf.isEmpty()) {
          anyCounted = true;
        }
      }
    }
    if (!anyCounted) {
      return Collections.emptyList();
    }
    Set<String> scope = registryScope(refl, doc);

    // Every entry, by its class's section id, with the form values its own form
    // members hold.
    Map<String, List<String>> entriesById = new HashMap<>();
    for (String listPath : new TreeSet<>(doc.listPaths())) {
      for (String item : doc.listItems(listPath)) {
        SpecResolution itemRes = refl.resolve(item);
        SpecClass cls = itemRes == null ? null : itemRes.targetClass;
        String id = cls == null ? null : cls.sectionId;
        if (id == null || id.isEmpty()) {
          continue;
        }
        entriesById.computeIfAbsent(id, k -> new ArrayList<>()).add(item);
      }
    }
    Map<String, Map<String, Set<String>>> valuesByItem = new HashMap<>();
    for (String path : doc.formPaths()) {
      int slash = path.lastIndexOf('/');
      if (slash <= 0) {
        continue;
      }
      String owner = path.substring(0, slash);
      SpecResolution res = refl.resolve(path);
      if (res == null || res.field == null) {
        continue;
      }
      for (FormFieldSpec ff : res.field.formFields) {
        String v = typedValue(doc.formField(path, ff.name), ff);
        if (v == null) {
          continue;
        }
        v = v.trim();
        if (v.isEmpty()) {
          continue;
        }
        valuesByItem
            .computeIfAbsent(owner, k -> new HashMap<>())
            .computeIfAbsent(ff.name, k -> new HashSet<>())
            .add(v);
      }
    }

    List<SpecValidationError> errors = new ArrayList<>();
    for (FormInstance form : forms) {
      for (FormFieldSpec ff : form.field.formFields) {
        if (ff.countOf.isEmpty()) {
          continue;
        }
        String stated = typedValue(doc.formField(form.path, ff.name), ff);
        if (stated == null) {
          continue;
        }
        stated = stated.trim();
        if (stated.isEmpty()) {
          continue;
        }
        // A target that is no filter, or whose entries the root cannot reach,
        // makes the count undecidable here: skipped, never reported.
        List<SpecPlaceFilter> filters = countFilters(ff.countOf, scope);
        if (filters == null) {
          continue;
        }
        String owner = form.path.substring(0, form.path.lastIndexOf('/'));
        int counted = 0;
        for (SpecPlaceFilter target : filters) {
          counted += countTarget(target, owner, entriesById, valuesByItem);
        }
        String targets = String.join(" + ", ff.countOf);
        if (!stated.matches("[0-9]+")) {
          errors.add(
              new SpecValidationError(
                  form.path,
                  SpecValidationCode.COUNT_MISMATCH,
                  "form field \""
                      + ff.name
                      + "\" states \""
                      + stated
                      + "\", which is not a whole number — it counts "
                      + targets
                      + ", of which the document holds "
                      + counted));
        } else if (!new java.math.BigInteger(stated).equals(java.math.BigInteger.valueOf(counted))) {
          errors.add(
              new SpecValidationError(
                  form.path,
                  SpecValidationCode.COUNT_MISMATCH,
                  "form field \""
                      + ff.name
                      + "\" states "
                      + stated
                      + ", but the document holds "
                      + counted
                      + " (counting "
                      + targets
                      + ")"));
        }
      }
    }
    return errors;
  }

  /**
   * The number of entries one {@code countOf} target names: every entry of
   * section id {@code X}, or — for {@code X.f=v} — those whose own forms hold
   * {@code v} in form field {@code f}, and for {@code X.f=a|b} those holding
   * either alternative. A target written {@code ./…} counts only the entries
   * beneath {@code owner}, the section holding the form, one written
   * {@code ../…} those beneath its parent; any other target counts the whole
   * document.
   */
  private static int countTarget(
      SpecPlaceFilter target,
      String owner,
      Map<String, List<String>> entriesById,
      Map<String, Map<String, Set<String>>> valuesByItem) {
    String within = target.within(owner);
    String prefix = within == null ? null : within + "/";
    int n = 0;
    for (String item : entriesById.getOrDefault(target.sectionId, Collections.emptyList())) {
      if (prefix != null && !item.startsWith(prefix)) {
        continue;
      }
      if (target.field != null) {
        Map<String, Set<String>> byField = valuesByItem.get(item);
        Set<String> values = byField == null ? null : byField.get(target.field);
        if (!target.matches(values)) {
          continue;
        }
      }
      n++;
    }
    return n;
  }

  /**
   * Every {@code countOf} target read as a {@link SpecPlaceFilter} ({@code ../…}
   * included, {@link SpecPlaceFilter#tryParseCount}); {@code null}
   * when one is no filter or names entries the document's root cannot reach
   * ({@code scope}), which makes the count undecidable.
   */
  private static List<SpecPlaceFilter> countFilters(List<String> countOf, Set<String> scope) {
    List<SpecPlaceFilter> filters = new ArrayList<>();
    for (String t : countOf) {
      SpecPlaceFilter f = SpecPlaceFilter.tryParseCount(t);
      if (f == null || !scope.contains(registrySectionId(f.sectionId))) {
        return null;
      }
      filters.add(f);
    }
    return filters;
  }

  /**
   * A form field's value as the instance tier reads it: a typed value (an enum,
   * {@code int}, {@code double}, {@code num}, {@code bool}) or a reference
   * ({@code refersTo}) holding inline marks reads as its old value (SOM
   * §11.9.3); any other value as stored.
   */
  static String typedValue(String raw, FormFieldSpec spec) {
    if (SpecTypedValues.somIsTypedField(spec.type, spec.enumValues) || !spec.refersTo.isEmpty()) {
      return SpecTypedValues.somTypedReading(raw);
    }
    return raw;
  }

  /**
   * Instance-tier derived-value check (uamtc10): a {@code productOf} field must
   * hold the product of its operands, and a {@code rankOf} field must rank the
   * instances of its form by their score, highest first.
   *
   * <p><b>Operands.</b> A plain operand is a field of the same form;
   * {@code F.x} is field {@code x} of the form {@code F} beside it, at
   * {@code <owner>/F} where {@code <owner>} is the section holding this form. A
   * numeric operand contributes its number, an enum operand its 1-based
   * position among the enum's values. When the value or any operand is empty —
   * or an operand is unreadable, which other checks report — the product is
   * undecidable and is skipped.
   *
   * <p><b>Precision.</b> The stated number is held to the precision it is
   * written in: {@code 2.8} matches 0.7 × 4.0, and {@code 15} matches 3 × 5, but
   * {@code 2.9} does not.
   *
   * <p><b>Ranks.</b> Over every instance of the same form whose rank and score
   * are both filled, the ranks must be the whole numbers 1 to n, each once, and
   * an instance may not rank below one that scores lower. Equal scores take
   * their ranks in any order. Each offending instance is reported once.
   */
  private static List<SpecValidationError> validateDerivedValues(
      SpecReflection refl, SpecDocument doc) {
    List<FormInstance> forms = resolvedForms(refl, doc);
    boolean anyDerived = false;
    for (FormInstance form : forms) {
      for (FormFieldSpec ff : form.field.formFields) {
        if (!ff.productOf.isEmpty() || ff.rankOf != null) {
          anyDerived = true;
        }
      }
    }
    if (!anyDerived) {
      return Collections.emptyList();
    }
    List<SpecValidationError> errors = new ArrayList<>();
    // Insertion-ordered so groups are reported in the order they first appear.
    Map<String, List<RankedInstance>> ranked = new java.util.LinkedHashMap<>();

    for (FormInstance form : forms) {
      String owner = form.path.substring(0, form.path.lastIndexOf('/'));
      for (FormFieldSpec ff : form.field.formFields) {
        if (!ff.productOf.isEmpty()) {
          String stated = typedValue(doc.formField(form.path, ff.name), ff);
          stated = stated == null ? null : stated.trim();
          if (stated != null && !stated.isEmpty()) {
            Double product = 1.0;
            for (String operand : ff.productOf) {
              int dot = operand.indexOf('.');
              String path = dot < 0 ? form.path : owner + "/" + operand.substring(0, dot);
              String name = dot < 0 ? operand : operand.substring(dot + 1);
              FormFieldSpec spec = formFieldSpecAt(refl, path, name);
              Double n = spec == null ? null : derivedNumberOf(doc, path, spec);
              if (n == null) {
                product = null;
                break;
              }
              product = product * n;
            }
            String operands = String.join(" × ", ff.productOf);
            if (!stated.matches(DECIMAL_NUMBER)) {
              errors.add(
                  new SpecValidationError(
                      form.path,
                      SpecValidationCode.DERIVED_VALUE_MISMATCH,
                      "form field \"" + ff.name + "\" states \"" + stated
                          + "\", which is not a number — it is the product " + operands));
            } else if (product != null) {
              int dot = stated.indexOf('.');
              int decimals = dot < 0 ? 0 : stated.length() - dot - 1;
              double tolerance = 0.5 * Math.pow(10, -decimals) + 1e-9;
              if (Math.abs(Double.parseDouble(stated) - product) > tolerance) {
                errors.add(
                    new SpecValidationError(
                        form.path,
                        SpecValidationCode.DERIVED_VALUE_MISMATCH,
                        "form field \"" + ff.name + "\" states " + stated + ", but "
                            + operands + " gives " + formatNumber(product)));
              }
            }
          }
        }
        String by = ff.rankOf;
        if (by != null) {
          String stated = typedValue(doc.formField(form.path, ff.name), ff);
          stated = stated == null ? null : stated.trim();
          FormFieldSpec scoreSpec = formFieldSpecAt(refl, form.path, by);
          Double score = scoreSpec == null ? null : derivedNumberOf(doc, form.path, scoreSpec);
          if (stated != null && !stated.isEmpty() && score != null) {
            ranked
                .computeIfAbsent(
                    form.cls.name + "#" + form.field.name + "#" + ff.name,
                    k -> new ArrayList<>())
                .add(new RankedInstance(form.path, ff.name, stated, score));
          }
        }
      }
    }

    for (List<RankedInstance> group : ranked.values()) {
      int n = group.size();
      Map<String, Integer> rankByPath = new HashMap<>();
      Map<Integer, Integer> seen = new HashMap<>();
      for (RankedInstance e : group) {
        if (!e.stated.matches("[0-9]+")) {
          continue;
        }
        int r;
        try {
          r = Integer.parseInt(e.stated);
        } catch (NumberFormatException ex) {
          r = Integer.MAX_VALUE; // beyond any rank a group can take
        }
        rankByPath.put(e.path, r);
        seen.merge(r, 1, Integer::sum);
      }
      for (RankedInstance e : group) {
        Integer r = rankByPath.get(e.path);
        String problem = null;
        if (r == null) {
          problem = "states \"" + e.stated + "\", which is not a whole number";
        } else if (r < 1 || r > n || seen.get(r) > 1) {
          problem =
              "states rank " + r + ", but the " + n + " ranked entries take the ranks 1 to "
                  + n + ", each once";
        } else {
          for (RankedInstance o : group) {
            Integer ro = rankByPath.get(o.path);
            if (ro != null && o.score < e.score && ro < r) {
              problem =
                  "ranks " + r + " with score " + formatNumber(e.score)
                      + ", below an entry ranked " + ro + " with the lower score "
                      + formatNumber(o.score);
              break;
            }
          }
        }
        if (problem != null) {
          errors.add(
              new SpecValidationError(
                  e.path,
                  SpecValidationCode.DERIVED_VALUE_MISMATCH,
                  "form field \"" + e.name + "\" " + problem));
        }
      }
    }
    // Like every phase's group, the findings are ordered by path; the sort is
    // stable, so a path's own findings keep the order they were found in.
    errors.sort((a, b) -> a.path.compareTo(b.path));
    return errors;
  }

  /** A stated or operand number, as the reference's {@code ^-?[0-9]+(\.[0-9]+)?$}. */
  private static final String DECIMAL_NUMBER = "-?[0-9]+(\\.[0-9]+)?";

  /** One instance taking part in a rank: its form path, field, stated rank and score. */
  private static final class RankedInstance {
    final String path;
    final String name;
    final String stated;
    final double score;

    RankedInstance(String path, String name, String stated, double score) {
      this.path = path;
      this.name = name;
      this.stated = stated;
      this.score = score;
    }
  }

  /**
   * The number a filled form field contributes to a derived value, or
   * {@code null} when it is empty or unreadable: an enum field its 1-based
   * position, any other field its decimal value.
   */
  private static Double derivedNumberOf(SpecDocument doc, String formPath, FormFieldSpec spec) {
    String v = typedValue(doc.formField(formPath, spec.name), spec);
    if (v == null) {
      return null;
    }
    v = v.trim();
    if (v.isEmpty()) {
      return null;
    }
    if (!spec.enumValues.isEmpty()) {
      int i = spec.enumValues.indexOf(v);
      return i < 0 ? null : (double) (i + 1);
    }
    return v.matches(DECIMAL_NUMBER) ? Double.parseDouble(v) : null;
  }

  /** The spec of field {@code name} of the form at {@code path}, or {@code null}. */
  private static FormFieldSpec formFieldSpecAt(SpecReflection refl, String path, String name) {
    SpecResolution res = refl.resolve(path);
    if (res == null || res.kind != SpecNodeKind.FORM || res.field == null) {
      return null;
    }
    for (FormFieldSpec ff : res.field.formFields) {
      if (ff.name.equals(name)) {
        return ff;
      }
    }
    return null;
  }

  /** {@code v} without a trailing {@code .0} when it is whole. */
  private static String formatNumber(double v) {
    return v == Math.rint(v) && !Double.isInfinite(v)
        ? java.math.BigDecimal.valueOf(v).toBigInteger().toString()
        : Double.toString(v);
  }

  /**
   * Every form instance in {@code doc} with its field and the class it sits on,
   * in path order — the shape both the reference and the count check sweep.
   */
  private static List<FormInstance> resolvedForms(SpecReflection refl, SpecDocument doc) {
    List<FormInstance> forms = new ArrayList<>();
    for (String path : new TreeSet<>(doc.formPaths())) {
      SpecResolution res = refl.resolve(path);
      if (res == null || res.kind != SpecNodeKind.FORM || res.field == null) {
        continue;
      }
      int slash = path.lastIndexOf('/');
      if (slash <= 0) {
        continue;
      }
      SpecResolution owner = refl.resolve(path.substring(0, slash));
      SpecClass cls = owner == null ? null : owner.targetClass;
      if (cls == null) {
        continue;
      }
      forms.add(new FormInstance(path, cls, res.field));
    }
    return forms;
  }

  /**
   * What a document declares for the reference check: per registry key
   * ({@code <SECTIONID>.<formField>} or {@code <SECTIONID>.@sectionId}) the ids
   * its entries carry, and per {@code @sectionId} key the headline of each entry
   * (the source of the references by name, rule 8). The instance tier resolves a
   * document's references against its own; the document-set check against those
   * of every document of the set.
   */
  static final class ReferenceDeclarations {
    /** Registry key → the ids declared under it. */
    final Map<String, Set<String>> declared;

    /** {@code @sectionId} registry key → entry id → headline. */
    final Map<String, Map<String, String>> headlines;

    ReferenceDeclarations(
        Map<String, Set<String>> declared, Map<String, Map<String, String>> headlines) {
      this.declared = declared;
      this.headlines = headlines;
    }
  }

  /** The reference declarations of {@code doc} ({@link ReferenceDeclarations}). */
  static ReferenceDeclarations specReferenceDeclarations(SpecReflection refl, SpecDocument doc) {
    return referenceDeclarations(refl, doc, resolvedForms(refl, doc));
  }

  private static ReferenceDeclarations referenceDeclarations(
      SpecReflection refl, SpecDocument doc, List<FormInstance> forms) {
    Map<String, Set<String>> declared = new HashMap<>();
    // The headlines of the entries of each `@sectionId` registry: id → headline.
    Map<String, Map<String, String>> headlines = new HashMap<>();
    for (FormInstance form : forms) {
      String sectionId = form.cls.sectionId;
      if (sectionId == null || sectionId.isEmpty()) {
        continue;
      }
      for (FormFieldSpec ff : form.field.formFields) {
        String value = typedValue(doc.formField(form.path, ff.name), ff);
        if (value == null || value.trim().isEmpty()) {
          continue;
        }
        declared
            .computeIfAbsent(sectionId + "." + ff.name, k -> new HashSet<>())
            .add(value.trim());
      }
    }

    // 1b. Declare the per-item section ids under the reserved `@sectionId` slot.
    // The key is the *element class's* section id, not the `-LST` container's:
    // a target names the entry, so `FRE.@sectionId` reads as "an id of some
    // functional-requirement entry".
    for (String listPath : new TreeSet<>(doc.listPaths())) {
      SpecResolution listRes = refl.resolve(listPath);
      SpecField listField = listRes == null ? null : listRes.field;
      String pattern = listField == null ? null : listField.sectionIdPattern;
      String stem = listField == null ? null : listField.name;
      if (stem == null) {
        String[] segs = listPath.split("/", -1);
        stem = segs[segs.length - 1];
      }
      List<String> items = doc.listItems(listPath);
      for (int i = 0; i < items.size(); i++) {
        SpecResolution itemRes = refl.resolve(items.get(i));
        SpecClass elementClass = itemRes == null ? null : itemRes.targetClass;
        String sectionId = elementClass == null ? null : elementClass.sectionId;
        if (sectionId == null || sectionId.isEmpty()) {
          continue;
        }
        String id =
            SpecSectionId.effectiveListItemSectionId(
                doc.itemSectionId(items.get(i)), pattern, i + 1, stem);
        String key = sectionId + "." + SpecSectionId.K_SECTION_ID_SLOT;
        declared.computeIfAbsent(key, k -> new HashSet<>()).add(id);
        String headline = doc.headline(items.get(i));
        headlines
            .computeIfAbsent(key, k -> new LinkedHashMap<>())
            .put(id, SpecReviewAnnotations.applyInlineMarksText(
                headline == null ? "" : headline, false));
      }
    }

    return new ReferenceDeclarations(declared, headlines);
  }

  /**
   * One filled reference field of a document: the form's path, its field and its
   * value as the reference check reads it.
   */
  static final class ReferenceValue {
    final String path;
    final FormFieldSpec field;
    final String value;

    ReferenceValue(String path, FormFieldSpec field, String value) {
      this.path = path;
      this.field = field;
      this.value = value;
    }
  }

  /** Every filled reference ({@code refersTo}) form field of {@code doc}, in path order. */
  static List<ReferenceValue> specReferenceValues(SpecReflection refl, SpecDocument doc) {
    List<ReferenceValue> out = new ArrayList<>();
    for (FormInstance form : resolvedForms(refl, doc)) {
      for (FormFieldSpec ff : form.field.formFields) {
        if (ff.refersTo.isEmpty()) {
          continue;
        }
        String v = typedValue(doc.formField(form.path, ff.name), ff);
        if (v != null && !v.trim().isEmpty()) {
          out.add(new ReferenceValue(form.path, ff, v));
        }
      }
    }
    return out;
  }

  /** The registry section ids in scope for {@code doc} ({@link #registryScope}). */
  static Set<String> specRegistryScope(SpecReflection refl, SpecDocument doc) {
    return registryScope(refl, doc);
  }

  /** The section id of the registry a {@code refersTo} target names. */
  static String specRegistrySectionId(String target) {
    return registrySectionId(target);
  }

  /**
   * The section id part of a registry key written {@code <SECTIONID>.<slot>}. A
   * key with no dot is malformed — the static tier reports it — and is treated
   * whole here so it simply fails to match any section id.
   */
  private static String registrySectionId(String target) {
    int dot = target.indexOf('.');
    return dot <= 0 ? target : target.substring(0, dot);
  }

  /**
   * The registry section ids that are <b>in scope</b> for {@code doc}: the
   * {@code @SectionId} of every class reachable from a document root the document
   * actually uses (csre2).
   *
   * <p>A {@code refersTo} target names its registry by section id, and a document
   * can only ever declare entries of registries its own root reaches. Anything
   * outside this set is absent from the document by construction — which is
   * precisely the case the dangling-reference check must not call an error.
   *
   * <p>The roots are read off the document rather than passed in: every path
   * begins with its root's segment, so the document already says which root(s) it
   * belongs to. A document spanning several roots contributes the union.
   */
  private static Set<String> registryScope(SpecReflection refl, SpecDocument doc) {
    Set<String> ids = new HashSet<>();
    for (String type : documentRootTypes(refl, doc)) {
      for (String name : refl.reachableClassNames(type)) {
        SpecClass cls = refl.classNamed(name);
        String id = cls == null ? null : cls.sectionId;
        if (id != null && !id.isEmpty()) {
          ids.add(id);
        }
      }
    }
    return ids;
  }

  /** The root types {@code doc} uses: the root of every path's first segment. */
  private static Set<String> documentRootTypes(SpecReflection refl, SpecDocument doc) {
    Set<String> rootTypes = new LinkedHashSet<>();
    for (Set<String> group :
        List.of(doc.contentPaths(), doc.formPaths(), doc.listPaths(), doc.headlinePaths())) {
      for (String path : group) {
        int slash = path.indexOf('/');
        String segment = slash < 0 ? path : path.substring(0, slash);
        SpecRoot root = refl.rootForSegment(segment);
        if (root != null) {
          rootTypes.add(root.type);
        }
      }
    }
    return rootTypes;
  }

  // --- deprecated form fields --------------------------------------------------

  /**
   * The filled form fields of {@code doc} that {@code model} declares deprecated
   * ({@link FormFieldSpec#deprecated}), in path order, then field order.
   *
   * <p>A warning, never a finding of {@link #validateDocument}: a document
   * written before a field was deprecated stays valid until it is migrated, and
   * the writers refuse new values ({@link SpecEditor#setFormValue}), so the list
   * only shrinks.
   */
  public static List<SpecDeprecatedField> deprecatedFieldFindings(
      SpecModel model, SpecDocument doc) {
    SpecReflection refl = new SpecReflection(model);
    List<SpecDeprecatedField> out = new ArrayList<>();
    for (FormInstance form : resolvedForms(refl, doc)) {
      for (FormFieldSpec ff : form.field.formFields) {
        String reason = ff.deprecated;
        if (reason == null) {
          continue;
        }
        String value = doc.formField(form.path, ff.name);
        if (value == null || value.isEmpty()) {
          continue;
        }
        out.add(new SpecDeprecatedField(form.path, ff.name, value, reason));
      }
    }
    return out;
  }

  // --- form preambles holding prose ------------------------------------------

  /**
   * The forms of {@code doc} whose preamble (the content at the form's own path)
   * holds prose once its review annotations are stripped, in path order.
   *
   * <p>A warning beside the tiers (SOM §9, <i>Warnings beside the tiers</i>),
   * never a finding of {@link #validateDocument}: prose in a preamble is legal,
   * it may say what no field holds or qualify what the fields say; the warning
   * says the form says more than its fields. A preamble holding only
   * annotations, and text that is no form's preamble, are never listed.
   */
  public static List<SpecPreambleProse> preambleProseFindings(
      SpecModel model, SpecDocument doc) {
    SpecReflection refl = new SpecReflection(model);
    List<SpecPreambleProse> out = new ArrayList<>();
    List<String> paths = new ArrayList<>(doc.contentPaths());
    Collections.sort(paths);
    for (String path : paths) {
      SpecResolution res = refl.resolve(path);
      if (res == null || res.kind != SpecNodeKind.FORM) {
        continue;
      }
      String content = doc.content(path);
      String text =
          SpecReviewAnnotations.stripAnnotationsText(content == null ? "" : content).trim();
      if (text.isEmpty()) {
        continue;
      }
      out.add(new SpecPreambleProse(path, text));
    }
    return out;
  }

  // --- the derived numbers (deriveFields step 3) -----------------------------

  /**
   * The value every derived number of {@code doc} should hold, by the rules the
   * instance tier checks ({@code countOf}, {@code productOf}, {@code rankOf}):
   * one entry per form field whose value is decidable, whether it is filled or
   * not. With {@code readProposed}, values holding pending marks are read with
   * the marks accepted (the proposal {@code deriveFields} writes in a document
   * under review), else with them rejected. {@code deriveFields} writes these
   * (step 3).
   */
  public static List<SpecDerivedNumber> derivedNumbers(
      SpecModel model, SpecDocument doc, boolean readProposed) {
    SpecReflection refl = new SpecReflection(model);
    List<FormInstance> forms = resolvedForms(refl, doc);
    List<SpecDerivedNumber> out = new ArrayList<>();

    // countOf.
    Set<String> scope = registryScope(refl, doc);
    Map<String, List<String>> entriesById = new HashMap<>();
    for (String listPath : new TreeSet<>(doc.listPaths())) {
      for (String item : doc.listItems(listPath)) {
        SpecResolution r = refl.resolve(item);
        String id = r == null || r.targetClass == null ? null : r.targetClass.sectionId;
        if (id == null || id.isEmpty()) {
          continue;
        }
        entriesById.computeIfAbsent(id, k -> new ArrayList<>()).add(item);
      }
    }
    Map<String, Map<String, Set<String>>> valuesByItem = new HashMap<>();
    for (String path : doc.formPaths()) {
      int slash = path.lastIndexOf('/');
      if (slash <= 0) {
        continue;
      }
      SpecResolution res = refl.resolve(path);
      if (res == null || res.field == null) {
        continue;
      }
      for (FormFieldSpec ff : res.field.formFields) {
        String v = readNumberSource(doc, path, ff, readProposed);
        if (v == null || v.isEmpty()) {
          continue;
        }
        valuesByItem
            .computeIfAbsent(path.substring(0, slash), k -> new HashMap<>())
            .computeIfAbsent(ff.name, k -> new HashSet<>())
            .add(v);
      }
    }
    for (FormInstance form : forms) {
      String owner = form.path.substring(0, form.path.lastIndexOf('/'));
      for (FormFieldSpec ff : form.field.formFields) {
        if (ff.countOf.isEmpty()) {
          continue;
        }
        List<SpecPlaceFilter> targets = countFilters(ff.countOf, scope);
        if (targets == null) {
          continue;
        }
        int counted = 0;
        for (SpecPlaceFilter t : targets) {
          counted += countTarget(t, owner, entriesById, valuesByItem);
        }
        out.add(new SpecDerivedNumber(form.path, ff.name, Integer.toString(counted)));
      }
    }

    // productOf, then rankOf over the products just derived.
    Map<String, Double> products = new HashMap<>();
    // The fraction digits each product carries: the sum of its operands', so a
    // product of decimals is written exactly (0.7 × 3 = 2.1, never
    // 2.0999999999999996).
    Map<String, Integer> productDigits = new HashMap<>();
    for (FormInstance form : forms) {
      String owner = form.path.substring(0, form.path.lastIndexOf('/'));
      for (FormFieldSpec ff : form.field.formFields) {
        if (ff.productOf.isEmpty()) {
          continue;
        }
        Double product = 1.0;
        int digits = 0;
        for (String operand : ff.productOf) {
          int dot = operand.indexOf('.');
          String path = dot < 0 ? form.path : owner + "/" + operand.substring(0, dot);
          String name = dot < 0 ? operand : operand.substring(dot + 1);
          FormFieldSpec spec = formFieldSpecAt(refl, path, name);
          Double n = spec == null ? null : proposedNumberOf(doc, path, spec, readProposed, products);
          if (n == null) {
            product = null;
            break;
          }
          product = product * n;
          digits += fractionDigitsOf(doc, path, spec, readProposed, productDigits);
        }
        if (product == null) {
          continue;
        }
        if (digits > 15) {
          digits = 15;
        }
        product = Double.parseDouble(toStringAsFixed(product, digits));
        products.put(form.path + "#" + ff.name, product);
        productDigits.put(form.path + "#" + ff.name, digits);
        // Written as the field's type writes it (`3.0` in a double).
        String base = SpecTypedValues.somScalarBase(ff.type);
        String text;
        if ("double".equals(base)) {
          text = SpecTypedValues.somFormatDouble(product);
        } else if ("int".equals(base) && product == Math.rint(product)) {
          text = Long.toString(Math.round(product));
        } else {
          text = formatNumber(product);
        }
        out.add(new SpecDerivedNumber(form.path, ff.name, text));
      }
    }

    final class RankEntry {
      final String path;
      final String name;
      final double score;
      final int had;

      RankEntry(String path, String name, double score, int had) {
        this.path = path;
        this.name = name;
        this.score = score;
        this.had = had;
      }
    }
    Map<String, List<RankEntry>> groups = new java.util.LinkedHashMap<>();
    for (FormInstance form : forms) {
      for (FormFieldSpec ff : form.field.formFields) {
        if (ff.rankOf == null) {
          continue;
        }
        FormFieldSpec scoreSpec = formFieldSpecAt(refl, form.path, ff.rankOf);
        if (scoreSpec == null) {
          continue;
        }
        Double score = proposedNumberOf(doc, form.path, scoreSpec, readProposed, products);
        if (score == null) {
          continue;
        }
        String hadText = readNumberSource(doc, form.path, ff, readProposed);
        // Equal scores keep the order their ranks give (the rule leaves it
        // open); an entry without a readable rank sorts after them.
        int had = 1 << 30;
        if (hadText != null && hadText.matches("[+-]?[0-9]+")) {
          try {
            had = Integer.parseInt(hadText.startsWith("+") ? hadText.substring(1) : hadText);
          } catch (NumberFormatException e) {
            had = 1 << 30;
          }
        }
        groups
            .computeIfAbsent(
                form.cls.name + "#" + form.field.name + "#" + ff.name, k -> new ArrayList<>())
            .add(new RankEntry(form.path, ff.name, score, had));
      }
    }
    for (List<RankEntry> group : groups.values()) {
      List<RankEntry> sorted = new ArrayList<>(group);
      // Highest score first, then the order the ranks give, then path order.
      sorted.sort(
          (a, b) -> {
            if (a.score != b.score) {
              return a.score > b.score ? -1 : 1;
            }
            if (a.had != b.had) {
              return Integer.compare(a.had, b.had);
            }
            return a.path.compareTo(b.path);
          });
      for (int i = 0; i < sorted.size(); i++) {
        RankEntry e = sorted.get(i);
        out.add(new SpecDerivedNumber(e.path, e.name, Integer.toString(i + 1)));
      }
    }
    return out;
  }

  /**
   * The trimmed value a derived number reads, {@code null} when the form holds
   * no such field: pending marks accepted with {@code readProposed}, else
   * rejected.
   */
  private static String readNumberSource(
      SpecDocument doc, String path, FormFieldSpec ff, boolean readProposed) {
    String raw = doc.formField(path, ff.name);
    if (raw == null) {
      return null;
    }
    if (raw.indexOf('{') < 0) {
      return raw.trim();
    }
    return SpecReviewAnnotations.applyInlineMarksText(raw, readProposed).trim();
  }

  /**
   * The number a field contributes to a derived number: a product derived just
   * before, else its enum position or decimal value; {@code null} when empty or
   * unreadable.
   */
  /** The fraction digits of the operand {@code spec} at {@code path} (0 for an enum). */
  private static int fractionDigitsOf(
      SpecDocument doc,
      String path,
      FormFieldSpec spec,
      boolean readProposed,
      Map<String, Integer> productDigits) {
    Integer derived = productDigits.get(path + "#" + spec.name);
    if (derived != null) {
      return derived;
    }
    if (!spec.enumValues.isEmpty()) {
      return 0;
    }
    String text = readNumberSource(doc, path, spec, readProposed);
    if (text == null) {
      text = "";
    }
    int dot = text.indexOf('.');
    return dot < 0 ? 0 : text.length() - dot - 1;
  }

  /** Dart's {@code double.toStringAsFixed(digits)} for a finite value (ties away from zero). */
  private static String toStringAsFixed(double v, int digits) {
    if (Double.isNaN(v) || Double.isInfinite(v)) {
      return Double.toString(v);
    }
    return new java.math.BigDecimal(v)
        .setScale(digits, java.math.RoundingMode.HALF_UP)
        .toPlainString();
  }

  private static Double proposedNumberOf(
      SpecDocument doc,
      String path,
      FormFieldSpec spec,
      boolean readProposed,
      Map<String, Double> products) {
    Double derived = products.get(path + "#" + spec.name);
    if (derived != null) {
      return derived;
    }
    String v = readNumberSource(doc, path, spec, readProposed);
    if (v == null || v.isEmpty()) {
      return null;
    }
    if (!spec.enumValues.isEmpty()) {
      int i = spec.enumValues.indexOf(v);
      return i < 0 ? null : (double) (i + 1);
    }
    return v.matches(DECIMAL_NUMBER) ? Double.parseDouble(v) : null;
  }

  // --- generation units (SOM §11.2, phase 8) ---------------------------------

  /** {@code CE-} followed by one or more capital letters — the area-code shape. */
  private static final java.util.regex.Pattern UNIT_AREA_CODE =
      java.util.regex.Pattern.compile("^CE-[A-Z]+$");

  /**
   * Instance-tier generation-unit check (SOM §11.2, phase 8).
   *
   * <p>A <b>generation-unit entry</b> is a list item whose class carries
   * {@code @NoArtifact(generation)} and declares a form field {@code unitId}; a
   * <b>mapping</b> is a list item whose class carries
   * {@code @NoArtifact(generation)} and declares a form field {@code area}; an
   * <b>emitter</b> is such a list item declaring a form field {@code emitter}.
   * All three are recognised by these facts, never by class name. Entries and
   * mappings are visited in sorted list-path order, each list's items in their
   * stored order — that order decides which of two entries declaring one
   * {@code unitId} is "the second". An entry or mapping whose form holds no
   * value at all is absence (an item just added), not a finding.
   *
   * <p>Findings, all at the list item's path for the register and at the
   * section's path for {@code units}: {@code duplicateUnitId},
   * {@code unitBuildsNothing}, {@code unitAreaMalformed},
   * {@code unitEmitterUnknown}, then per section
   * carrying {@code units} one {@code unknownUnit} per undeclared id (in the
   * order written) and {@code unitsUnrouted}. The group is sorted by path,
   * stably, like every phase's.
   */
  private static List<SpecValidationError> validateGenerationUnits(
      SpecReflection refl, SpecDocument doc) {
    List<SpecValidationError> errors = new ArrayList<>();
    Set<String> declared = new HashSet<>();
    List<String> listPaths = new ArrayList<>(doc.listPaths());
    Collections.sort(listPaths);
    for (String listPath : listPaths) {
      for (String item : doc.listItems(listPath)) {
        SpecResolution itemRes = refl.resolve(item);
        SpecClass cls = itemRes == null ? null : itemRes.targetClass;
        if (cls == null) {
          continue;
        }
        NoArtifactLink noArtifact = cls.noArtifact();
        if (noArtifact == null || !"generation".equals(noArtifact.reason)) {
          continue;
        }

        SpecField unitForm = formDeclaring(cls, "unitId");
        if (unitForm != null) {
          String formPath = SpecPaths.join(item, refl.fieldSegment(unitForm));
          if (!doc.formFieldNames(formPath).isEmpty()) {
            String id = trimmedFormValue(doc, formPath, "unitId");
            if (!id.isEmpty() && !declared.add(id)) {
              errors.add(new SpecValidationError(
                  item,
                  SpecValidationCode.DUPLICATE_UNIT_ID,
                  "generation unit \"" + id + "\" is declared twice"));
            }
            if (trimmedFormValue(doc, formPath, "deploymentTarget").isEmpty()
                && trimmedFormValue(doc, formPath, "component").isEmpty()) {
              errors.add(new SpecValidationError(
                  item,
                  SpecValidationCode.UNIT_BUILDS_NOTHING,
                  "generation unit \"" + id + "\" builds neither a deploymentTarget "
                      + "nor a component"));
            }
          }
        }

        SpecField areaForm = formDeclaring(cls, "area");
        if (areaForm != null) {
          String formPath = SpecPaths.join(item, refl.fieldSegment(areaForm));
          String area = trimmedFormValue(doc, formPath, "area");
          if (!area.isEmpty() && !UNIT_AREA_CODE.matcher(area).matches()) {
            errors.add(new SpecValidationError(
                item,
                SpecValidationCode.UNIT_AREA_MALFORMED,
                "mapping area \"" + area + "\" is not an area code (CE-…)"));
          }
        }

        SpecField emitterForm = formDeclaring(cls, "emitter");
        if (emitterForm != null) {
          String formPath = SpecPaths.join(item, refl.fieldSegment(emitterForm));
          String emitter = trimmedFormValue(doc, formPath, "emitter");
          if (!emitter.isEmpty()
              && !SpecGenerationUnits.SPEC_STANDARD_EMITTERS.contains(emitter)) {
            errors.add(new SpecValidationError(
                item,
                SpecValidationCode.UNIT_EMITTER_UNKNOWN,
                "emitter \"" + emitter + "\" is no standard emitter ("
                    + String.join(", ", SpecGenerationUnits.SPEC_STANDARD_EMITTERS) + ")"));
          }
        }
      }
    }

    List<String> unitsPaths = new ArrayList<>(doc.unitsPaths());
    Collections.sort(unitsPaths);
    for (String path : unitsPaths) {
      for (String id : splitUnits(doc.units(path))) {
        if (!declared.contains(id)) {
          errors.add(new SpecValidationError(
              path,
              SpecValidationCode.UNKNOWN_UNIT,
              "units names \"" + id + "\", which no generation unit declares"));
        }
      }
      SpecResolution res = refl.resolve(path);
      if (res != null && !routesToCodeSpecs(refl, res)) {
        errors.add(new SpecValidationError(
            path,
            SpecValidationCode.UNITS_UNROUTED,
            "units is set on a section that routes nothing to CodeSpecs"));
      }
    }

    // A stable sort by path keeps the visit order within one path.
    List<SpecValidationError> ordered = new ArrayList<>(errors);
    ordered.sort((a, b) -> a.path.compareTo(b.path));
    return ordered;
  }

  /** The trimmed value of form field {@code field} at {@code formPath}, or "". */
  static String trimmedFormValue(SpecDocument doc, String formPath, String field) {
    String v = doc.formField(formPath, field);
    return v == null ? "" : v.trim();
  }

  /**
   * A stored comma-joined {@code units} value (SOM §11.2) as its unit ids:
   * split at the commas, each trimmed, empty pieces dropped; {@code null} reads
   * as none.
   */
  static List<String> splitUnits(String units) {
    List<String> out = new ArrayList<>();
    if (units == null) {
      return out;
    }
    for (String u : units.split(",", -1)) {
      String t = u.trim();
      if (!t.isEmpty()) {
        out.add(t);
      }
    }
    return out;
  }

  /** The form field of {@code cls} that declares a form field named {@code name}, or null. */
  static SpecField formDeclaring(SpecClass cls, String name) {
    for (SpecField f : cls.fields) {
      if (f.kind != SpecFieldKind.FORM) {
        continue;
      }
      for (FormFieldSpec ff : f.formFields) {
        if (ff.name.equals(name)) {
          return f;
        }
      }
    }
    return null;
  }

  /**
   * Whether the section {@code res} resolves to routes anything to CodeSpecs —
   * the {@code unitsUnrouted} test.
   *
   * <p>A class <i>routes</i> when it carries {@code @CodeSpecKind} or declares a
   * field that carries one (a field-level override routes that field's
   * values). A class node (root, section, complex, complex list item) routes
   * when any class reachable from its class
   * ({@link SpecReflection#reachableClassNames}, itself included) routes. Any
   * other node (a content, scalar or enum leaf, a form, a list, a scalar list
   * item) routes when its field carries {@code @CodeSpecKind}, when the class
   * declaring it — the class at the parent path — carries one, or when it is a
   * list of complex items some class reachable from whose element class
   * routes.
   */
  private static boolean routesToCodeSpecs(SpecReflection refl, SpecResolution res) {
    SpecClass target = res.targetClass;
    if (target != null) {
      return reachRoutes(refl, target.name);
    }
    SpecField field = res.field;
    if (field == null) {
      return false;
    }
    if (field.codeSpecKind() != null) {
      return true;
    }
    int slash = res.path.lastIndexOf('/');
    if (slash > 0) {
      SpecResolution ownerRes = refl.resolve(res.path.substring(0, slash));
      SpecClass owner = ownerRes == null ? null : ownerRes.targetClass;
      if (owner != null && owner.codeSpecKind() != null) {
        return true;
      }
    }
    String element = field.elementType;
    return field.kind == SpecFieldKind.LIST
        && field.elementIsComplex
        && element != null
        && reachRoutes(refl, element);
  }

  private static boolean reachRoutes(SpecReflection refl, String type) {
    for (String name : refl.reachableClassNames(type)) {
      SpecClass cls = refl.classNamed(name);
      if (cls == null) {
        continue;
      }
      if (cls.codeSpecKind() != null) {
        return true;
      }
      for (SpecField f : cls.fields) {
        if (f.codeSpecKind() != null) {
          return true;
        }
      }
    }
    return false;
  }

  // --- section ids named in prose (phase 12) ---------------------------------

  /**
   * Phase 12: the section ids a value's prose names ({@code danglingProseReference},
   * {@code tom_specs_model_rules.md} §6.2.8). A same-document reference {@code [ID]} must name a
   * section of the document: a section the document's roots reach in the model (its fixed section
   * id) or a list item it holds (its effective id). A candidate is section-id shaped, its first
   * segment a section id of the model (an {@code [x]} or {@code [1]} names no section). A bare id
   * counts only when it starts with the item-id stem of a list whose entries the document can hold
   * ({@code INEN-INTE-} of {@code INEN-INTE-xxx}); one of a registry out of scope is another
   * document's, resolved in the set ({@code crossProseReferenceDangling}). Read: content leaves and
   * form preambles holding prose, and the text form fields that are no reference, enum, code, URL
   * or stated value; embedded members are not prose.
   */
  private static List<SpecValidationError> validateProseReferences(
      SpecReflection refl, SpecDocument doc) {
    Set<String> roots = documentRootTypes(refl, doc);
    if (roots.isEmpty()) {
      return Collections.emptyList();
    }
    SectionIdNames names = specSectionIdNames(refl, roots);
    Set<String> known = new HashSet<>(names.fixed);
    known.addAll(specItemSectionIds(refl, doc));
    List<SpecValidationError> errors = new ArrayList<>();

    for (ProseValue v : specProseValues(refl, doc)) {
      if (!v.text.contains("-") && !v.text.contains("[")) {
        continue;
      }
      String where = v.field == null ? "the text" : "form field \"" + v.field + "\"";
      SpecValueMarkdown.ProseReferences refs = SpecValueMarkdown.specProseReferences(v.text);
      Set<String> seen = new HashSet<>();
      for (String id : refs.sameDocument) {
        if (!names.isModelId(id) || known.contains(id) || !seen.add(id)) {
          continue;
        }
        errors.add(
            new SpecValidationError(
                v.path,
                SpecValidationCode.DANGLING_PROSE_REFERENCE,
                where + " names [" + id + "], which names no section of the document"));
      }
      for (String id : refs.bare) {
        if (!names.inScopeStem(id) || known.contains(id) || !seen.add(id)) {
          continue;
        }
        errors.add(
            new SpecValidationError(
                v.path,
                SpecValidationCode.DANGLING_PROSE_REFERENCE,
                where + " names " + id + ", which names no section of the document"));
      }
    }
    return errors;
  }

  /**
   * Whether form field {@code ff} holds prose the prose-reference checks read: text, no reference
   * ({@code refersTo}, checked as one), enum, code, URL or stated value.
   */
  static boolean specProseFormField(FormFieldSpec ff) {
    String base = SpecTypedValues.somScalarBase(ff.type);
    return isEmptyList(ff.enumValues)
        && isEmptyList(ff.refersTo)
        && !ff.code
        && !ff.url
        && isEmptyList(ff.countOf)
        && isEmptyList(ff.productOf)
        && ff.rankOf == null
        && (base == null ? "String" : base).equals("String");
  }

  private static boolean isEmptyList(List<String> l) {
    return l == null || l.isEmpty();
  }

  /**
   * One value holding prose: its path, its form field ({@code null} for a content leaf or a form
   * preamble) and its text.
   */
  static final class ProseValue {
    final String path;
    final String field;
    final String text;

    ProseValue(String path, String field, String text) {
      this.path = path;
      this.field = field;
      this.text = text;
    }
  }

  /**
   * The values of {@code doc} holding prose, in path order: content leaves and form preambles that
   * are no embedded member, and the form fields {@link #specProseFormField} accepts, empty ones
   * left out.
   */
  static List<ProseValue> specProseValues(SpecReflection refl, SpecDocument doc) {
    List<ProseValue> out = new ArrayList<>();
    for (String path : new TreeSet<>(doc.contentPaths())) {
      SpecResolution res = refl.resolve(path);
      if (res == null) {
        continue;
      }
      boolean prose =
          res.kind == SpecNodeKind.CONTENT
              || res.kind == SpecNodeKind.FORM
              || (res.kind == SpecNodeKind.SECTION && res.targetClass == null);
      if (!prose || SpecValueMarkdown.isEmbedded(res.field)) {
        continue;
      }
      String text = doc.content(path);
      if (text != null && !text.isEmpty()) {
        out.add(new ProseValue(path, null, text));
      }
    }
    for (String path : new TreeSet<>(doc.formPaths())) {
      SpecResolution res = refl.resolve(path);
      if (res == null || res.kind != SpecNodeKind.FORM || res.field == null) {
        continue;
      }
      for (FormFieldSpec ff : res.field.formFields) {
        if (!specProseFormField(ff)) {
          continue;
        }
        String value = doc.formField(path, ff.name);
        if (value == null || value.isEmpty()) {
          continue;
        }
        out.add(new ProseValue(path, ff.name, value));
      }
    }
    return out;
  }

  /** The effective section id of every list item {@code doc} holds. */
  static Set<String> specItemSectionIds(SpecReflection refl, SpecDocument doc) {
    Set<String> ids = new HashSet<>();
    for (String listPath : doc.listPaths()) {
      SpecResolution listRes = refl.resolve(listPath);
      SpecField field = listRes == null ? null : listRes.field;
      String pattern = field == null ? null : field.sectionIdPattern;
      String stem =
          field != null ? field.name : listPath.substring(listPath.lastIndexOf('/') + 1);
      List<String> items = doc.listItems(listPath);
      for (int i = 0; i < items.size(); i++) {
        ids.add(
            SpecSectionId.effectiveListItemSectionId(
                doc.itemSectionId(items.get(i)), pattern, i + 1, stem));
      }
    }
    return ids;
  }

  /** The section ids of a model as the prose-reference checks read them, for a set of roots. */
  static final class SectionIdNames {
    /** The fixed section ids of every class the roots reach and of its fields. */
    final Set<String> fixed;

    /** The fixed section ids of the whole model. */
    private final Set<String> modelIds;

    /** The item-id stems ({@code INEN-INTE-}) of the lists the roots reach. */
    private final List<String> stems;

    SectionIdNames(Set<String> fixed, Set<String> modelIds, List<String> stems) {
      this.fixed = fixed;
      this.modelIds = modelIds;
      this.stems = stems;
    }

    /** Whether {@code id} is section-id shaped with a first segment the model knows. */
    boolean isModelId(String id) {
      if (!SECTION_ID_SHAPE.matcher(id).matches()) {
        return false;
      }
      int dash = id.indexOf('-');
      return modelIds.contains(dash < 0 ? id : id.substring(0, dash)) || modelIds.contains(id);
    }

    /** Whether {@code id} carries one of the stems, with something after it. */
    boolean inScopeStem(String id) {
      for (String s : stems) {
        if (id.length() > s.length() && id.startsWith(s)) {
          return true;
        }
      }
      return false;
    }
  }

  private static final java.util.regex.Pattern SECTION_ID_SHAPE =
      java.util.regex.Pattern.compile("[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*");

  /** {@link SectionIdNames} of {@code refl}'s model for {@code roots} (root type names). */
  static SectionIdNames specSectionIdNames(SpecReflection refl, Set<String> roots) {
    Set<String> fixed = new HashSet<>();
    Set<String> stems = new TreeSet<>();
    for (String type : roots) {
      for (String name : refl.reachableClassNames(type)) {
        SpecClass c = refl.classNamed(name);
        if (c == null) {
          continue;
        }
        if (c.sectionId != null && !c.sectionId.isEmpty()) {
          fixed.add(c.sectionId);
        }
        for (SpecField f : c.fields) {
          if (f.sectionId != null && !f.sectionId.isEmpty()) {
            fixed.add(f.sectionId);
          }
          String pattern = f.sectionIdPattern;
          if (pattern != null && pattern.endsWith("xxx") && pattern.length() > 3) {
            stems.add(pattern.substring(0, pattern.length() - 3));
          }
        }
      }
    }
    Set<String> model = new HashSet<>();
    for (SpecClass c : refl.classes()) {
      if (c.sectionId != null && !c.sectionId.isEmpty()) {
        model.add(c.sectionId);
      }
      for (SpecField f : c.fields) {
        if (f.sectionId != null && !f.sectionId.isEmpty()) {
          model.add(f.sectionId);
        }
      }
    }
    return new SectionIdNames(fixed, model, new ArrayList<>(stems));
  }

  // --- the shape of a use case (phase 13) ------------------------------------

  /** The form field of a class holding a form field: the form and the field's name. */
  private static final class FormWith {
    final SpecField form;
    final String field;

    FormWith(SpecField form, String field) {
      this.form = form;
      this.field = field;
    }
  }

  /** The first form field of {@code c} whose form fields include {@code name}. */
  private static FormWith formWith(SpecClass c, String name) {
    for (SpecField f : c.fields) {
      if (f.kind != SpecFieldKind.FORM) {
        continue;
      }
      for (FormFieldSpec ff : f.formFields) {
        if (ff.name.equals(name)) {
          return new FormWith(f, name);
        }
      }
    }
    return null;
  }

  /** The nearest list item above {@code path}, or {@code null}. */
  private static String nearestItem(Map<String, String> listOf, String path) {
    String p = path;
    while (true) {
      int slash = p.lastIndexOf('/');
      if (slash < 0) {
        return null;
      }
      p = p.substring(0, slash);
      if (listOf.containsKey(p)) {
        return p;
      }
    }
  }

  private static final java.util.regex.Pattern EXTENSION_LABEL =
      java.util.regex.Pattern.compile("^(\\d+)([a-z]+)$");

  /**
   * Phase 13: the shape of a use case (SOM §9). Recognised by the model's facts, never by class
   * name: an <b>extension</b> is a list item whose class has a form field {@code branchPoint}
   * referring to {@code S.@sectionId}, and may hold a {@code returnKind} ({@code resumeAtStep}
   * resumes) and, in a member form, a {@code resumeStep}; a <b>step</b> is a list item of class
   * {@code S} holding the form field {@code stepNumber}; a <b>use case</b> is the nearest list item
   * above a step list. Steps and extensions are read in path order, the use cases' steps in list
   * order.
   */
  private static List<SpecValidationError> validateUseCases(
      SpecReflection refl, SpecDocument doc) {
    // Every list item, with its class.
    Map<String, SpecClass> itemClass = new LinkedHashMap<>();
    Map<String, String> listOf = new HashMap<>();
    for (String listPath : new TreeSet<>(doc.listPaths())) {
      for (String item : doc.listItems(listPath)) {
        SpecResolution res = refl.resolve(item);
        SpecClass cls = res == null ? null : res.targetClass;
        if (cls != null) {
          itemClass.put(item, cls);
        }
        listOf.put(item, listPath);
      }
    }

    // The step classes the model's `branchPoint` fields name, and the
    // extensions the document holds.
    Set<String> stepClasses = new HashSet<>();
    Set<String> extensionClasses = new HashSet<>();
    String slotSuffix = "." + SpecSectionId.K_SECTION_ID_SLOT;
    for (SpecClass c : refl.classes()) {
      FormWith branch = formWith(c, "branchPoint");
      if (branch == null) {
        continue;
      }
      FormFieldSpec ff = null;
      for (FormFieldSpec x : branch.form.formFields) {
        if (x.name.equals("branchPoint")) {
          ff = x;
          break;
        }
      }
      List<String> targets = new ArrayList<>();
      if (ff.refersTo != null) {
        for (String t : ff.refersTo) {
          if (t.endsWith(slotSuffix)) {
            targets.add(t.substring(0, t.length() - slotSuffix.length()));
          }
        }
      }
      if (targets.isEmpty() || c.sectionId == null) {
        continue;
      }
      stepClasses.addAll(targets);
      extensionClasses.add(c.sectionId);
    }
    List<String> extensions = new ArrayList<>();
    for (Map.Entry<String, SpecClass> e : itemClass.entrySet()) {
      if (extensionClasses.contains(e.getValue().sectionId)) {
        extensions.add(e.getKey());
      }
    }
    if (stepClasses.isEmpty()) {
      return Collections.emptyList();
    }

    // The steps, by use case (in list order), with their effective ids.
    Map<String, List<String>> steps = new HashMap<>();
    Map<String, String> stepId = new LinkedHashMap<>();
    Map<String, String> stepOwner = new HashMap<>();
    for (String listPath : new TreeSet<>(doc.listPaths())) {
      List<String> items = doc.listItems(listPath);
      SpecResolution res = refl.resolve(listPath);
      SpecField listField = res == null ? null : res.field;
      for (int i = 0; i < items.size(); i++) {
        String item = items.get(i);
        SpecClass cls = itemClass.get(item);
        if (cls == null || !stepClasses.contains(cls.sectionId)) {
          continue;
        }
        if (formWith(cls, "stepNumber") == null) {
          continue;
        }
        String owner = nearestItem(listOf, item);
        if (owner == null) {
          continue;
        }
        steps.computeIfAbsent(owner, k -> new ArrayList<>()).add(item);
        stepOwner.put(item, owner);
        String stem =
            listField != null && listField.name != null
                ? listField.name
                : listPath.substring(listPath.lastIndexOf('/') + 1);
        stepId.put(
            item,
            SpecSectionId.effectiveListItemSectionId(
                doc.itemSectionId(item),
                listField == null ? null : listField.sectionIdPattern,
                i + 1,
                stem));
      }
    }

    java.util.function.BiFunction<String, String, String> formPath =
        (item, field) -> item + "/" + refl.fieldSegment(formWith(itemClass.get(item), field).form);
    java.util.function.BiFunction<String, String, String> value =
        (item, field) -> {
          FormWith f = formWith(itemClass.get(item), field);
          if (f == null) {
            return "";
          }
          String raw = doc.formField(item + "/" + refl.fieldSegment(f.form), field);
          return SpecReviewAnnotations.applyInlineMarksText(raw == null ? "" : raw, false).trim();
        };

    List<SpecValidationError> errors = new ArrayList<>();

    // 1. The step numbers of each use case run 1 … n.
    for (String owner : new TreeSet<>(steps.keySet())) {
      List<String> list = steps.get(owner);
      List<String> numbers = new ArrayList<>();
      for (String s : list) {
        numbers.add(value.apply(s, "stepNumber"));
      }
      for (int i = 0; i < list.size(); i++) {
        if (numbers.get(i).equals(String.valueOf(i + 1))) {
          continue;
        }
        List<String> shown = new ArrayList<>();
        for (String n : numbers) {
          shown.add(n.isEmpty() ? "?" : n);
        }
        errors.add(
            new SpecValidationError(
                formPath.apply(list.get(i), "stepNumber"),
                SpecValidationCode.USE_CASE_STEP_NUMBERING,
                "step "
                    + (i + 1)
                    + " of the use case is numbered \""
                    + numbers.get(i)
                    + "\"; the steps are numbered "
                    + String.join(", ", shown)
                    + ", not 1 … "
                    + list.size()));
        break;
      }
    }

    // 2–4. Each extension's label, branch and resume steps, and return.
    Map<String, Map<String, String>> labels = new HashMap<>();
    for (String ext : extensions) {
      String owner = nearestItem(listOf, ext);
      List<String> ownSteps = owner == null ? null : steps.get(owner);
      java.util.function.Function<String, String> resolve =
          id -> {
            if (ownSteps != null) {
              for (String s : ownSteps) {
                if (id.equals(stepId.get(s))) {
                  return s;
                }
              }
            }
            return null;
          };
      java.util.function.Predicate<String> elsewhere =
          id -> {
            for (Map.Entry<String, String> e : stepId.entrySet()) {
              if (e.getValue().equals(id)
                  && !java.util.Objects.equals(stepOwner.get(e.getKey()), owner)) {
                return true;
              }
            }
            return false;
          };

      String branch = value.apply(ext, "branchPoint");
      String branchStep = branch.isEmpty() ? null : resolve.apply(branch);
      List<String[]> targets = new ArrayList<>();
      if (!branch.isEmpty()) {
        targets.add(new String[] {"branch", branch, formPath.apply(ext, "branchPoint")});
      }
      FormWith resumeForm = formWith(itemClass.get(ext), "resumeStep");
      String resume = resumeForm == null ? "" : value.apply(ext, "resumeStep");
      if (!resume.isEmpty()) {
        targets.add(new String[] {"resume", resume, formPath.apply(ext, "resumeStep")});
      }
      for (String[] t : targets) {
        if (resolve.apply(t[1]) == null && elsewhere.test(t[1])) {
          errors.add(
              new SpecValidationError(
                  t[2],
                  SpecValidationCode.EXTENSION_TARGET_FOREIGN,
                  "the " + t[0] + " step " + t[1] + " is a step of another use case, not of "
                      + "this one"));
        }
      }

      // The label names the branch step's number, once per use case.
      String rawHeadline = doc.headline(ext);
      String headline =
          SpecReviewAnnotations.applyInlineMarksText(
                  rawHeadline == null ? "" : rawHeadline, false)
              .trim();
      String word = headline.split("\\s+", -1)[0];
      java.util.regex.Matcher m = EXTENSION_LABEL.matcher(word);
      if (m.find()) {
        Map<String, String> seen =
            labels.computeIfAbsent(owner == null ? "" : owner, k -> new HashMap<>());
        String first = seen.get(word);
        if (first != null) {
          errors.add(
              new SpecValidationError(
                  ext,
                  SpecValidationCode.EXTENSION_LABEL_MISMATCH,
                  "the label " + word + " is used by " + first + " too"));
        } else {
          seen.put(word, ext);
        }
        if (branchStep != null) {
          String number = value.apply(branchStep, "stepNumber");
          if (!number.isEmpty() && !number.equals(m.group(1))) {
            errors.add(
                new SpecValidationError(
                    ext,
                    SpecValidationCode.EXTENSION_LABEL_MISMATCH,
                    "the label "
                        + word
                        + " names step "
                        + m.group(1)
                        + ", but the branch step "
                        + branch
                        + " is step "
                        + number));
          }
        }
      }

      // A resuming extension names its resume step; no other one does.
      String returnKind = value.apply(ext, "returnKind");
      if (resumeForm == null || returnKind.isEmpty()) {
        continue;
      }
      boolean resumes = returnKind.equals("resumeAtStep");
      if (resumes && resume.isEmpty()) {
        errors.add(
            new SpecValidationError(
                formPath.apply(ext, "resumeStep"),
                SpecValidationCode.RESUME_STEP_MISSING,
                "the extension resumes at a step but names no resume step"));
      } else if (!resumes && !resume.isEmpty()) {
        errors.add(
            new SpecValidationError(
                formPath.apply(ext, "resumeStep"),
                SpecValidationCode.RESUME_STEP_MISSING,
                "the extension does not resume ("
                    + returnKind
                    + ") but names the resume step "
                    + resume));
      }
    }
    return errors;
  }
}
