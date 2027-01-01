package somruntime

// spec_list_order.go — the positional numbering of a document's lists, shared
// by the operations that remove, add or reorder list items (DeriveFields,
// Backfill). A port of `tom_som_dart_runtime/lib/src/spec_list_order.dart`
// (and the TypeScript `spec_list_order` module).
//
// A document of record is stored positionally: in its YAML a list item is
// keyed by its section id, and reading it back numbers the items
// `<list>-1 … <list>-n` in their order (SOM §12). In memory an item keeps the
// path it was created at, so after items are removed or added the document
// holds gaps (`…-LST-7` after `-4`), fresh paths (`…-LST-12`) and a sequence
// counter above the item count, and its YAML no longer reads back as itself.
// An operation whose result is written ends with specRenumberLists, so the
// result is the document the file holds. Not exported: the operations use it
// and report its renames.

import (
	"sort"
	"strconv"
	"strings"
)

// specItemID is the section id of the list item at item: its stored id, else
// the id its position gives it under its list's `@SectionIdPattern`.
func specItemID(refl *SpecReflection, doc *SpecDocument, item string) string {
	return setEffectiveItemID(refl, doc, item)
}

// specRenamedPath is path after renamed (old item path → new item path): the
// longest old item path it equals or lies beneath is replaced.
func specRenamedPath(renamed map[string]string, path string) string {
	best := ""
	found := false
	for old := range renamed {
		if path == old || strings.HasPrefix(path, old+"/") {
			if !found || len(old) > len(best) {
				best, found = old, true
			}
		}
	}
	if !found {
		return path
	}
	return renamed[best] + path[len(best):]
}

// specListRename is key after one step's map: the key itself, else the
// nearest of its prefixes ending at a '/' that the map names.
func specListRename(key string, m map[string]string) string {
	if len(m) == 0 {
		return key
	}
	if hit, ok := m[key]; ok {
		return hit
	}
	// The item a key lies beneath is one of its prefixes ending at a '/'.
	for at := strings.Index(key, "/"); at > 0; {
		if to, ok := m[key[:at]]; ok {
			return to + key[at:]
		}
		next := strings.Index(key[at+1:], "/")
		if next < 0 {
			break
		}
		at += 1 + next
	}
	return key
}

func specRenameStore(store map[string]string, m map[string]string) map[string]string {
	if store == nil || len(m) == 0 {
		return store
	}
	out := make(map[string]string, len(store))
	for k, v := range store {
		out[specListRename(k, m)] = v
	}
	return out
}

// specRenumberLists numbers every list of doc positionally — `<list>-1 …
// <list>-n`, its sequence counter n — in one pass over the document's stores,
// every value beneath an item travelling with it. A list named in orders (by
// its path as doc holds it now) takes the order given, which must name each of
// its items once; an anonymous item whose position changes keeps the id its
// old position gave it, stored (as SpecDocument.MoveListItem does). Inner
// lists go first, so an outer rename carries their new paths.
//
// It answers every item path that changed, old → new, composed over the
// nesting; specRenamedPath carries any path through it. Empty when doc was
// positional already, and then doc is left as it is.
func specRenumberLists(model *SpecModel, doc *SpecDocument, orders map[string][]string) map[string]string {
	j := doc.ToJSON()
	lists := j.Lists
	if len(lists) == 0 {
		return map[string]string{}
	}

	// Lists already positional, in their order, with an exact counter: nothing.
	positional := func(lst string, spec ListJson) bool {
		items := spec.Items
		if order, ok := orders[lst]; ok {
			for i := range order {
				if i >= len(items) || order[i] != items[i] {
					return false
				}
			}
		}
		for i, it := range items {
			if it != lst+"-"+strconv.Itoa(i+1) {
				return false
			}
		}
		return spec.Seq == len(items)
	}

	var keys []string
	for k, spec := range lists {
		if !positional(k, spec) {
			keys = append(keys, k)
		}
	}
	if len(keys) == 0 {
		return map[string]string{}
	}

	// The ids an anonymous item must keep when its position changes, read
	// before anything moves.
	refl := NewSpecReflection(model)
	pins := map[string]string{}
	for lst, order := range orders {
		items := doc.ListItems(lst)
		for i, item := range order {
			if _, stored := doc.ItemSectionID(item); stored {
				continue
			}
			if indexOf(items, item) != i {
				pins[item] = specItemID(refl, doc, item)
			}
		}
	}

	// Inner lists first (deepest path first; the key breaks ties, so the pass
	// is the same in every runtime).
	sort.Slice(keys, func(a, b int) bool {
		da, db := strings.Count(keys[a], "/"), strings.Count(keys[b], "/")
		if da != db {
			return da > db
		}
		return keys[a] < keys[b]
	})
	var steps []map[string]string
	current := j
	for _, lst := range keys {
		spec := current.Lists[lst]
		order, ok := orders[lst]
		if !ok {
			order = spec.Items
		}
		m := map[string]string{}
		for i, it := range order {
			to := lst + "-" + strconv.Itoa(i+1)
			if it != to {
				m[it] = to
			}
		}
		storedIDs := map[string]string{}
		for k, v := range spec.Ids {
			storedIDs[k] = v
		}
		for _, item := range order {
			if pin, ok := pins[item]; ok {
				if _, has := storedIDs[item]; !has {
					storedIDs[item] = pin
				}
			}
		}
		next := &DocumentJson{
			Content:   specRenameStore(current.Content, m),
			Headlines: specRenameStore(current.Headlines, m),
			CodeSpecs: specRenameStore(current.CodeSpecs, m),
			Units:     specRenameStore(current.Units, m),
			Forms:     current.Forms,
		}
		if len(current.Changes) > 0 {
			next.Changes = make(map[string][]string, len(current.Changes))
			for k, v := range current.Changes {
				next.Changes[specListRename(k, m)] = v
			}
		}
		if current.Forms != nil && len(m) > 0 {
			forms := make(map[string]map[string]string, len(current.Forms))
			for k, v := range current.Forms {
				forms[specListRename(k, m)] = v
			}
			next.Forms = forms
		}
		newLists := make(map[string]ListJson, len(current.Lists))
		for key, value := range current.Lists {
			other := ListJson{Seq: value.Seq, Items: value.Items, Ids: value.Ids}
			if key == lst {
				other.Seq = len(order)
				other.Items = make([]string, 0, len(order))
				for _, i := range order {
					other.Items = append(other.Items, specListRename(i, m))
				}
				if len(storedIDs) > 0 {
					ids := map[string]string{}
					for _, i := range order {
						if id, has := storedIDs[i]; has {
							ids[specListRename(i, m)] = id
						}
					}
					other.Ids = ids
				}
			} else if len(m) > 0 {
				other.Items = make([]string, 0, len(value.Items))
				for _, i := range value.Items {
					other.Items = append(other.Items, specListRename(i, m))
				}
				if value.Ids != nil {
					ids := make(map[string]string, len(value.Ids))
					for k, v := range value.Ids {
						ids[specListRename(k, m)] = v
					}
					other.Ids = ids
				}
			}
			if len(m) == 0 {
				newLists[key] = other
			} else {
				newLists[specListRename(key, m)] = other
			}
		}
		next.Lists = newLists
		current = next
		if len(m) > 0 {
			steps = append(steps, m)
		}
	}
	doc.LoadJSON(current)

	// Every item path that moved, composed over the steps.
	renamed := map[string]string{}
	for _, spec := range lists {
		for _, item := range spec.Items {
			now := item
			for _, step := range steps {
				now = specListRename(now, step)
			}
			if now != item {
				renamed[item] = now
			}
		}
	}
	return renamed
}
