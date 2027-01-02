/* tom_som_c_runtime — umbrella header for the generic TomSpecs SOM runtime in
 * C.
 *
 * A faithful, value-free port of `tom_som_rust_runtime` (which itself ports the
 * Dart reference): the path-keyed document model, its JSON/YAML/Markdown
 * codecs, reflection over the class graph, validation, and the typed-facade
 * support used by a generated `tom_som_c_v0`. Depends only on the C standard
 * library.
 *
 * Include this single header to use the whole runtime; the per-module headers
 * may also be included directly.
 */
#ifndef TOM_SOM_C_RUNTIME_H
#define TOM_SOM_C_RUNTIME_H

#include "som_util.h"
#include "som_json.h"
#include "spec_paths.h"
#include "spec_model_links.h"
#include "spec_model.h"
#include "spec_meta.h"
#include "spec_meta_bridge.h"
#include "spec_meta_diff.h"
#include "spec_reflection.h"
#include "spec_place.h"
#include "spec_section_id.h"
#include "spec_serialization_order.h"
#include "spec_document.h"
#include "spec_document_assembly.h"
#include "spec_typed_values.h"
#include "spec_editor.h"
#include "spec_text_pattern.h"
#include "spec_query.h"
#include "spec_node_creation.h"
#include "spec_codespecs_extract.h"
#include "spec_generation_units.h"
#include "spec_impact_walk.h"
#include "spec_markdown_table.h"
#include "spec_value_markdown.h"
#include "spec_codespecs_records.h"
#include "spec_validator.h"
#include "spec_links_validator.h"
#include "spec_document_set.h"
#include "spec_derive_fields.h"
#include "spec_backfill.h"
#include "spec_prefill.h"
#include "spec_review_annotations.h"
#include "spec_review_merge.h"
#include "spec_answers.h"
#include "yaml.h"
#include "spec_document_yaml.h"
#include "spec_document_markdown.h"
#include "spec_document_set_rendition.h"
#include "spec_json_schema.h"
#include "spec_embedded.h"
#include "spec_embedded_api.h"
#include "spec_change_items.h"
#include "spec_release.h"
#include "spec_change_marks.h"
#include "docspecs_validator.h"
#include "spec_notation.h"
#include "spec_document_merge.h"
#include "spec_document_strip.h"
#include "spec_schema_validation.h"
#include "spec_codespecs_gate.h"
#include "spec_version_compare.h"
#include "spec_diff.h"
#include "spec_round_end.h"
#include "spec_section_history.h"
#include "spec_release_report.h"
#include "spec_three_way_merge.h"
#include "spec_release_folder.h"
#include "spec_take_in.h"
#include "spec_replay.h"
#include "spec_change_set.h"
#include "spec_consolidate.h"
#include "spec_sync_check.h"
#include "spec_dep_check.h"
#include "spec_dep_update.h"
#include "spec_candidates_sync.h"
#include "spec_impact_set.h"
#include "spec_major_baseline.h"
#include "spec_defect_tools.h"
#include "spec_release_views.h"
#include "som_facade.h"

#endif /* TOM_SOM_C_RUNTIME_H */
