/* tom_som_cpp_runtime — umbrella header for the generic TomSpecs SOM runtime in
 * idiomatic C++ (C++17, RAII).
 *
 * A faithful, value-free port of `tom_som_c_runtime` (which itself ports the
 * Dart reference): the path-keyed document model, its JSON/YAML/Markdown
 * codecs, reflection over the class graph, validation, and the typed-facade
 * support used by a generated `tom_som_cpp_v0`. Depends only on the C++
 * standard library.
 *
 * Include this single header to use the whole runtime; the per-module headers
 * may also be included directly.
 */
#ifndef TOM_SOM_CPP_RUNTIME_HPP
#define TOM_SOM_CPP_RUNTIME_HPP

#include "som_util.hpp"
#include "som_json.hpp"
#include "spec_paths.hpp"
#include "spec_model.hpp"
#include "spec_reflection.hpp"
#include "spec_section_id.hpp"
#include "spec_serialization_order.hpp"
#include "spec_meta.hpp"
#include "spec_meta_bridge.hpp"
#include "spec_meta_diff.hpp"
#include "spec_document.hpp"
#include "spec_document_assembly.hpp"
#include "spec_typed_values.hpp"
#include "spec_editor.hpp"
#include "spec_text_pattern.hpp"
#include "spec_query.hpp"
#include "spec_node_creation.hpp"
#include "spec_codespecs_extract.hpp"
#include "spec_generation_units.hpp"
#include "spec_impact_walk.hpp"
#include "spec_markdown_table.hpp"
#include "spec_value_markdown.hpp"
#include "spec_codespecs_records.hpp"
#include "spec_validator.hpp"
#include "spec_model_links.hpp"
#include "spec_place.hpp"
#include "spec_links_validator.hpp"
#include "spec_document_set.hpp"
#include "spec_derive_fields.hpp"
#include "spec_backfill.hpp"
#include "spec_prefill.hpp"
#include "spec_review_annotations.hpp"
#include "spec_review_merge.hpp"
#include "spec_answers.hpp"
#include "yaml.hpp"
#include "spec_json_schema.hpp"
#include "spec_embedded.hpp"
#include "spec_change_items.hpp"
#include "spec_release.hpp"
#include "spec_change_marks.hpp"
#include "spec_version_compare.hpp"
#include "spec_diff.hpp"
#include "spec_release_folder.hpp"
#include "spec_change_set.hpp"
#include "spec_consolidate.hpp"
#include "spec_three_way_merge.hpp"
#include "spec_take_in.hpp"
#include "spec_replay.hpp"
#include "spec_round_end.hpp"
#include "spec_section_history.hpp"
#include "spec_release_report.hpp"
#include "spec_impact_set.hpp"
#include "spec_major_baseline.hpp"
#include "spec_defect_tools.hpp"
#include "spec_sync_check.hpp"
#include "spec_release_views.hpp"
#include "spec_dep_check.hpp"
#include "spec_dep_update.hpp"
#include "spec_candidates_sync.hpp"
#include "spec_document_yaml.hpp"
#include "spec_document_markdown.hpp"
#include "spec_document_set_rendition.hpp"
#include "spec_notation.hpp"
#include "spec_document_merge.hpp"
#include "spec_document_strip.hpp"
#include "docspecs_validator.hpp"
#include "spec_schema_validation.hpp"
#include "spec_codespecs_gate.hpp"
#include "som_facade.hpp"

#endif // TOM_SOM_CPP_RUNTIME_HPP
