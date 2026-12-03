defmodule Graphvix.Graph do
  @moduledoc """
  The root graph struct.

  Build one with `Graphvix.new/1` and the other functions on `Graphvix`
  rather than by hand. The fields are public so a graph can be inspected
  and pattern-matched:

    * `:digraph` - `true` for a directed graph, `false` for an undirected one.
    * `:strict` - `true` for a strict graph (no multi-edges).
    * `:nodes` - `Graphvix.Node` structs at the root, in the order first added.
    * `:edges` - `Graphvix.Edge` structs, in the order added.
    * `:subgraphs` - `Graphvix.Subgraph` structs, in the order added.
    * `:clusters` - `Graphvix.Cluster` structs, in the order added.
    * `:attributes` - `%{graph: %{}, node: %{}, edge: %{}}`: the graph's own
      attributes and the `node [...]` and `edge [...]` defaults, with string
      keys.
  """

  @type t :: %__MODULE__{
          digraph: boolean(),
          strict: boolean(),
          nodes: [Graphvix.Node.t()],
          edges: [Graphvix.Edge.t()],
          subgraphs: [Graphvix.Subgraph.t()],
          clusters: [Graphvix.Cluster.t()],
          attributes: %{graph: map(), node: map(), edge: map()}
        }

  defstruct edges: [],
            nodes: [],
            digraph: true,
            strict: false,
            subgraphs: [],
            clusters: [],
            attributes: %{graph: %{}, node: %{}, edge: %{}}

  @doc false
  # Use Graphvix.new/1.
  def new(opts \\ []) do
    digraph = Keyword.get(opts, :digraph, true)
    strict = Keyword.get(opts, :strict, false)

    %__MODULE__{
      digraph: digraph,
      strict: strict
    }
  end
end
