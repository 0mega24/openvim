# Tour

See what openvim does beyond plain editing, in five short recordings.

## Help while you type

When a key waits for more keys (`d`, `g`, `"`, ...), the status bar shows what can follow.
`:help` opens a page with all the keys, your mappings, the plugin commands and the settings.

![The hints for d and g in the status bar, then the :help page](media/help.gif)

## JSON

`:JsonFormat [indent]` pretty-prints a file and keeps the key order and the text of each value.
`:JsonMinify` writes it on one line. `:JsonCheck` finds the first error and moves the cursor to it.

![A one-line JSON file formatted, a comma deleted, :JsonCheck goes to the error](media/json.gif)

## CSV

Each column has its own colour. `:CsvAlign` pads the columns and `:CsvShrink` removes the
padding. `:CsvSort {n}` sorts by column n and keeps the header (`!` reverses; numbers sort by
value). `<Tab>`, `]c` and `[c` move by field, and `:CsvColumn` shows the column's name.
openvim finds the delimiter (`,`, `;` or tab) from the first line.

![CSV aligned, sorted by value, field motion and :CsvColumn](media/csv.gif)

## Markdown

When you press Enter on a list item, the next item starts (`-`, `*`, `+`, `1.`, `1)`, `- [ ]`). Enter on an
empty item ends the list. `:MdOutline` lists the headings, and Enter goes to the selected one.
`:MdPreview` shows the text as it reads.

![List items continued, the preview, the outline](media/markdown.gif)

## Settings and colours

`:set` alone lists the settings. `:set statusline=` makes your own status bar.
`:colorscheme tier2` uses only the 16 colours that a tier 2 GPU can show.

![Absolute numbers, a custom status line, the tier 2 colours, the settings list](media/settings.gif)
