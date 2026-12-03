# A small call graph, after the "hello world" example in the Graphviz docs.
#
# Run with `mix run examples/basic.ex`; writes basic.dot and basic.png next
# to this file.

graph =
  Graphvix.new()
  |> Graphvix.set_attributes(:graph, size: "4,4")
  |> Graphvix.add_node(:main, shape: "box")
  |> Graphvix.add_node(:parse)
  |> Graphvix.add_node(:execute)
  |> Graphvix.add_node(:init)
  |> Graphvix.add_node(:cleanup)
  |> Graphvix.add_node(:make_string, label: "make a\nstring")
  |> Graphvix.add_node(:printf)
  |> Graphvix.add_node(:compare, shape: "box", style: "filled", color: ".7 .3 1.0")
  |> Graphvix.add_edge(:main, :parse, weight: 8)
  |> Graphvix.add_edge(:parse, :execute)
  |> Graphvix.add_edge(:execute, :compare, color: "red")
  |> Graphvix.add_edge(:main, :init, style: "dotted")
  |> Graphvix.add_edge(:main, :printf, style: "bold", label: "100 times")
  |> Graphvix.add_edge(:main, :cleanup)
  |> Graphvix.add_edge(:execute, :make_string)
  |> Graphvix.add_edge(:execute, :printf)
  |> Graphvix.add_edge(:init, :make_string)

{:ok, _} = Graphvix.compile(graph, Path.join(__DIR__, "basic"))
