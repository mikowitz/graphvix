# The structs example again, using HTML-like table labels.
#
# Run with `mix run examples/html_records.ex`; writes html_records.dot and
# html_records.png next to this file.

import Graphvix.HTMLRecord, only: [tr: 1, td: 1, td: 2, br: 0]
alias Graphvix.HTMLRecord

table_attrs = [border: 0, cellborder: 1, cellspacing: 0]

top =
  HTMLRecord.new(
    [tr([td("left", port: "f0"), td("mid dle", port: "f1"), td("right", port: "f2")])],
    table_attrs
  )

one_two = HTMLRecord.new([tr([td("one", port: "f0"), td("two", port: "f1")])], table_attrs)

hello =
  HTMLRecord.new(
    [
      tr([
        # Text is escaped, so line breaks are br/0, not a literal "<br/>".
        td(["hello", br(), "world"], rowspan: 3),
        td("b", colspan: 3),
        td("g", rowspan: 3),
        td("h", rowspan: 3)
      ]),
      tr([td("c"), td("d", port: "here"), td("e")]),
      tr([td("f", colspan: 3)])
    ],
    table_attrs
  )

graph =
  Graphvix.new()
  |> Graphvix.add_node(:struct1, label: top)
  |> Graphvix.add_node(:struct2, label: one_two)
  |> Graphvix.add_node(:struct3, label: hello)
  |> Graphvix.add_edge({:struct1, "f1"}, {:struct2, "f0"})
  |> Graphvix.add_edge({:struct1, "f2"}, {:struct3, "here"})

{:ok, _} = Graphvix.compile(graph, Path.join(__DIR__, "html_records"))
