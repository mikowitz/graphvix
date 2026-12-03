defmodule Graphvix.Edge do
  @moduledoc """
  An edge in a graph.

  Created by `Graphvix.add_edge/4`. `:from` and `:to` are the endpoints with
  ids and ports normalized to strings and compass points kept as given:
  `"a"`, `{"a", "p1"}`, `{"a", "p1", :ne}` or `{"a", nil, :ne}`.
  `:attributes` holds the edge's attributes, with string keys; a label is
  just the `"label"` attribute.
  """

  alias Graphvix.Builder

  @type endpoint ::
          String.t() | {String.t(), String.t()} | {String.t(), String.t() | nil, atom()}

  @type t :: %__MODULE__{
          from: endpoint(),
          to: endpoint(),
          attributes: %{optional(String.t()) => term()}
        }

  defstruct [:from, :to, attributes: %{}]

  @doc false
  # Use Graphvix.add_edge/4.
  def new(from, to, attrs \\ []) do
    %__MODULE__{
      from: endpoint(from),
      to: endpoint(to),
      attributes: Builder.attrs(attrs)
    }
  end

  @doc false
  def endpoint({node, port}), do: {Builder.id(node), Builder.id(port)}
  def endpoint({node, nil, compass}), do: {Builder.id(node), nil, compass}
  def endpoint({node, port, compass}), do: {Builder.id(node), Builder.id(port), compass}
  def endpoint(node), do: Builder.id(node)
end
