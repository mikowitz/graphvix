defmodule Graphvix do
  @moduledoc """
  An Elixir interface to [Graphviz](https://graphviz.org/).

  Graphvix models a graph as plain, immutable data. Every construction
  function returns a new value, so graphs are built with pipes, and can be
  compared, stored and reused like any other term. Nothing is kept in a
  process, an ETS table or a `:digraph`.

      alias Graphvix.Cluster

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
      |> Graphvix.to_dot()

  produces:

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

  ## Building a graph

    * `new/1` creates an empty graph.
    * `add_node/3` and `add_edge/4` add nodes and edges.
    * `set_attributes/3` sets graph attributes and the `node [...]` and
      `edge [...]` defaults.
    * `add_subgraph/2` and `add_cluster/2` add a `Graphvix.Subgraph` or
      `Graphvix.Cluster`. These are built inside-out with their own `new/1`,
      `add_node/3`, `add_subgraph/2`, `add_cluster/2` and `set_attributes/3`,
      then added to their parent.

  Node, subgraph and cluster ids may be strings, atoms or numbers, and are
  stored as strings, so `:a` and `"a"` name the same node. Attribute keys may
  be atoms or strings, in a keyword list or a map, and are stored as strings.
  Attribute values may be strings, numbers, atoms or booleans (rendered as
  quoted text), `nil` (treated as not set), or, for `label`, a
  `Graphvix.Record` or `Graphvix.HTMLRecord`.

  Edges live only at the root graph: subgraphs and clusters cannot hold
  edges, because an edge statement inside a cluster silently pulls both of
  its endpoints into that cluster.

  ## Output

    * `to_dot/1` returns the DOT text.
    * `write/2` writes it to `basename.dot`.
    * `compile/3` writes the `.dot` file and runs Graphviz's `dot` on it.

  Statements are emitted in a fixed order (graph attributes, the `node` and
  `edge` defaults, subgraphs, clusters, the container's own nodes, then
  edges) and in the order they were added. Every id, name, port and string
  value is quoted and escaped, so callers never need to escape anything.

  ## Warnings

  Graphviz silently ignores or resolves many mistakes: misspelled attributes,
  a node listed in two clusters, a port the node does not define. `warnings/1`
  finds them; `to_dot/1`, `write/2` and `compile/3` log each one with
  `Logger.warning/1` and still produce output. See `Graphvix.Warnings` for
  every kind.
  """

  alias Graphvix.{Builder, Cluster, Edge, Graph, Render, Subgraph}

  @typedoc "A node, subgraph or cluster id. Stored as a string."
  @type id :: String.t() | atom() | number()

  @typedoc "Attributes as a keyword list or a map, with atom or string keys."
  @type attrs :: keyword() | %{optional(atom() | String.t()) => term()}

  @typedoc """
  An edge endpoint: a node id, a node id and a port, or a node id, an
  optional port and a compass point (`:n`, `:ne`, `:e`, `:se`, `:s`, `:sw`,
  `:w`, `:nw`, `:c` or `:_`).
  """
  @type endpoint :: id() | {id(), id()} | {id(), id() | nil, atom()}

  @doc """
  Creates an empty graph.

  ## Options

    * `:digraph` - `true` (the default) for a directed graph, rendered
      `digraph G { ... }` with `->` edges; `false` for an undirected graph,
      rendered `graph G { ... }` with `--` edges.
    * `:strict` - `true` to forbid multi-edges (rendered `strict digraph`);
      defaults to `false`.

  ## Examples

      iex> Graphvix.new() |> Graphvix.to_dot()
      "digraph G {\\n}\\n"

      iex> Graphvix.new(digraph: false, strict: true) |> Graphvix.to_dot()
      "strict graph G {\\n}\\n"

  """
  @spec new(keyword()) :: Graph.t()
  def new(opts \\ []), do: Graph.new(opts)

  @doc """
  Adds a node to the root of the graph.

  Adding an id that is already at the root does not add a second node: the
  attributes are merged into the existing one, later values winning, and the
  node keeps its original position. This is how a node is updated.

  A node may also be added to subgraphs and clusters. Each occurrence is kept
  as built; `warnings/1` reports conflicts between them.

  ## Examples

      iex> Graphvix.new()
      ...> |> Graphvix.add_node(:a, color: "red")
      ...> |> Graphvix.add_node("a", shape: "box")
      ...> |> Graphvix.to_dot()
      ~s(digraph G {\\n  "a" [color="red", shape="box"];\\n}\\n)

  """
  @spec add_node(Graph.t(), id(), attrs()) :: Graph.t()
  def add_node(%Graph{} = graph, node_id, attrs \\ []),
    do: Builder.add_node(graph, node_id, attrs)

  @doc """
  Adds an edge from `from` to `to`.

  Each call adds a separate edge, so repeating a call adds a parallel edge.
  The endpoints do not have to be added as nodes first; Graphviz creates them
  at the root.

  An endpoint can be:

    * a node id: `"a"`
    * a node id and a port: `{"a", "p1"}`, rendered `"a":"p1"`
    * a node id, a port and a compass point: `{"a", "p1", :ne}`, rendered
      `"a":"p1":ne`
    * a node id and a compass point: `{"a", nil, :ne}`, rendered `"a":ne`

  Ports name cells of a `Graphvix.Record` or `Graphvix.HTMLRecord` label. An
  invalid compass point is left out of the output and reported by
  `warnings/1`.

  ## Examples

      iex> Graphvix.new()
      ...> |> Graphvix.add_edge("a", {"b", nil, :ne}, label: "go")
      ...> |> Graphvix.to_dot()
      ~s(digraph G {\\n  "a" -> "b":ne [label="go"];\\n}\\n)

  """
  @spec add_edge(Graph.t(), endpoint(), endpoint(), attrs()) :: Graph.t()
  def add_edge(%Graph{} = graph, from, to, attrs \\ []) do
    %{graph | edges: graph.edges ++ [Edge.new(from, to, attrs)]}
  end

  @doc """
  Adds a cluster to the root of the graph.

  A cluster is rendered as `subgraph "cluster_<id>" { ... }`, which Graphviz
  draws as a box around its nodes. Adding a cluster whose id is already used
  adds a second one; `warnings/1` reports the duplicate name.

  See `Graphvix.Cluster` for building one.
  """
  @spec add_cluster(Graph.t(), Cluster.t()) :: Graph.t()
  def add_cluster(%Graph{} = graph, %Cluster{} = cluster) do
    %{graph | clusters: graph.clusters ++ [cluster]}
  end

  @doc """
  Adds a subgraph to the root of the graph.

  A subgraph is rendered as `subgraph "<id>" { ... }`. Adding a subgraph
  whose id is already used adds a second one; `warnings/1` reports the
  duplicate name.

  See `Graphvix.Subgraph` for building one.
  """
  @spec add_subgraph(Graph.t(), Subgraph.t()) :: Graph.t()
  def add_subgraph(%Graph{} = graph, %Subgraph{} = subgraph) do
    %{graph | subgraphs: graph.subgraphs ++ [subgraph]}
  end

  @doc """
  Merges attributes into the graph's attributes, later values winning.

  `key` chooses which attributes:

    * `:graph` - attributes of the graph itself, rendered as `key="value";`
      lines.
    * `:node` - the `node [...]` default, applied to every node.
    * `:edge` - the `edge [...]` default, applied to every edge.

  ## Examples

      iex> Graphvix.new()
      ...> |> Graphvix.set_attributes(:graph, rankdir: "LR")
      ...> |> Graphvix.set_attributes(:node, shape: "box")
      ...> |> Graphvix.to_dot()
      ~s(digraph G {\\n  rankdir="LR";\\n  node [shape="box"];\\n}\\n)

  """
  @spec set_attributes(Graph.t(), :graph | :node | :edge, attrs()) :: Graph.t()
  def set_attributes(%Graph{} = graph, key, attrs \\ %{}) do
    attrs = Builder.attrs(attrs)

    attrs = Map.update(graph.attributes, key, attrs, &Map.merge(&1, attrs))
    %{graph | attributes: attrs}
  end

  @doc """
  Returns the graph as DOT text.

  Each entry of `warnings/1` is logged once with `Logger.warning/1`; the
  text is returned regardless.

  See `Graphvix.Render` for the exact output format.
  """
  @spec to_dot(Graph.t()) :: String.t()
  defdelegate to_dot(graph), to: Render

  @doc """
  Writes the graph's DOT text to `basename <> ".dot"`.

  Returns `:ok`, or `{:error, reason}` when the file cannot be written.
  Warnings are logged once, as by `to_dot/1`.

  ## Examples

      Graphvix.write(graph, "my_graph")
      #=> :ok, having written my_graph.dot

  """
  @spec write(Graph.t(), Path.t()) :: :ok | {:error, term()}
  defdelegate write(graph, basename), to: Render

  @doc """
  Writes the graph to `basename <> ".dot"` and compiles it with Graphviz.

  Runs the `dot` executable found on `PATH` with `-T<format>`, producing
  `basename <> "." <> format`, and returns `{:ok, path}` with that path.
  `format` is any output format `dot` supports, such as `:png` (the
  default), `:svg` or `:pdf`.

  Never raises: returns `{:error, reason}` when the `.dot` file cannot be
  written, when `dot` is not on `PATH`, or when `dot` exits with an error.
  Warnings are logged once, as by `to_dot/1`.

  ## Examples

      Graphvix.compile(graph, "my_graph")
      #=> {:ok, "my_graph.png"}

      Graphvix.compile(graph, "my_graph", :svg)
      #=> {:ok, "my_graph.svg"}

  """
  @spec compile(Graph.t(), Path.t(), atom()) :: {:ok, Path.t()} | {:error, term()}
  defdelegate compile(graph, basename, format \\ :png), to: Render

  @doc """
  Returns the problems Graphviz would silently ignore or resolve in `graph`.

  Pure: returns the same list for equal graphs and never logs, raises or
  touches the file system. Each warning is a tagged tuple; the list is in
  the order Graphviz reads the statements concerned. See `Graphvix.Warnings`
  for every kind.

  ## Examples

      iex> Graphvix.new()
      ...> |> Graphvix.add_node("a", colour: "red")
      ...> |> Graphvix.warnings()
      [{:unknown_attribute, {:node, "a"}, "colour"}]

  """
  @spec warnings(Graph.t()) :: [Graphvix.Warnings.warning()]
  defdelegate warnings(graph), to: Graphvix.Warnings
end
