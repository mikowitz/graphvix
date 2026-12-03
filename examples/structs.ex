# Record labels with ports, after the structs example in the Graphviz docs.
#
# Run with `mix run examples/structs.ex`; writes structs.dot and structs.png
# next to this file.

import Graphvix.Record, only: [column: 1, row: 1]
alias Graphvix.Record

# `\ ` keeps the space in "mid dle" and `\n` is a line break; Graphvix passes
# both Graphviz escapes through unchanged.
top = Record.new([{"f0", "left"}, {"f1", "mid\\ dle"}, {"f2", "right"}])
one_two = Record.new([{"f0", "one"}, {"f1", "two"}])

hello =
  Record.new([
    "hello\\nworld",
    column(["b", row(["c", {"here", "d"}, "e"]), "f"]),
    "g",
    "h"
  ])

graph =
  Graphvix.new()
  |> Graphvix.add_node(:struct1, label: top)
  |> Graphvix.add_node(:struct2, label: one_two)
  |> Graphvix.add_node(:struct3, label: hello)
  |> Graphvix.add_edge({:struct1, "f1"}, {:struct2, "f0"})
  |> Graphvix.add_edge({:struct1, "f2"}, {:struct3, "here"})

{:ok, _} = Graphvix.compile(graph, Path.join(__DIR__, "structs"))
