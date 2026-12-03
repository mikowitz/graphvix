defmodule Graphvix.Node do
  @moduledoc """
  A node occurrence in a graph, subgraph or cluster.

  Created by `Graphvix.add_node/3`, `Graphvix.Subgraph.add_node/3` and
  `Graphvix.Cluster.add_node/3`. `:id` is the node id as a string and
  `:attributes` its own attributes, with string keys.

  The same id may occur in several containers; each occurrence is a
  separate `Graphvix.Node`, and Graphviz combines them into one node.
  """

  @type t :: %__MODULE__{id: String.t(), attributes: %{optional(String.t()) => term()}}

  defstruct [:id, attributes: %{}]

  @doc false
  def new(id, attrs \\ %{}), do: %__MODULE__{id: id, attributes: attrs}
end
