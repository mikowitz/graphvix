defmodule Graphvix.Builder do
  @moduledoc false
  # Shared construction helpers for Graphvix, Graphvix.Subgraph and
  # Graphvix.Cluster: id and attribute-key normalization, and node merging.

  alias Graphvix.Node

  def id(id) when is_binary(id), do: id
  def id(id) when is_atom(id) and not is_nil(id), do: Atom.to_string(id)
  def id(id) when is_number(id), do: to_string(id)

  def attrs(attrs) do
    Map.new(attrs, fn {k, v} -> {to_string(k), v} end)
  end

  def add_node(%{nodes: nodes} = parent, node_id, attrs) do
    node_id = id(node_id)
    attrs = attrs(attrs)

    nodes =
      case Enum.find_index(nodes, &(&1.id == node_id)) do
        nil ->
          nodes ++ [Node.new(node_id, attrs)]

        idx ->
          List.update_at(nodes, idx, fn node ->
            %{node | attributes: Map.merge(node.attributes, attrs)}
          end)
      end

    %{parent | nodes: nodes}
  end
end
