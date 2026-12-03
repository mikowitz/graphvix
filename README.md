# Graphvix

[![CI](https://github.com/mikowitz/graphvix/actions/workflows/ci.yml/badge.svg)](https://github.com/mikowitz/graphvix/actions/workflows/ci.yml)

Build [Graphviz](https://graphviz.org/) graphs in Elixir.

Graphvix models a graph as plain, immutable data. Every function returns a
new graph, so graphs are built with pipes, and can be compared, stored and
reused like any other value. When you output a graph, Graphvix also warns
you about the mistakes Graphviz would silently ignore.

## Installation

Add `graphvix` to your dependencies in `mix.exs`:

```elixir
def deps do
  [{:graphvix, "~> 2.0"}]
end
```

Building graphs and producing DOT text needs nothing else. To compile graphs
to images with `Graphvix.compile/3`, install Graphviz so that `dot` is on
your `PATH`.

## Quick start

```elixir
alias Graphvix.Cluster

graph =
  Graphvix.new()
  |> Graphvix.set_attributes(:graph, rankdir: "LR")
  |> Graphvix.add_cluster(
    Cluster.new("backend")
    |> Cluster.set_attributes(:graph, label: "Backend")
    |> Cluster.add_node(:api)
    |> Cluster.add_node(:db, shape: "cylinder")
  )
  |> Graphvix.add_node(:web)
  |> Graphvix.add_edge(:web, :api)
  |> Graphvix.add_edge(:api, :db, label: "SQL")

Graphvix.compile(graph, "architecture", :svg)
#=> {:ok, "architecture.svg"}
```

`Graphvix.to_dot(graph)` returns the DOT text that is compiled:

```dot
digraph G {
  rankdir="LR";
  subgraph "cluster_backend" {
    label="Backend";
    "api";
    "db" [shape="cylinder"];
  }
  "web";
  "web" -> "api";
  "api" -> "db" [label="SQL"];
}
```

## Graphs

`Graphvix.new/1` creates a directed, non-strict graph. Pass `digraph: false`
for an undirected graph (edges render as `--`) and `strict: true` to forbid
multi-edges.

```elixir
Graphvix.new(digraph: false, strict: true)
```

## Nodes

Nodes are identified by ids you choose: strings, atoms or numbers, all
stored as strings, so `:a`, `"a"` name the same node.

```elixir
graph =
  Graphvix.new()
  |> Graphvix.add_node(:start, label: "Start", shape: "circle")
  |> Graphvix.add_node(:finish)
```

Adding a node that already exists merges the new attributes into it, which
is how you update a node:

```elixir
graph = Graphvix.add_node(graph, :finish, color: "red")
```

## Edges

```elixir
graph = Graphvix.add_edge(graph, :start, :finish, label: "go", style: "dashed")
```

Each call adds a separate edge, so calling it twice draws two edges. The
endpoints don't have to be added as nodes first; Graphviz creates them.

An endpoint can attach to a [port](#records) or a compass point:

| Endpoint | Renders as |
| --- | --- |
| `"a"` | `"a"` |
| `{"a", "p1"}` | `"a":"p1"` |
| `{"a", "p1", :ne}` | `"a":"p1":ne` |
| `{"a", nil, :ne}` | `"a":ne` |

Compass points are `:n`, `:ne`, `:e`, `:se`, `:s`, `:sw`, `:w`, `:nw`, `:c`
and `:_`.

Edges can only be added to the root graph, never inside a subgraph or
cluster, because an edge inside a cluster silently pulls both of its
endpoints into that cluster.

## Attributes

Attributes are keyword lists or maps, with atom or string keys. Values can
be strings, numbers, atoms or booleans; `nil` means "not set". See the
[Graphviz attribute reference](https://graphviz.org/doc/info/attrs.html) for
what's available.

`Graphvix.set_attributes/3` sets the graph's own attributes and the defaults
for every node and edge:

```elixir
graph =
  Graphvix.new()
  |> Graphvix.set_attributes(:graph, rankdir: "LR", splines: "ortho")
  |> Graphvix.set_attributes(:node, shape: "box", fontname: "Helvetica")
  |> Graphvix.set_attributes(:edge, color: "gray")
```

## Subgraphs and clusters

A `Graphvix.Cluster` is a group of nodes that Graphviz draws inside a box. A
`Graphvix.Subgraph` is a group that isn't drawn, usually used to set
attributes such as `rank: "same"` on a set of nodes. Both are built on their
own, then added to the graph or to another subgraph or cluster, and nest to
any depth.

```elixir
alias Graphvix.{Cluster, Subgraph}

inner = Cluster.new("inner") |> Cluster.add_node(:b)

outer =
  Cluster.new("outer")
  |> Cluster.set_attributes(:graph, label: "Outer", style: "filled", fillcolor: "lightgray")
  |> Cluster.set_attributes(:node, color: "red")
  |> Cluster.add_cluster(inner)
  |> Cluster.add_node(:a)

same_rank =
  Subgraph.new("top")
  |> Subgraph.set_attributes(:graph, rank: "same")
  |> Subgraph.add_node(:c)
  |> Subgraph.add_node(:d)

graph =
  Graphvix.new()
  |> Graphvix.add_cluster(outer)
  |> Graphvix.add_subgraph(same_rank)
  |> Graphvix.add_edge(:a, :c)
```

A cluster with id `"outer"` is rendered as `subgraph "cluster_outer"`, so
attributes that refer to a cluster, such as `lhead` and `ltail`, need the
full name:

```elixir
graph =
  graph
  |> Graphvix.set_attributes(:graph, compound: true)
  |> Graphvix.add_edge(:c, :b, lhead: "cluster_inner")
```

Subgraphs and clusters take `:graph` and `:node` attributes; edge defaults
belong on the root graph.

## Records

A `Graphvix.Record` is a node label made of cells. A list is a row of cells,
`column/1` stacks cells vertically, and rows and columns nest. A cell
`{port, text}` is a port that edges can attach to.

```elixir
import Graphvix.Record, only: [column: 1, row: 1]
alias Graphvix.Record

record =
  Record.new([
    {"in", "input"},
    column(["a", row(["b", "c"]), "d"]),
    {"out", "output"}
  ])

graph =
  Graphvix.new()
  |> Graphvix.add_node(:struct, label: record)
  |> Graphvix.add_edge({:struct, "out"}, :next)
```

The node is given `shape="record"` automatically, unless you set
`shape: "Mrecord"` for rounded corners. Cell text is escaped, so `|`, `{`,
`}`, `<` and `>` in your text are always shown as written.

## HTML records

A `Graphvix.HTMLRecord` is an
[HTML-like label](https://graphviz.org/doc/info/shapes.html#html): a table
built with `tr/1`, `td/2`, `font/2` and `br/0`. Tables can be nested in
cells, and `td(..., port: "name")` makes a port.

```elixir
import Graphvix.HTMLRecord, only: [tr: 1, td: 1, td: 2, font: 2, br: 0]
alias Graphvix.HTMLRecord

table =
  HTMLRecord.new(
    [
      tr([td(font("Users", point_size: 16), colspan: 2, bgcolor: "lightblue")]),
      tr([td("id", port: "id"), td("integer")]),
      tr([td("name"), td(["first", br(), "last"])])
    ],
    border: 0,
    cellborder: 1
  )

graph =
  Graphvix.new()
  |> Graphvix.add_node(:users, label: table)
  |> Graphvix.add_edge({:users, "id"}, :posts)
```

Attribute names use underscores in Elixir and hyphens in the output
(`point_size:` → `point-size="16"`). Text is escaped as HTML entities. The
node is given `shape="plaintext"` unless you set a shape. HTML labels also
work on graphs, clusters and edges.

## Output

```elixir
Graphvix.to_dot(graph)
#=> "digraph G {\n ..."

Graphvix.write(graph, "my_graph")
#=> :ok, having written my_graph.dot

Graphvix.compile(graph, "my_graph")
#=> {:ok, "my_graph.png"}, having written my_graph.dot and my_graph.png

Graphvix.compile(graph, "my_graph", :pdf)
#=> {:ok, "my_graph.pdf"}
```

`compile/3` accepts any format `dot` supports. It never raises: it returns
`{:error, reason}` if the file can't be written, `dot` isn't on your `PATH`,
or `dot` fails.

The output is deterministic: statements are written in a fixed order, in
the order you added them, with attributes sorted, so the same graph always
produces the same text. Every id, name and value is quoted and escaped for
you.

## Warnings

Graphviz quietly ignores or works around many mistakes. `Graphvix.warnings/1`
finds them, and `to_dot/1`, `write/2` and `compile/3` log each one with
`Logger.warning/1`. Warnings never stop the graph being output.

```elixir
alias Graphvix.Cluster

Graphvix.new()
|> Graphvix.add_cluster(Cluster.new("1") |> Cluster.add_node(:a))
|> Graphvix.add_cluster(Cluster.new("2") |> Cluster.add_node(:a))
|> Graphvix.add_node(:b, colour: "red")
|> Graphvix.warnings()
#=> [
#=>   {:multiple_clusters, "a", kept: ["cluster_1"], ignored: [["cluster_2"]]},
#=>   {:unknown_attribute, {:node, "b"}, "colour"}
#=> ]
```

Graphvix warns about:

- attributes Graphviz doesn't know (`colour`, `Color`)
- attributes set on elements that don't use them (`shape` on an edge)
- a node listed in two clusters, of which Graphviz keeps only one
- a node listed in a cluster and in a cluster nested inside it
- a node silently pulled out of a cluster by a `rank` subgraph
- subgraphs or clusters with the same name, which Graphviz merges
- edges to ports the node doesn't define
- record labels on a non-record shape, or anywhere but a node's own label
- unknown HTML attributes
- one node given different values for an attribute in different blocks
- invalid compass points

Warnings are tagged tuples, so you can pattern-match on them. See
`Graphvix.Warnings` for every kind.

## Upgrading from 1.x

2.0 is a rewrite. Graphs are now immutable values instead of mutable
`:digraph` tables, and every function returns the updated graph instead of
a `{graph, id}` tuple.

| 1.x | 2.0 |
| --- | --- |
| `Graph.new()` | `Graphvix.new()` |
| `{graph, id} = Graph.add_vertex(graph, "label", attrs)` | `graph = Graphvix.add_node(graph, id, [label: "label"] ++ attrs)` — you choose the id |
| `{graph, id} = Graph.add_edge(graph, a, b, attrs)` | `graph = Graphvix.add_edge(graph, a, b, attrs)` |
| `{graph, id} = Graph.add_cluster(graph, [v1, v2])` | `Graphvix.add_cluster(graph, Cluster.new(id) \|> Cluster.add_node(v1) \|> ...)` |
| `Graph.set_graph_property(graph, :size, "4,4")` | `Graphvix.set_attributes(graph, :graph, size: "4,4")` |
| `Record.new(body, attrs)` | `Record.new(body)`; put the attributes on `Graphvix.add_node/3` |
| `Graph.add_record(graph, record)` | `Graphvix.add_node(graph, id, label: record)` |
| `Graph.add_html_record(graph, record)` | `Graphvix.add_node(graph, id, label: record)` |
| `Graph.to_dot/1`, `write/2`, `compile/3` | `Graphvix.to_dot/1`, `write/2`, `compile/3` |
| `Graph.graph/3` (compile and open) | no equivalent; `compile/3` returns the path to open |

Other changes to expect in your output:

- Ids, names and values are always quoted and escaped, and record cell text
  is escaped, so `|` no longer splits a cell.
- A cluster with id `"x"` is always named `cluster_x`.
- HTML records render on a single line.
- `write/2` and `compile/3` return `:ok`/`{:ok, path}` or `{:error, reason}`
  instead of raising.

## License

MIT. See [LICENSE.md](LICENSE.md).
