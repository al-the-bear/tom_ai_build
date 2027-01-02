package somruntime

// spec_change_mode.go — whether the writes of a release are marked
// (SpecChangeModeOf), the release a `PRM` records (SpecReleaseOfPrm), and the
// writer of a document in a release (NewSpecChangeWriterForRelease): the
// entry to the write path of spec_change_marks.go.

// SpecChangeModeOf is whether the writes in release are marked: no release →
// plain; status `released` or `withdrawn` → refused (a *SpecChangeRefusal
// `releasedFolder`) unless allowReleased, then plain; status `inWork`, kind
// not `initial`, and a change set with an item → marked; anything else →
// plain.
func SpecChangeModeOf(release *SpecRelease, allowReleased bool) (SpecChangeMode, error) {
	if release == nil {
		return SpecChangeModePlain, nil
	}
	status := release.Release.Status
	if status != nil && (*status == "released" || *status == "withdrawn") {
		if allowReleased {
			return SpecChangeModePlain, nil
		}
		return SpecChangeModePlain, &SpecChangeRefusal{Code: SpecChangeRefusalReleasedFolder,
			Message: "the release " + release.Label() + " is " + *status +
				": its documents are not written (pass allowReleased to write them anyway)"}
	}
	kind := release.Release.Kind
	if status != nil && *status == "inWork" && (kind == nil || *kind != "initial") && len(release.ChangeItems) > 0 {
		return SpecChangeModeMarked, nil
	}
	return SpecChangeModePlain, nil
}

// SpecReleaseOfPrm is the release the release document prm of model
// records, read on its own (ReadSpecRelease of a set holding only it); nil
// when prm is no `PRM`.
func SpecReleaseOfPrm(model *SpecModel, prm *SpecDocument) (*SpecRelease, error) {
	set, err := NewSpecDocumentSet(model, []SpecNamedDocument{{Name: "prm.tomspecs.yaml", Document: chgCopyOf(prm)}})
	if err != nil {
		return nil, err
	}
	return ReadSpecRelease(set)
}

// NewSpecChangeWriterForRelease is the writer for document in release: nil
// when its writes are plain (SpecChangeModeOf), else a writer for context.
// Refused with a *SpecChangeRefusal (`releasedFolder`, and
// `noActiveChangeItems` when the release marks its writes and context is
// nil).
func NewSpecChangeWriterForRelease(document *SpecDocument, release *SpecRelease, context *SpecChangeContext,
	allowReleased bool, model *SpecModel, schemas *SpecSchemaResolver) (*SpecChangeWriter, error) {
	mode, err := SpecChangeModeOf(release, allowReleased)
	if err != nil {
		return nil, err
	}
	if mode == SpecChangeModePlain {
		return nil, nil
	}
	if context == nil {
		return nil, &SpecChangeRefusal{Code: SpecChangeRefusalNoActiveChangeItems,
			Message: "the release " + release.Label() +
				" is in work and marks its changes; name the change items the write serves"}
	}
	return NewSpecChangeWriter(document, *context, model, schemas, nil)
}
