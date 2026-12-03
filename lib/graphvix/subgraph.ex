defmodule Graphvix.Subgraph do
  alias Graphvix.{Builder, Cluster, Subgraph}

  defstruct [:id, attributes: %{graph: %{}, node: %{}}, nodes: [], subgraphs: [], clusters: []]

  def new(id), do: %__MODULE__{id: Builder.id(id)}

  def set_attributes(%__MODULE__{} = subgraph, key, attrs \\ %{}) when key in [:graph, :node] do
    attrs = Builder.attrs(attrs)

    attrs = Map.update(subgraph.attributes, key, attrs, &Map.merge(&1, attrs))
    %{subgraph | attributes: attrs}
  end

  def add_node(%__MODULE__{} = subgraph, node_id, attrs \\ []),
    do: Builder.add_node(subgraph, node_id, attrs)

  def add_cluster(%__MODULE__{} = subgraph, %Cluster{} = c) do
    %{subgraph | clusters: subgraph.clusters ++ [c]}
  end

  def add_subgraph(%__MODULE__{} = subgraph, %Subgraph{} = s) do
    %{subgraph | subgraphs: subgraph.subgraphs ++ [s]}
  end
end
