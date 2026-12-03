defmodule Graphvix.Cluster do
  @moduledoc """
  A cluster: a group of nodes that Graphviz lays out together and draws
  inside a box.

  Clusters are built inside-out and then added to their parent with
  `Graphvix.add_cluster/2`, `add_cluster/2` or `Graphvix.Subgraph.add_cluster/2`.
  Every function returns a new cluster.

      alias Graphvix.Cluster

      outer =
        Cluster.new("outer")
        |> Cluster.set_attributes(:graph, label: "Outer", style: "filled")
        |> Cluster.set_attributes(:node, color: "red")
        |> Cluster.add_cluster(Cluster.new("inner") |> Cluster.add_node("b"))
        |> Cluster.add_node("a")

      Graphvix.add_cluster(Graphvix.new(), outer)

  A cluster with id `"outer"` is rendered as `subgraph "cluster_outer"`. The
  `cluster_` prefix is always added, even when the id already starts with
  `cluster`, so `lhead`/`ltail` attributes must name it `"cluster_<id>"`.

  A cluster cannot hold edges; add them to the root graph with
  `Graphvix.add_edge/4`.

  ## Placement

  A node can be listed in more than one cluster, but Graphviz places it in
  only one of them: the first one it reads, or a cluster nested inside that
  one. A cluster's own nodes are rendered after its nested subgraphs and
  clusters. `Graphvix.warnings/1` reports nodes that Graphviz silently
  removes from a cluster.
  """

  alias Graphvix.{Builder, Cluster, Subgraph}

  @type t :: %__MODULE__{
          id: String.t(),
          attributes: %{graph: map(), node: map()},
          nodes: [Graphvix.Node.t()],
          subgraphs: [Subgraph.t()],
          clusters: [t()]
        }

  defstruct [:id, attributes: %{graph: %{}, node: %{}}, nodes: [], subgraphs: [], clusters: []]

  @doc """
  Creates an empty cluster.

  `id` may be a string, atom or number; it is stored as a string.

  ## Examples

      iex> Graphvix.Cluster.new(:db).id
      "db"

  """
  @spec new(Graphvix.id()) :: t()
  def new(id), do: %__MODULE__{id: Builder.id(id)}

  @doc """
  Merges attributes into the cluster's attributes, later values winning.

  `key` is `:graph` for the cluster's own attributes (such as `label`,
  `style` or `bgcolor`) or `:node` for a `node [...]` default inside the
  cluster. Any other key raises `FunctionClauseError`: edges cannot be
  placed in a cluster, so an edge default would apply to nothing.

  A `node` default applies only to nodes Graphviz creates after reading it.
  Because a cluster is rendered before the root's own nodes, it does reach
  a node that is listed in the cluster and also declared at the root.
  """
  @spec set_attributes(t(), :graph | :node, Graphvix.attrs()) :: t()
  def set_attributes(%__MODULE__{} = cluster, key, attrs \\ %{}) when key in [:graph, :node] do
    attrs = Builder.attrs(attrs)

    attrs = Map.update(cluster.attributes, key, attrs, &Map.merge(&1, attrs))
    %{cluster | attributes: attrs}
  end

  @doc """
  Adds a node to the cluster.

  Re-adding an id already in this cluster merges the attributes into the
  existing node, as `Graphvix.add_node/3` does at the root.
  """
  @spec add_node(t(), Graphvix.id(), Graphvix.attrs()) :: t()
  def add_node(%__MODULE__{} = cluster, node_id, attrs \\ []),
    do: Builder.add_node(cluster, node_id, attrs)

  @doc """
  Adds a subgraph inside the cluster.
  """
  @spec add_subgraph(t(), Subgraph.t()) :: t()
  def add_subgraph(%__MODULE__{} = cluster, %Subgraph{} = s) do
    %{cluster | subgraphs: cluster.subgraphs ++ [s]}
  end

  @doc """
  Adds a cluster nested inside this one.
  """
  @spec add_cluster(t(), t()) :: t()
  def add_cluster(%__MODULE__{} = cluster, %Cluster{} = c) do
    %{cluster | clusters: cluster.clusters ++ [c]}
  end
end
