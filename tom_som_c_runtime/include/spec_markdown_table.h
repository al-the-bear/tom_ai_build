/* spec_markdown_table — the table row every Markdown writer of the runtime
 * emits (SOM §11.4). A port of the Dart `spec_markdown_table.dart`. */
#ifndef SPEC_MARKDOWN_TABLE_H
#define SPEC_MARKDOWN_TABLE_H

#include <stddef.h>

#include "som_util.h"

/* One table row of `cells` (`n` of them) in the compact style the workspace's
 * Markdown lint asks for (markdownlint MD060 `compact`): one space either side
 * of a cell, `| |` for an empty one. Owned.
 *
 *   spec_markdown_table_row((const char *[]){"Id", "", "Note"}, 3)
 *     -> "| Id | | Note |"
 */
char *spec_markdown_table_row(const char *const *cells, size_t n);

/* `spec_markdown_table_row` over the items of `cells`. Owned. */
char *spec_markdown_table_row_list(const SomStrList *cells);

/* Appends `spec_markdown_table_row(cells, n)` to `b`. */
void spec_markdown_table_put_row(SomBuf *b, const char *const *cells, size_t n);

#endif /* SPEC_MARKDOWN_TABLE_H */
