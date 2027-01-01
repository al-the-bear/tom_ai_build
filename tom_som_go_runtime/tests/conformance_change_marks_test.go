package tests

// The release-change-marks tier of the conformance corpus (SOM §11.9.3
// *Release change marks*, SOM §11.9.5, SOM §11.9.6, SOM §11.2 `changes`): the
// two case files the Dart reference (`change_mark_case_runner.dart`) builds,
// replayed as it replays them:
//
//   - `release_mark_cases.json` — the notation read: the change-item token
//     parsed, listed, validated, never decided in a review; log
//     `golden/release_marks/go.log`;
//   - `change_write_cases.json` — the write path (SpecChangeWriter,
//     ChangeMarkText, SpecChangeModeOf) and the writers on it; log
//     `golden/change_write/go.log`.
//
// Every case's outcome is compared with its `expect` (compact JSON, key order
// included), and each log against the committed `go.log` and byte for byte
// against `dart.log`. `UPDATE_CHANGE_MARKS=1` rewrites both `go.log` files.

import (
	"errors"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const (
	cmSbpFile = "change_marks/change_marks.sbp.tomspecs.yaml"
	cmPrmFile = "release/release.prm.tomspecs.yaml"
)

type cmCtx struct {
	t       *testing.T
	model   *som.SpecModel
	schemas *som.SpecSchemaResolver
	trees   map[string]*som.SomMetaTree
}

func (x *cmCtx) tree(rootType string) *som.SomMetaTree {
	if tr, ok := x.trees[rootType]; ok {
		return tr
	}
	tr, err := som.BuildSomMetaTree(x.model, rootType)
	if err != nil {
		x.t.Fatalf("meta tree %s: %v", rootType, err)
	}
	x.trees[rootType] = tr
	return tr
}

// rootOf is the root type of the YAML text: the root whose `<id> <type>:` key
// it holds at a line's start.
func (x *cmCtx) rootOf(text string) string {
	for _, r := range x.model.Roots {
		key := r.SectionID + " " + r.Type + ":"
		for _, line := range strings.Split(text, "\n") {
			if strings.HasPrefix(strings.TrimLeft(line, " \t"), key) {
				return r.Type
			}
		}
	}
	x.t.Fatalf("no root of the model")
	return ""
}

// load is the document of the corpus file file with edits applied.
func (x *cmCtx) load(file string, edits interface{}) *som.SpecDocument {
	text := readCorpus(x.t, file)
	doc, err := som.FromYaml(text, x.tree(x.rootOf(text)))
	if err != nil {
		x.t.Fatalf("%s: %v", file, err)
	}
	doc.SetEmbeddedBinding(nil)
	for _, e := range clList(edits) {
		p := clStr(e, "path")
		switch op := clStr(e, "op"); op {
		case "content":
			doc.SetContent(p, clStr(e, "value"))
		case "formField":
			doc.SetFormField(p, clStr(e, "field"), clStr(e, "value"))
		case "headline":
			doc.SetHeadline(p, clStr(e, "value"))
		case "changes":
			doc.SetChanges(p, clStrList(clGet(e, "value")))
		case "embedded":
			if err := doc.SetEmbedded(p, clGet(e, "value"), x.model, x.schemas); err != nil {
				x.t.Fatalf("edit embedded %s: %v", p, err)
			}
		case "removeItem":
			doc.RemoveListItem(p)
		default:
			x.t.Fatalf("unknown edit %s", op)
		}
	}
	return doc
}

// cmStores are the store entries of doc, flattened (`content|<path>`, ...).
func cmStores(doc *som.SpecDocument) map[string]string {
	out := map[string]string{}
	for _, p := range doc.ContentPaths() {
		out["content|"+p] = doc.ContentOr(p)
	}
	for _, p := range doc.FormPaths() {
		for _, f := range doc.FormFieldNames(p) {
			out["forms|"+p+"|"+f] = doc.FormFieldOr(p, f)
		}
	}
	for _, p := range doc.HeadlinePaths() {
		out["headlines|"+p] = doc.HeadlineOr(p)
	}
	for _, p := range doc.ListPaths() {
		var parts []string
		for _, i := range doc.ListItems(p) {
			if id, ok := doc.ItemSectionID(i); ok {
				parts = append(parts, i+"="+id)
			} else {
				parts = append(parts, i)
			}
		}
		out["lists|"+p] = strings.Join(parts, ",")
	}
	for _, p := range doc.CodeSpecPaths() {
		out["codeSpecs|"+p] = doc.CodeSpecOr(p)
	}
	for _, p := range doc.UnitsPaths() {
		out["units|"+p] = doc.UnitsOr(p)
	}
	for _, p := range doc.ChangesPaths() {
		ids, _ := doc.Changes(p)
		out["changes|"+p] = som.JoinChanges(ids)
	}
	return out
}

// cmDiff is the entries after changed against before, `[key, before, after]`.
func cmDiff(before map[string]string, after *som.SpecDocument) []interface{} {
	now := cmStores(after)
	keys := map[string]bool{}
	for k := range before {
		keys[k] = true
	}
	for k := range now {
		keys[k] = true
	}
	sorted := make([]string, 0, len(keys))
	for k := range keys {
		sorted = append(sorted, k)
	}
	sort.Strings(sorted)
	rows := []interface{}{}
	for _, k := range sorted {
		b, hb := before[k]
		a, ha := now[k]
		if hb == ha && (!hb || a == b) {
			continue
		}
		rows = append(rows, []interface{}{k, clOptStr(b, hb), clOptStr(a, ha)})
	}
	return rows
}

// cmRefusal is the outcome of an operation that answered err.
func cmRefusal(err error) *som.YamlMap {
	var refusal *som.SpecChangeRefusal
	var annotation *som.SpecReviewAnnotationError
	var embedded *som.SpecEmbeddedException
	switch {
	case errors.As(err, &refusal):
		return clObj("refused", cmRefusalJSON(refusal))
	case errors.As(err, &annotation):
		return clObj("error", annotation.Message)
	case errors.As(err, &embedded):
		return clObj("error", embedded.Code+": "+embedded.Message)
	}
	return clObj("error", err.Error())
}

func cmRefusalJSON(r *som.SpecChangeRefusal) *som.YamlMap {
	return clObj("code", string(r.Code), "path", clPtr(r.Path), "field", clPtr(r.Field), "message", r.Message)
}

func cmContext(co interface{}) som.SpecChangeContext {
	return som.SpecChangeContext{
		ChangeItems: clStrList(clGet(co, "changeItems")),
		Author:      clStr(co, "author"),
		At:          clStr(co, "at"),
	}
}

func cmStrs(items []string) []interface{} {
	if items == nil {
		return []interface{}{}
	}
	return clStrs(items)
}

func cmVotes(votes []som.SpecMarkVote) []interface{} {
	out := []interface{}{}
	for _, v := range votes {
		out = append(out, clObj("member", v.Member, "vote", string(v.Vote)))
	}
	return out
}

// cmEntry is a mark entry's team JSON form, in the runtimes' key order.
func cmEntry(e som.SpecMarkEntry) *som.YamlMap {
	out := clObj("id", e.ID, "path", e.Path, "field", clPtr(e.Field), "line", e.Line,
		"markKind", string(e.MarkKind), "oldText", e.OldText, "newText", e.NewText,
		"comment", clPtr(e.Comment), "markup", e.Markup, "context", e.Context)
	if e.ReleaseChange {
		out.Set("kind", "change")
		out.Set("changeItems", cmStrs(e.ChangeItems))
	}
	if e.QuotedChange != nil {
		q := e.QuotedChange
		out.Set("quotedChange", clObj("kind", q["kind"], "oldText", q["oldText"], "newText", q["newText"],
			"outcome", q["outcome"]))
	}
	if e.CommentID != nil {
		out.Set("commentId", *e.CommentID)
	}
	if e.ChangeID != nil {
		out.Set("changeId", *e.ChangeID)
	}
	if e.ChangedAt != nil {
		out.Set("changedAt", *e.ChangedAt)
	}
	out.Set("authors", cmStrs(e.Authors))
	out.Set("votes", cmVotes(e.Votes))
	return out
}

// cmMarkAnnotation is a mark annotation's team JSON form.
func cmMarkAnnotation(a som.SpecReviewAnnotation) *som.YamlMap {
	kind := "mark"
	if a.ReleaseChange {
		kind = "change"
	}
	out := clObj("kind", kind, "path", a.Path, "field", clPtr(a.Field), "line", a.Line,
		"markKind", string(a.MarkKind), "text", a.Text, "newText", clPtr(a.NewText), "comment", clPtr(a.Comment))
	if a.ReleaseChange {
		out.Set("changeItems", cmStrs(a.ChangeItems))
	}
	if a.ChangedAt != nil {
		out.Set("changedAt", *a.ChangedAt)
	}
	out.Set("authors", cmStrs(a.Authors))
	out.Set("votes", cmVotes(a.Votes))
	return out
}

// cmReport is a mark report's team JSON form.
func cmReport(r som.SpecMarkReport) *som.YamlMap {
	applied := []interface{}{}
	for _, o := range r.Applied {
		applied = append(applied, clObj("id", o.ID, "path", o.Path, "field", clPtr(o.Field), "line", o.Line,
			"markKind", string(o.MarkKind), "decision", string(o.Decision), "markup", o.Markup, "result", o.Result))
	}
	malformed := []interface{}{}
	for _, m := range r.Malformed {
		malformed = append(malformed, clObj("path", m.Path, "field", clPtr(m.Field), "line", m.Line, "issue", m.Issue))
	}
	out := clObj("applied", applied, "malformed", malformed)
	if r.Conflicts != nil {
		conflicts := []interface{}{}
		for _, c := range r.Conflicts {
			conflicts = append(conflicts, clObj("id", c.ID, "path", c.Path, "field", clPtr(c.Field), "line", c.Line,
				"decision", c.Decision, "result", c.Result))
		}
		out.Set("conflicts", conflicts)
	}
	if len(r.Refused) > 0 {
		refused := []interface{}{}
		for _, x := range r.Refused {
			refused = append(refused, clObj("path", x.Path, "code", x.Code, "message", x.Message))
		}
		out.Set("refused", refused)
	}
	if len(r.Skipped) > 0 {
		skipped := []interface{}{}
		for _, s := range r.Skipped {
			skipped = append(skipped, clObj("id", s.ID, "path", s.Path, "field", clPtr(s.Field), "line", s.Line,
				"markKind", string(s.MarkKind), "changeItems", cmStrs(s.ChangeItems), "markup", s.Markup,
				"reason", s.Reason))
		}
		out.Set("skipped", skipped)
	}
	return out
}

func cmMarked(c som.SpecMarkedChange) *som.YamlMap {
	return clObj("text", c.Text, "exact", c.Exact)
}

func cmChangeMarked(t som.SpecChangeMarkedText) *som.YamlMap {
	return clObj("text", t.Text, "exact", t.Exact, "changed", t.Changed, "refusedMark", clPtr(t.RefusedMark))
}

func cmMarks(api *som.SpecReviewAnnotations) []interface{} {
	out := []interface{}{}
	for _, m := range api.ListMarks("") {
		out = append(out, cmEntry(m))
	}
	return out
}

func cmField(v interface{}) string {
	return clFieldOpt(v, "")
}

// runReleaseMarkCase is the outcome of case c of `release_mark_cases.json`.
func runReleaseMarkCase(c interface{}, x *cmCtx) *som.YamlMap {
	switch kind := clStr(c, "kind"); kind {
	case "text":
		v := clStr(c, "value")
		var text string
		switch op := clStr(c, "op"); op {
		case "acceptAll":
			text = som.DecideAllMarksText(v, true)
		case "rejectAll":
			text = som.DecideAllMarksText(v, false)
		case "applyAccept":
			text = som.ApplyInlineMarksText(v, true)
		case "applyReject":
			text = som.ApplyInlineMarksText(v, false)
		case "applyAcceptSkip":
			text = som.ApplyInlineMarksTextSkipping(v, true, true)
		case "strip":
			text = som.StripAnnotationsText(v)
		case "acceptRelease":
			text = som.AcceptReleaseChangesText(v)
		case "rejectRelease":
			text = som.RejectReleaseChangesText(v)
		case "releaseClean":
			text = som.ReleaseCleanText(v)
		case "removeBlocks":
			text = som.RemoveAnnotationBlocksText(v)
		default:
			x.t.Fatalf("unknown op %s", op)
		}
		return clObj("text", text, "hasReleaseChanges", som.HasReleaseChangeMarks(v))
	case "list":
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		api := som.NewSpecReviewAnnotations(d, "SBP")
		annotations := []interface{}{}
		for _, a := range api.List() {
			if a.Kind == som.SpecReviewAnnotationKindMark {
				annotations = append(annotations, cmMarkAnnotation(a))
			}
		}
		n := api.Counts()
		return clObj("marks", cmMarks(api), "annotations", annotations,
			"counts", clObj("questions", n.Questions, "openQuestions", n.OpenQuestions,
				"answeredQuestions", n.AnsweredQuestions, "comments", n.Comments, "marks", n.Marks))
	case "roundTrip":
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		tree := x.tree("D00SolutionBlueprint")
		yaml, err := som.EncodeYaml(d, tree, "")
		if err != nil {
			x.t.Fatalf("encode: %v", err)
		}
		markdown, err := d.ToMarkdown(x.model, "D00SolutionBlueprint")
		if err != nil {
			x.t.Fatalf("markdown: %v", err)
		}
		back, err := som.SpecDocumentFromMarkdown(markdown, x.model)
		if err != nil {
			x.t.Fatalf("parse: %v", err)
		}
		again, err := som.EncodeYaml(back.Document, tree, "")
		if err != nil {
			x.t.Fatalf("encode: %v", err)
		}
		return clObj("yaml", yaml, "markdown", markdown, "again", again == yaml)
	case "validate":
		codes := map[string]bool{"annotationMalformed": true, "changeTokenWithoutMark": true,
			"changeTokenMalformed": true, "changeItemInvalid": true, "changesMalformed": true,
			"embeddedSchema": true, "embeddedParse": true}
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		d.SetEmbeddedBinding(som.NewSpecEmbeddedBinding(x.model, nil))
		errs := []interface{}{}
		for _, e := range som.ValidateDocumentWithSchemas(x.model, d, x.schemas) {
			if codes[e.Code] {
				errs = append(errs, clObj("path", e.Path, "code", e.Code, "message", e.Message))
			}
		}
		return clObj("errors", errs)
	case "decide":
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		before := cmStores(d)
		api := som.NewSpecReviewAnnotations(d, "")
		if co := clGet(c, "context"); co != nil {
			writer, err := som.NewSpecChangeWriter(d, cmContext(co), x.model, x.schemas, nil)
			if err != nil {
				x.t.Fatalf("writer: %v", err)
			}
			api.ChangeWriter = writer
		}
		var outcome *som.YamlMap
		var report som.SpecMarkReport
		var err error
		switch op := clStr(c, "op"); op {
		case "acceptAll":
			report, err = api.AcceptAllMarksChecked(clStr(c, "path"))
		case "rejectAll":
			report = api.RejectAllMarks(clStr(c, "path"))
		case "removeAll":
			report, err = api.RemoveAllAnnotations()
		case "decideMarks":
			decisions := map[string]som.SpecMarkDecision{}
			ds, _ := clGet(c, "decisions").(*som.YamlMap)
			for _, k := range ds.Keys() {
				decisions[k] = som.SpecMarkDecision(clDart(ds.GetOr(k)))
			}
			report, err = api.DecideMarks(decisions, api.Revision())
		case "applyMark":
			err = api.ApplyMark(clStr(c, "path"), clStr(c, "field"), clInt(c, "index"), clBool(c, "accept"))
		default:
			x.t.Fatalf("unknown op %s", op)
		}
		if err != nil {
			outcome = cmRefusal(err)
		} else {
			outcome = clObj("report", cmReport(report))
		}
		outcome.Set("diff", cmDiff(before, d))
		return outcome
	case "propose":
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		api := som.NewSpecReviewAnnotations(d, "")
		var outcome *som.YamlMap
		result, err := api.SetMarked(clStr(c, "path"), clStr(c, "field"), clStr(c, "text"), clStr(c, "author"),
			clStr(c, "at"))
		if err != nil {
			outcome = cmRefusal(err)
		} else {
			outcome = clObj("result", cmMarked(result))
		}
		outcome.Set("marks", cmMarks(api))
		return outcome
	default:
		x.t.Fatalf("unknown case kind %s", kind)
	}
	return nil
}

// cmWriterOp applies the writer op op with w (nil: the document plainly) to d.
func cmWriterOp(op interface{}, d *som.SpecDocument, w *som.SpecChangeWriter, x *cmCtx) *som.YamlMap {
	p := clStr(op, "path")
	result := func(r som.SpecChangeMarkedText, err error) *som.YamlMap {
		if err != nil {
			return cmRefusal(err)
		}
		return clObj("result", cmChangeMarked(r))
	}
	switch name := clStr(op, "op"); name {
	case "setContent":
		if w == nil {
			if err := d.SetContent(p, clStr(op, "text")); err != nil {
				return cmRefusal(err)
			}
			return clObj("plain", d.ContentOr(p))
		}
		return result(w.SetContent(p, clStr(op, "text")))
	case "setFormField":
		field := clStr(op, "field")
		if w == nil {
			d.SetFormField(p, field, clStr(op, "text"))
			return clObj("plain", d.FormFieldOr(p, field))
		}
		return result(w.SetFormField(p, field, clStr(op, "text")))
	case "setHeadline":
		if w == nil {
			d.SetHeadline(p, clStr(op, "text"))
			return clObj("plain", d.HeadlineOr(p))
		}
		return result(w.SetHeadline(p, clStr(op, "text")))
	case "markAgainst":
		return result(w.MarkAgainst(p, clStr(op, "field"), clStr(op, "earlier")))
	case "addListItem":
		id := clStr(op, "sectionId")
		var item string
		var err error
		switch {
		case w != nil:
			item, err = w.AddListItem(p, id)
		case id != "":
			item, err = d.AddListItemWithSectionID(p, id)
		default:
			item = d.AddListItem(p)
		}
		if err != nil {
			return cmRefusal(err)
		}
		return clObj("path", item)
	case "removeListItem":
		if w == nil {
			return clObj("ok", d.RemoveListItem(p))
		}
		return clObj("ok", w.RemoveListItem(p))
	case "moveListItem":
		var move *som.SpecListItemMove
		var err error
		if w == nil {
			move, err = d.MoveListItem(x.model, p, clInt(op, "toIndex"), clStr(op, "toList"))
		} else {
			move, err = w.MoveListItem(x.model, p, clInt(op, "toIndex"), clStr(op, "toList"))
		}
		if err != nil {
			return cmRefusal(err)
		}
		return clObj("path", move.Path)
	case "setItemSectionId":
		var err error
		if w == nil {
			err = d.SetItemSectionID(p, clStr(op, "sectionId"))
		} else {
			err = w.SetItemSectionID(p, clStr(op, "sectionId"))
		}
		if err != nil {
			return cmRefusal(err)
		}
		return clObj("ok", true)
	case "clearSection":
		if w == nil {
			d.RemoveValuesUnder(p)
		} else if err := w.ClearSection(p); err != nil {
			return cmRefusal(err)
		}
		return clObj("ok", true)
	case "setEmbedded":
		var err error
		if w == nil {
			err = d.SetEmbedded(p, clGet(op, "value"), x.model, x.schemas)
		} else {
			err = w.SetEmbedded(p, clGet(op, "value"))
		}
		if err != nil {
			return cmRefusal(err)
		}
		return clObj("text", d.ContentOr(p))
	default:
		x.t.Fatalf("unknown op %s", name)
	}
	return nil
}

// runChangeWriteCase is the outcome of case c of `change_write_cases.json`.
func runChangeWriteCase(c interface{}, x *cmCtx) *som.YamlMap {
	switch kind := clStr(c, "kind"); kind {
	case "text":
		return cmChangeMarked(som.ChangeMarkText(clStr(c, "current"), clStr(c, "text"),
			clStrList(clGet(c, "changeItems")), clStr(c, "author"), clStr(c, "at"), false))
	case "mode":
		prm := x.load(cmPrmFile, clGet(c, "prmEdits"))
		release, err := som.SpecReleaseOfPrm(x.model, prm)
		if err != nil {
			x.t.Fatalf("release: %v", err)
		}
		mode, err := som.SpecChangeModeOf(release, clBool(c, "allowReleased"))
		var refusal *som.SpecChangeRefusal
		if errors.As(err, &refusal) {
			return clObj("refused", cmRefusalJSON(refusal))
		}
		return clObj("mode", string(mode))
	case "writer":
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		before := cmStores(d)
		var w *som.SpecChangeWriter
		var err error
		co := clGet(c, "context")
		if prm := clGet(c, "prm"); prm == nil {
			w, err = som.NewSpecChangeWriter(d, cmContext(co), x.model, x.schemas, nil)
		} else {
			release, rerr := som.SpecReleaseOfPrm(x.model, x.load(cmPrmFile, clGet(prm, "edits")))
			if rerr != nil {
				x.t.Fatalf("release: %v", rerr)
			}
			var context *som.SpecChangeContext
			if co != nil {
				cx := cmContext(co)
				context = &cx
			}
			w, err = som.NewSpecChangeWriterForRelease(d, release, context, clBool(prm, "allowReleased"),
				x.model, x.schemas)
		}
		var refusal *som.SpecChangeRefusal
		if errors.As(err, &refusal) {
			return clObj("writer", "refused", "refused", cmRefusalJSON(refusal), "outcomes", []interface{}{},
				"diff", []interface{}{})
		}
		if err != nil {
			x.t.Fatalf("writer: %v", err)
		}
		state := "plain"
		if w != nil {
			state = "marked"
		}
		outcomes := []interface{}{}
		for _, op := range clList(clGet(c, "ops")) {
			outcomes = append(outcomes, cmWriterOp(op, d, w, x))
		}
		return clObj("writer", state, "outcomes", outcomes, "diff", cmDiff(before, d))
	case "editor":
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		before := cmStores(d)
		writer, err := som.NewSpecChangeWriter(d, cmContext(clGet(c, "context")), x.model, x.schemas, nil)
		if err != nil {
			x.t.Fatalf("writer: %v", err)
		}
		editor := som.NewSpecEditorForModel(d, x.model)
		editor.Schemas = x.schemas
		editor.Changes = writer
		outcomes := []interface{}{}
		for _, op := range clList(clGet(c, "ops")) {
			p := clStr(op, "path")
			var outcome *som.YamlMap
			var err error
			switch name := clStr(op, "op"); name {
			case "setValue":
				err = editor.SetValue(p, clGet(op, "value"))
				outcome = clObj("ok", true)
			case "setFormValue":
				err = editor.SetFormValue(p, clStr(op, "field"), clGet(op, "value"))
				outcome = clObj("ok", true)
			case "setHeadline":
				err = editor.SetHeadline(p, clStr(op, "value"))
				outcome = clObj("ok", true)
			case "addListItem":
				var item string
				item, err = editor.AddListItem(p, clStr(op, "sectionId"), 0, 0)
				outcome = clObj("path", item)
			case "removeListItem":
				outcome = clObj("ok", editor.RemoveListItem(p))
			case "moveListItem":
				var move *som.SpecListItemMove
				move, err = editor.MoveListItem(p, clInt(op, "toIndex"), clStr(op, "toList"))
				if err == nil {
					outcome = clObj("path", move.Path)
				}
			case "clearSection":
				err = editor.ClearSection(p)
				outcome = clObj("ok", true)
			default:
				x.t.Fatalf("unknown op %s", name)
			}
			if err != nil {
				outcome = cmRefusal(err)
			}
			outcomes = append(outcomes, outcome)
		}
		return clObj("outcomes", outcomes, "diff", cmDiff(before, d))
	case "annotations":
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		before := cmStores(d)
		writer, err := som.NewSpecChangeWriter(d, cmContext(clGet(c, "context")), x.model, x.schemas, nil)
		if err != nil {
			x.t.Fatalf("writer: %v", err)
		}
		api := som.NewSpecReviewAnnotations(d, "")
		api.ChangeWriter = writer
		outcomes := []interface{}{}
		for _, op := range clList(clGet(c, "ops")) {
			var r som.SpecMarkedChange
			if clStr(op, "op") == "setMarked" {
				r, err = api.SetMarked(clStr(op, "path"), clStr(op, "field"), clStr(op, "text"), "", "")
			} else {
				r, err = api.MarkAgainst(clStr(op, "path"), clStr(op, "field"), clStr(op, "earlier"), "", "")
			}
			if err != nil {
				outcomes = append(outcomes, cmRefusal(err))
			} else {
				outcomes = append(outcomes, clObj("result", cmMarked(r)))
			}
		}
		return clObj("outcomes", outcomes, "diff", cmDiff(before, d))
	case "adopt":
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		before := cmStores(d)
		view := som.SpecReleaseView(d, x.model, nil)
		after := som.NewSpecDocument()
		after.LoadJSON(view.ToJSON())
		for _, op := range clList(clGet(c, "viewOps")) {
			cmWriterOp(op, after, nil, x)
		}
		renamed := map[string]string{}
		if r, ok := clGet(c, "renamed").(*som.YamlMap); ok {
			for _, k := range r.Keys() {
				renamed[k] = clDart(r.GetOr(k))
			}
		}
		outcome := som.NewYamlMap()
		writer, err := som.NewSpecChangeWriter(d, cmContext(clGet(c, "context")), x.model, x.schemas, nil)
		if err == nil {
			err = writer.Adopt(after, view, renamed)
		}
		var refusal *som.SpecChangeRefusal
		if errors.As(err, &refusal) {
			outcome.Set("refused", cmRefusalJSON(refusal))
		} else if err != nil {
			x.t.Fatalf("adopt: %v", err)
		}
		outcome.Set("diff", cmDiff(before, d))
		return outcome
	case "stripMerge":
		// A readable rendition of the document (the switches of the case),
		// edited with `readableEdits` and merged back: with `context` as a
		// release in work, without one plainly.
		d := x.load(clStr(c, "document"), clGet(c, "edits"))
		before := cmStores(d)
		o, err := som.SpecStripOptionsFromNames(clStrList(clGet(c, "drop")), clStrList(clGet(c, "unmark")),
			clStrList(clGet(c, "appendix")), clBool(c, "appendixReferences"), clBool(c, "headingDivs"))
		if err != nil {
			x.t.Fatalf("stripMerge options: %v", err)
		}
		readable := som.SpecDocumentStrip{}.Strip(d, o, som.SpecDocumentStripOptions{Model: x.model}).Readable
		var edits [][]string
		for _, e := range clList(clGet(c, "readableEdits")) {
			edits = append(edits, clStrList(e))
		}
		edited, err := stripMergeApplyEdits(readable, edits)
		if err != nil {
			x.t.Fatalf("stripMerge edits: %v", err)
		}
		opts := som.SpecStripMergeOptions{Model: x.model}
		if co := clGet(c, "context"); co != nil {
			ctx := cmContext(co)
			opts.Changes = &ctx
		}
		r, err := som.SpecStripMerge{}.Merge(d, edited, opts)
		if err != nil {
			x.t.Fatalf("stripMerge: %v", err)
		}
		after := d
		if r.Document != nil {
			after = r.Document
		}
		return clObj("exitCode", r.ExitCode(), "report", cmStrs(r.Report()), "diff", cmDiff(before, after))
	case "renameId":
		edits := clGet(c, "edits")
		var docs []som.SpecNamedDocument
		var befores []map[string]string
		for _, file := range []string{cmSbpFile, cmPrmFile} {
			name := file[strings.LastIndexByte(file, '/')+1:]
			doc := x.load(file, clGet(edits, name))
			docs = append(docs, som.SpecNamedDocument{Name: name, Document: doc})
			befores = append(befores, cmStores(doc))
		}
		set, err := som.NewSpecDocumentSet(x.model, docs)
		if err != nil {
			x.t.Fatalf("set: %v", err)
		}
		co := cmContext(clGet(c, "context"))
		changes, err := som.RenameIDInRelease(set, clStr(c, "from"), clStr(c, "to"), &co)
		if err != nil {
			x.t.Fatalf("renameId: %v", err)
		}
		diffs := som.NewYamlMap()
		for i, e := range docs {
			diffs.Set(e.Name, cmDiff(befores[i], set.Get(e.Name)))
		}
		cjs := []interface{}{}
		for _, ch := range changes {
			o := clObj("document", ch.Document, "path", ch.Path)
			if ch.Field != "" {
				o.Set("field", ch.Field)
			}
			o.Set("kind", ch.Kind)
			o.Set("old", ch.OldValue)
			o.Set("new", ch.NewValue)
			cjs = append(cjs, o)
		}
		return clObj("changes", cjs, "diffs", diffs)
	default:
		x.t.Fatalf("unknown case kind %s", kind)
	}
	return nil
}

// clFieldOpt is a log field: `-` for null, a string escaped, a boolean or
// integer as it is, anything else as compact JSON.
func clFieldOpt(v interface{}, _ string) string {
	switch t := v.(type) {
	case nil:
		return "-"
	case string:
		return clEsc(t)
	case bool:
		return strconv.FormatBool(t)
	case int:
		return strconv.Itoa(t)
	}
	return clText(v)
}

// cmLog is the log of cases (of the file file), as `changeMarksLog` of the
// Dart runner writes it.
func cmLog(file string, cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(line string) { b.WriteString(line + "\n") }
	w("# TomSpecs SOM release change marks — corpus/" + file + ".")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		w("CASE\t" + strconv.Itoa(i) + "\t" + clStr(c, "kind") + "\t" + clEsc(clStr(c, "name")))
		e := outcomes[i]
		if e == nil {
			continue
		}
		for _, key := range e.Keys() {
			value := e.GetOr(key)
			switch key {
			case "diff":
				rows := clList(value)
				for _, r := range rows {
					row := clList(r)
					w("DIFF\t" + cmField(row[0]) + "\t" + cmField(row[1]) + "\t" + cmField(row[2]))
				}
				w("DIFFS\t" + strconv.Itoa(len(rows)))
			case "outcomes":
				for _, o := range clList(value) {
					w("OUTCOME\t" + clText(o))
				}
			case "diffs":
				m, _ := value.(*som.YamlMap)
				for _, name := range m.Keys() {
					for _, r := range clList(m.GetOr(name)) {
						row := clList(r)
						w("DIFF\t" + name + "\t" + cmField(row[0]) + "\t" + cmField(row[1]) + "\t" + cmField(row[2]))
					}
				}
			default:
				w(key + "\t" + cmField(value))
			}
		}
	}
	return b.String()
}

func cmRunFile(t *testing.T, c *checker, file, golden, prefix string,
	run func(interface{}, *cmCtx) *som.YamlMap) {
	data := clReadCases(t, file)
	corpus, err := filepath.Abs(corpusRel)
	if err != nil {
		t.Fatalf("corpus dir: %v", err)
	}
	x := &cmCtx{
		t:       t,
		model:   clLoadModel(t, clStr(data, "model")),
		schemas: som.NewSpecSchemaResolver([]string{filepath.Join(corpus, "change_schemas")}, corpus, nil),
		trees:   map[string]*som.SomMetaTree{},
	}
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		name := prefix + "." + clStr(cc, "name")
		outcome := run(cc, x)
		outcomes[i] = outcome
		got, want := clText(outcome), clText(clGet(cc, "expect"))
		c.check(name, got == want, "got "+got+" want "+want)
	}
	clCheckLog(c, prefix, golden, cmLog(file, cases, outcomes), "UPDATE_CHANGE_MARKS")
}

// TestConformanceReleaseChangeMarks replays release_mark_cases.json and
// change_write_cases.json.
func TestConformanceReleaseChangeMarks(t *testing.T) {
	c := &checker{t: t}
	cmRunFile(t, c, "release_mark_cases.json", "release_marks", "releaseMarks", runReleaseMarkCase)
	cmRunFile(t, c, "change_write_cases.json", "change_write", "changeWrite", runChangeWriteCase)
	c.finish()
}
