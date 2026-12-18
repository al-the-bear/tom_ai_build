/* spec_markdown_table — the Markdown table row; see
 * include/spec_markdown_table.h. */
#include "spec_markdown_table.h"

void spec_markdown_table_put_row(SomBuf *b, const char *const *cells,
                                 size_t n) {
  som_buf_putc(b, '|');
  for (size_t i = 0; i < n; i++) {
    if (i > 0)
      som_buf_putc(b, '|');
    const char *c = cells[i] != NULL ? cells[i] : "";
    if (c[0] == '\0') {
      som_buf_putc(b, ' ');
    } else {
      som_buf_putc(b, ' ');
      som_buf_puts(b, c);
      som_buf_putc(b, ' ');
    }
  }
  som_buf_putc(b, '|');
}

char *spec_markdown_table_row(const char *const *cells, size_t n) {
  SomBuf b;
  som_buf_init(&b);
  spec_markdown_table_put_row(&b, cells, n);
  return som_buf_take(&b);
}

char *spec_markdown_table_row_list(const SomStrList *cells) {
  return spec_markdown_table_row((const char *const *)cells->items, cells->len);
}
