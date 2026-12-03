defmodule Graphvix.Graph do
  @type t :: %__MODULE__{}

  defstruct edges: [],
            nodes: [],
            digraph: true,
            strict: false,
            subgraphs: [],
            clusters: [],
            attributes: %{graph: %{}, node: %{}, edge: %{}}

  def new(opts \\ []) do
    digraph = Keyword.get(opts, :digraph, true)
    strict = Keyword.get(opts, :strict, false)

    %__MODULE__{
      digraph: digraph,
      strict: strict
    }
  end
end
