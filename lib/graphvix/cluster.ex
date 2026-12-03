defmodule Graphvix.Cluster do
  alias Graphvix.{Builder, Cluster, Subgraph}

  defstruct [:id, attributes: %{graph: %{}, node: %{}}, nodes: [], subgraphs: [], clusters: []]

  def new(id), do: %__MODULE__{id: Builder.id(id)}

  def set_attributes(%__MODULE__{} = cluster, key, attrs \\ %{}) when key in [:graph, :node] do
    attrs = Builder.attrs(attrs)

    attrs = Map.update(cluster.attributes, key, attrs, &Map.merge(&1, attrs))
    %{cluster | attributes: attrs}
  end

  def add_node(%__MODULE__{} = cluster, node_id, attrs \\ []),
    do: Builder.add_node(cluster, node_id, attrs)

  def add_subgraph(%__MODULE__{} = cluster, %Subgraph{} = s) do
    %{cluster | subgraphs: cluster.subgraphs ++ [s]}
  end

  def add_cluster(%__MODULE__{} = cluster, %Cluster{} = c) do
    %{cluster | clusters: cluster.clusters ++ [c]}
  end
end
