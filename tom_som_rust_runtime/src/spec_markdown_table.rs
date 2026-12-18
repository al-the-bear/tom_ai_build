//! `spec_markdown_table` — the table row every Markdown writer of the runtime
//! emits (SOM §11.4), a port of the Dart runtime's `spec_markdown_table.dart`.

/// One table row of `cells` in the compact style the workspace's Markdown
/// lint asks for (markdownlint MD060 `compact`): one space either side of a
/// cell, `| |` for an empty one.
///
/// ```
/// use tom_som_rust_runtime::spec_markdown_table_row;
/// assert_eq!(spec_markdown_table_row(&["Id", "", "Note"]), "| Id | | Note |");
/// ```
pub fn spec_markdown_table_row<S: AsRef<str>>(cells: &[S]) -> String {
    let mut row = String::from("|");
    for c in cells {
        let c = c.as_ref();
        if c.is_empty() {
            row.push_str(" |");
        } else {
            row.push(' ');
            row.push_str(c);
            row.push_str(" |");
        }
    }
    row
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn one_space_either_side_of_each_cell() {
        assert_eq!(spec_markdown_table_row(&["a", "b"]), "| a | b |");
    }

    #[test]
    fn an_empty_cell_is_a_single_space() {
        assert_eq!(
            spec_markdown_table_row(&["Id", "", "Note"]),
            "| Id | | Note |"
        );
        assert_eq!(spec_markdown_table_row(&["", ""]), "| | |");
    }

    #[test]
    fn a_delimiter_row_in_the_compact_style() {
        assert_eq!(spec_markdown_table_row(&["---", "---"]), "| --- | --- |");
    }
}
