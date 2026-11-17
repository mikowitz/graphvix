defmodule Graphvix.Edge do
  alias Graphvix.Builder

  defstruct [:from, :to, attributes: %{}]

  def new(from, to, attrs \\ []) do
    %__MODULE__{
      from: endpoint(from),
      to: endpoint(to),
      attributes: Builder.attrs(attrs)
    }
  end

  def endpoint({node, port}), do: {Builder.id(node), Builder.id(port)}
  def endpoint({node, nil, compass}), do: {Builder.id(node), nil, compass}
  def endpoint({node, port, compass}), do: {Builder.id(node), Builder.id(port), compass}
  def endpoint(node), do: Builder.id(node)
end
