defmodule Graphvix do
  @moduledoc """
  An Elixir interface to [Graphviz](https://graphviz.org/).

  Graphvix 2.0 models a graph as plain, immutable data. Every construction
  function returns a new graph, so graphs are built with pipes.
  """

  alias Graphvix.{Builder, Cluster, Edge, Graph, Render, Subgraph}

  def new(opts \\ []), do: Graph.new(opts)

  def add_node(%Graph{} = graph, node_id, attrs \\ []),
    do: Builder.add_node(graph, node_id, attrs)

  def add_edge(%Graph{} = graph, from, to, attrs \\ []) do
    %{graph | edges: graph.edges ++ [Edge.new(from, to, attrs)]}
  end

  def add_cluster(%Graph{} = graph, %Cluster{} = cluster) do
    %{graph | clusters: graph.clusters ++ [cluster]}
  end

  def add_subgraph(%Graph{} = graph, %Subgraph{} = subgraph) do
    %{graph | subgraphs: graph.subgraphs ++ [subgraph]}
  end

  def set_attributes(%Graph{} = graph, key, attrs \\ %{}) do
    attrs = Builder.attrs(attrs)

    attrs = Map.update(graph.attributes, key, attrs, &Map.merge(&1, attrs))
    %{graph | attributes: attrs}
  end

  defdelegate to_dot(graph), to: Render
  defdelegate write(graph, basename), to: Render
  defdelegate compile(graph, basename, format \\ :png), to: Render

  defdelegate warnings(graph), to: Graphvix.Warnings
end
