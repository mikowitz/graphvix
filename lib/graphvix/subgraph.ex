defmodule Graphvix.Subgraph do
  @moduledoc """
  A subgraph: a group of statements that is not drawn as a box.

  Subgraphs are mostly used to apply attributes to a group of nodes, such
  as `rank: "same"` to put them on one rank. They are built inside-out and
  then added to their parent with `Graphvix.add_subgraph/2`,
  `add_subgraph/2` or `Graphvix.Cluster.add_subgraph/2`. Every function
  returns a new subgraph.

      alias Graphvix.Subgraph

      same_rank =
        Subgraph.new("top")
        |> Subgraph.set_attributes(:graph, rank: "same")
        |> Subgraph.add_node("a")
        |> Subgraph.add_node("b")

      Graphvix.add_subgraph(Graphvix.new(), same_rank)

  A subgraph with id `"top"` is rendered as `subgraph "top"`, with no
  prefix. To draw a box, use `Graphvix.Cluster`. Note that Graphviz itself
  treats a subgraph as a cluster when its id starts with `cluster` in any
  case, or when it sets `cluster: true`.

  Unless the root graph sets `newrank: true`, a subgraph with a `rank`
  attribute keeps its nodes in its enclosing cluster (or at the root),
  silently removing them from any other cluster that lists them.
  `Graphvix.warnings/1` reports this.

  A subgraph cannot hold edges; add them to the root graph with
  `Graphvix.add_edge/4`.
  """

  alias Graphvix.{Builder, Cluster, Subgraph}

  @type t :: %__MODULE__{
          id: String.t(),
          attributes: %{graph: map(), node: map()},
          nodes: [Graphvix.Node.t()],
          subgraphs: [t()],
          clusters: [Cluster.t()]
        }

  defstruct [:id, attributes: %{graph: %{}, node: %{}}, nodes: [], subgraphs: [], clusters: []]

  @doc """
  Creates an empty subgraph.

  `id` may be a string, atom or number; it is stored as a string.

  ## Examples

      iex> Graphvix.Subgraph.new(1).id
      "1"

  """
  @spec new(Graphvix.id()) :: t()
  def new(id), do: %__MODULE__{id: Builder.id(id)}

  @doc """
  Merges attributes into the subgraph's attributes, later values winning.

  `key` is `:graph` for the subgraph's own attributes (such as `rank`) or
  `:node` for a `node [...]` default inside the subgraph. Any other key
  raises `FunctionClauseError`: edges cannot be placed in a subgraph, so an
  edge default would apply to nothing.
  """
  @spec set_attributes(t(), :graph | :node, Graphvix.attrs()) :: t()
  def set_attributes(%__MODULE__{} = subgraph, key, attrs \\ %{}) when key in [:graph, :node] do
    attrs = Builder.attrs(attrs)

    attrs = Map.update(subgraph.attributes, key, attrs, &Map.merge(&1, attrs))
    %{subgraph | attributes: attrs}
  end

  @doc """
  Adds a node to the subgraph.

  Re-adding an id already in this subgraph merges the attributes into the
  existing node, as `Graphvix.add_node/3` does at the root.
  """
  @spec add_node(t(), Graphvix.id(), Graphvix.attrs()) :: t()
  def add_node(%__MODULE__{} = subgraph, node_id, attrs \\ []),
    do: Builder.add_node(subgraph, node_id, attrs)

  @doc """
  Adds a cluster inside the subgraph.
  """
  @spec add_cluster(t(), Cluster.t()) :: t()
  def add_cluster(%__MODULE__{} = subgraph, %Cluster{} = c) do
    %{subgraph | clusters: subgraph.clusters ++ [c]}
  end

  @doc """
  Adds a subgraph nested inside this one.
  """
  @spec add_subgraph(t(), t()) :: t()
  def add_subgraph(%__MODULE__{} = subgraph, %Subgraph{} = s) do
    %{subgraph | subgraphs: subgraph.subgraphs ++ [s]}
  end
end
