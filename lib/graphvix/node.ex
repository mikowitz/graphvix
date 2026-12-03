defmodule Graphvix.Node do
  defstruct [:id, attributes: %{}]

  def new(id, attrs \\ %{}), do: %__MODULE__{id: id, attributes: attrs}
end
