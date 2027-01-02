/* Review annotations in the YAML form behave exactly as in the Markdown
 * rendition (SOM §11.9, §12), included by tests/conformance.cpp:
 * `review_form_cases.json`, replayed as the Dart reference's
 * `_runReviewFormCase` runs it. Each case runs its ops once on the document
 * read from the YAML form of `state` and once on the document read from its
 * Markdown rendition; the result (the YAML side) must equal `expect`, and
 * `sameAsMarkdown` — the Markdown side gave the same results and a rendition
 * equal byte for byte — must be true. A team-round case merges copies built
 * in either form with the runtime's review merge. */

namespace rf {

struct Forms {
  const som::SpecModel& model;
  const som::SomMetaTree& tree;

  std::string yamlOf(const som::SpecDocument& d) const {
    std::string err;
    auto y = som::encodeYaml(d, tree, MODEL_VERSION, &err);
    if (!y.has_value())
      throw std::runtime_error("yaml encode: " + err);
    return *y;
  }

  std::string renditionOf(const som::SpecDocument& d) const {
    return som::markdownExportRoot(model, d, model.roots[0]);
  }

  som::SpecDocument fromYaml(const som::SpecDocument& d) const {
    som::SpecYamlContents contents;
    std::string err;
    if (!som::decodeYaml(yamlOf(d), tree, &contents, &err))
      throw std::runtime_error("yaml decode: " + err);
    return std::move(contents.document);
  }

  som::SpecDocument fromRendition(const som::SpecDocument& d) const {
    som::SpecMarkdownImport r =
        som::SpecDocument::fromMarkdown(renditionOf(d), model);
    if (!r.rejections().empty())
      throw std::runtime_error(
          "the fixture does not read back from its rendition");
    return std::move(r.document);
  }

  som::SpecDocument read(const som::SpecDocument& d, bool yaml) const {
    return yaml ? fromYaml(d) : fromRendition(d);
  }

  /* Applies `ops` to `d` as Dart's `apply` does: setContent / setFormField
   * plainly, runs of the other ops through the annotation-op applier of
   * annotation_cases.json (one SpecReviewAnnotations per run, the corpus
   * clock), flushed in order. Answers the results as a JSON array text. */
  std::string apply(som::SpecDocument& d, const som::JsonRef& ops) const {
    std::vector<som::JsonRef> annotation;
    std::vector<std::string> out;
    auto flush = [&] {
      if (annotation.empty())
        return;
      const std::string now = kCorpusNow;
      som::SpecReviewAnnotations api(d, std::nullopt, [now] { return now; });
      for (const som::JsonRef& op : annotation)
        out.push_back(run_annotation_op(model, tree, api, op, false));
      annotation.clear();
    };
    for (std::size_t i = 0; i < som::jsonArrayLen(ops); i++) {
      som::JsonRef op = som::jsonArrayAt(ops, i);
      const std::string name = som::jsonStrOr(op, "op");
      if (name == "setContent") {
        flush();
        d.setContent(som::jsonStrOr(op, "path"), som::jsonStrOr(op, "text"));
        out.push_back("null");
      } else if (name == "setFormField") {
        flush();
        d.setFormField(som::jsonStrOr(op, "path"), som::jsonStrOr(op, "field"),
                       som::jsonStrOr(op, "text"));
        out.push_back("null");
      } else {
        annotation.push_back(op);
      }
    }
    flush();
    std::string b = "[";
    for (std::size_t i = 0; i < out.size(); i++) {
      if (i > 0)
        b += ",";
      b += out[i];
    }
    return json_text_canon(b + "]");
  }
};

/* One case, as canonical JSON text in the shape of its `expect`. */
static std::string run_case(const Forms& f, const som::JsonRef& kase) {
  const som::DocumentJson state =
      som::documentJsonFromJson(som::jsonGet(kase, "state"));
  som::JsonRef copies = som::jsonGet(kase, "copies");
  if (copies == nullptr || copies->type != som::JsonType::Array) {
    som::JsonRef ops = som::jsonGet(kase, "ops");
    som::SpecDocument y = f.fromYaml(doc_from_state(state));
    som::SpecDocument m = f.fromRendition(doc_from_state(state));
    const std::string ry = f.apply(y, ops);
    const std::string rm = f.apply(m, ops);
    const std::string rendition = f.renditionOf(f.fromYaml(y));
    const bool same = ry == rm && rendition == f.renditionOf(m);
    return json_text_canon(
        "{\"results\":" + ry + ",\"yaml\":" + som::jsonEncodeStr(f.yamlOf(y)) +
        ",\"rendition\":" + som::jsonEncodeStr(rendition) +
        ",\"sameAsMarkdown\":" + (same ? "true" : "false") + "}");
  }

  som::SpecReviewMergeOptions options;
  som::JsonRef team = som::jsonGet(kase, "team");
  for (std::size_t i = 0; i < som::jsonArrayLen(team); i++)
    options.team.push_back(member_from_json(som::jsonArrayAt(team, i)));
  options.date = "2026-11-07";
  options.author = "alice";
  struct Merged {
    std::string rendition, yaml, report;
  };
  auto merge = [&](bool yaml) {
    const som::SpecDocument base = f.read(doc_from_state(state), yaml);
    std::vector<som::SpecReviewedDocument> reviewed;
    for (std::size_t i = 0; i < som::jsonArrayLen(copies); i++) {
      som::JsonRef x = som::jsonArrayAt(copies, i);
      som::SpecDocument d = f.read(doc_from_state(state), yaml);
      f.apply(d, som::jsonGet(x, "ops"));
      // A returned copy arrives as a file in its own form.
      reviewed.push_back({member_from_json(x), f.read(d, yaml)});
    }
    const auto r = som::mergeReviews(f.model, base, reviewed, options);
    return Merged{f.renditionOf(r.merged), f.yamlOf(r.merged),
                  json_text_canon(r.report.toJson())};
  };
  const Merged y = merge(true);
  const Merged m = merge(false);
  const bool same = y.rendition == m.rendition && y.report == m.report;
  return json_text_canon("{\"yaml\":" + som::jsonEncodeStr(y.yaml) +
                         ",\"rendition\":" + som::jsonEncodeStr(y.rendition) +
                         ",\"report\":" + y.report + ",\"sameAsMarkdown\":" +
                         (same ? "true" : "false") + "}");
}

} // namespace rf

static void test_review_form(Checker& c, const som::SpecModel& model,
                             const som::SomMetaTree& tree) {
  som::JsonPtr table = read_json("review_form_cases.json");
  som::JsonRef cases = som::jsonGet(table, "cases");
  c.check("reviewForm.cases", som::jsonArrayLen(cases) > 0,
          "no cases in review_form_cases.json");
  const rf::Forms forms{model, tree};
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef kase = som::jsonArrayAt(cases, i);
    const std::string label =
        "reviewForm[" + som::jsonStrOr(kase, "name") + "]";
    std::string got;
    try {
      got = rf::run_case(forms, kase);
    } catch (const std::exception& e) {
      c.check(label, false, std::string("threw ") + e.what());
      continue;
    }
    std::string err;
    som::JsonPtr parsed = som::jsonParse(got, &err);
    c.check(label + ".sameAsMarkdown",
            parsed != nullptr &&
                som::jsonBoolOr(parsed, "sameAsMarkdown") == true,
            "the YAML and Markdown forms differ");
    const std::string want = json_canon(som::jsonGet(kase, "expect"));
    c.check(label, got == want, byte_diff(label, got, want));
  }
}
