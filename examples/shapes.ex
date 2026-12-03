# Polygonal node shapes, after the shapes example in the Graphviz docs.
#
# Run with `mix run examples/shapes.ex`; writes shapes.dot and shapes.png
# next to this file.

graph =
  Graphvix.new()
  |> Graphvix.set_attributes(:graph, size: "4,4")
  |> Graphvix.add_node(:a,
    shape: "polygon",
    sides: 5,
    peripheries: 3,
    color: "lightblue",
    style: "filled"
  )
  |> Graphvix.add_node(:b)
  |> Graphvix.add_node(:c, label: "hello world", shape: "polygon", sides: 4, skew: ".4")
  |> Graphvix.add_node(:d, shape: "invtriangle")
  |> Graphvix.add_node(:e, shape: "polygon", sides: 4, distortion: ".7")
  |> Graphvix.add_edge(:a, :b)
  |> Graphvix.add_edge(:b, :c)
  |> Graphvix.add_edge(:b, :d)

{:ok, _} = Graphvix.compile(graph, Path.join(__DIR__, "shapes"))
