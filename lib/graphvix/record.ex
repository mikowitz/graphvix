defmodule Graphvix.Record do
  @moduledoc """
  A Graphviz [record label](https://graphviz.org/doc/info/shapes.html#record):
  a node drawn as a box divided into cells.

  Use a record as the value of a node's `label` attribute:

      import Graphvix.Record, only: [column: 1]
      alias Graphvix.Record

      record = Record.new(["a", column(["b", {"port_c", "c"}]), "d"])

      Graphvix.new()
      |> Graphvix.add_node("r", label: record)
      |> Graphvix.add_edge({"r", "port_c"}, "x")

  The node is rendered with `shape="record"` unless its own attributes set
  a shape (use `"Mrecord"` for rounded corners). Any other shape prints the
  record syntax as literal text, which `Graphvix.warnings/1` reports, as it
  does a record used as any label other than a node's own.

  ## Bodies

    * A string is a single cell.
    * A list is a row of cells, the same as `row/1`.
    * `column/1` stacks cells vertically.
    * Rows and columns nest to any depth; each nesting level flips the
      direction.
    * A cell `{port, text}` names the cell `port`, so an edge can attach to
      it with an endpoint such as `{"r", port}`.

  Cell text and port names are escaped, so `{`, `}`, `|`, `<` and `>` are
  always literal characters. Other backslashes are left as written, so
  Graphviz escapes such as `\\n` and `\\l` keep working.
  """

  @typedoc "A cell: text, a `{port, text}` pair, or a nested row or column."
  @type cell :: String.t() | {String.t(), String.t()} | body()

  @typedoc "A row or column of cells."
  @type body :: {:row, [cell()]} | {:col, [cell()]}

  @type t :: %__MODULE__{body: String.t() | body()}

  defstruct [:body]

  @doc """
  Creates a record from a body.

  A string becomes a single cell; a list becomes a row (see `row/1`).

  ## Examples

      iex> Graphvix.Record.new(["a", "b", "c"]) |> Graphvix.Record.to_label()
      "a | b | c"

      iex> Graphvix.Record.new("a | b") |> Graphvix.Record.to_label()
      ~S(a \\| b)

  """
  @spec new(String.t() | [cell()] | body()) :: t()
  def new(body) when is_list(body), do: %__MODULE__{body: row(body)}
  def new(body), do: %__MODULE__{body: body}

  @doc """
  Groups cells into a column, stacked vertically.

  ## Examples

      iex> import Graphvix.Record, only: [column: 1, row: 1]
      iex> Graphvix.Record.new(row(["a", column(["b", "c"])])) |> Graphvix.Record.to_label()
      "a | { b | c }"

  """
  @spec column([cell()]) :: body()
  def column(body), do: {:col, body}

  @doc """
  Groups cells into a row, side by side.

  `new/1` treats a plain list as a row, so `row/1` is needed only inside a
  column.

  ## Examples

      iex> import Graphvix.Record, only: [column: 1, row: 1]
      iex> Graphvix.Record.new(column(["a", row(["b", "c"])])) |> Graphvix.Record.to_label()
      "{ a | { b | c } }"

  """
  @spec row([cell()]) :: body()
  def row(body), do: {:row, body}

  @doc """
  Returns every port name in the record, at any depth, in definition order.

  ## Examples

      iex> import Graphvix.Record, only: [column: 1]
      iex> Graphvix.Record.new([{"a", "x"}, column(["y", {"b", "z"}])]) |> Graphvix.Record.ports()
      ["a", "b"]

  """
  @spec ports(t()) :: [String.t()]
  def ports(%__MODULE__{body: body}), do: collect_ports(body) |> List.flatten()

  @doc """
  Returns the record label text, escaped, without surrounding quotes.

  `Graphvix.to_dot/1` quotes this text when it renders the label.

  ## Examples

      iex> Graphvix.Record.new([{"p", "x"}, "y"]) |> Graphvix.Record.to_label()
      "<p> x | y"

  """
  @spec to_label(t() | String.t() | body()) :: String.t()
  def to_label(%__MODULE__{body: body}), do: to_label(body)

  def to_label(body) when is_binary(body), do: escape(body)
  def to_label({:row, body}), do: join(body)
  def to_label({:col, _} = col), do: wrap(col)

  defp join(cells), do: Enum.map_join(cells, " | ", &wrap/1)

  defp wrap({type, body}) when type in [:row, :col], do: "{ #{join(body)} }"
  defp wrap({port, body}) when is_binary(body), do: "<#{escape(port)}> #{escape(body)}"
  defp wrap(body), do: escape(body)

  defp collect_ports({type, cells}) when type in [:row, :col] do
    Enum.map(cells, &collect_ports/1)
  end

  defp collect_ports({port, _}), do: port
  defp collect_ports(_), do: []

  defp escape(text) do
    ~r/(\\+)(?=[{}|<>]|\z)/
    |> Regex.replace(text, fn _, run -> run <> run end)
    |> String.replace(~r/([{}|<>])/, "\\\\\\1")
  end

  defimpl Inspect do
    def inspect(%@for{} = record, _opts) do
      "\"" <> @for.to_label(record) <> "\""
    end
  end
end
