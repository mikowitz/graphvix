defmodule Graphvix.HTMLRecord do
  @moduledoc """
  A Graphviz [HTML-like label](https://graphviz.org/doc/info/shapes.html#html):
  a table of rows and cells.

  Use an HTML record as the value of a `label` attribute:

      import Graphvix.HTMLRecord, only: [tr: 1, td: 1, td: 2, font: 1, font: 2, br: 0]
      alias Graphvix.HTMLRecord

      table =
        HTMLRecord.new(
          [
            tr([td("a", rowspan: 2), td(font("bold", face: "Helvetica-Bold"))]),
            tr([td(["line one", br(), "line two"], port: "p")])
          ],
          border: 0
        )

      Graphvix.new()
      |> Graphvix.add_node("h", label: table)
      |> Graphvix.add_edge({"h", "p"}, "x")

  A node whose own label is an HTML record is rendered with
  `shape="plaintext"` unless its own attributes set a shape. Unlike
  `Graphvix.Record`, HTML records work as the label of any element: graph,
  subgraph, cluster, node or edge.

  ## Content

  Cell content may be a string, an element (`font/2`, `br/0`), a list of
  them, or a nested `HTMLRecord`, which renders as a table inside the cell.
  Text is escaped as HTML entities, so `&`, `<` and `>` are always literal.

  ## Attributes

  Attributes are keyword lists. Underscores in names become hyphens
  (`point_size:` renders `point-size="..."`), and values are rendered as
  quoted, escaped text in the order given. `allowed_attributes/1` lists the
  attributes Graphvix knows for each element; `Graphvix.warnings/1` reports
  any others on a node's label.

  The label renders as one line of markup (see `to_label/1`).
  """

  @typedoc "Cell content: text, an element, a nested table, or a list of them."
  @type content ::
          String.t() | element() | t() | [String.t() | element() | t()]

  @typedoc "A row, cell, font or line break, as built by `tr/2`, `td/2`, `font/2` and `br/0`."
  @type element ::
          {:tr, [element()], keyword()}
          | {:td, content(), keyword()}
          | {:font, content(), keyword()}
          | {:br}

  @type t :: %__MODULE__{body: [element()], attrs: keyword()}

  @allowed_attributes [
    table:
      ~w(align bgcolor border cellborder cellpadding cellspacing color columns fixedsize gradientangle height href id port rows sides style target title tooltip valign width),
    td:
      ~w(align balign bgcolor border cellpadding cellspacing color colspan fixedsize gradientangle height href id port rowspan sides style target title tooltip valign width),
    font: ~w(color face point-size)
  ]

  defstruct [:body, attrs: []]

  @doc """
  Creates a table from a list of rows, with optional table attributes.

  ## Examples

      iex> import Graphvix.HTMLRecord, only: [tr: 1, td: 1]
      iex> Graphvix.HTMLRecord.new([tr([td("a"), td("b")])], border: 0)
      ...> |> Graphvix.HTMLRecord.to_label()
      ~s(<table border="0"><tr><td>a</td><td>b</td></tr></table>)

  """
  @spec new([element()], keyword()) :: t()
  def new(body, attrs \\ []), do: %__MODULE__{body: body, attrs: attrs}

  @doc """
  Creates a table row from a list of cells.
  """
  @spec tr([element()], keyword()) :: element()
  def tr(body, attrs \\ []), do: {:tr, body, attrs}

  @doc """
  Creates a table cell.

  Give the cell a `port:` attribute so an edge can attach to it with an
  endpoint such as `{"node", "port"}`.

  ## Examples

      iex> import Graphvix.HTMLRecord, only: [tr: 1, td: 2]
      iex> Graphvix.HTMLRecord.new([tr([td("a & b", port: "p1", colspan: 2)])])
      ...> |> Graphvix.HTMLRecord.to_label()
      ~s(<table><tr><td port="p1" colspan="2">a &amp; b</td></tr></table>)

  """
  @spec td(content(), keyword()) :: element()
  def td(body, attrs \\ []), do: {:td, body, attrs}

  @doc """
  Wraps content in a `<font>` element, with optional attributes.

  ## Examples

      iex> import Graphvix.HTMLRecord, only: [font: 1, font: 2]
      iex> Graphvix.HTMLRecord.to_label(font("big", point_size: 20))
      ~s(<font point-size="20">big</font>)
      iex> Graphvix.HTMLRecord.to_label(font("plain"))
      "<font>plain</font>"

  """
  @spec font(content(), keyword()) :: element()
  def font(body, attrs \\ []), do: {:font, body, attrs}

  @doc """
  A forced line break, rendered `<br/>`.
  """
  @spec br() :: element()
  def br, do: {:br}

  @doc """
  Returns every `port` in the table, including ports on the table itself
  and in nested tables, in definition order.

  ## Examples

      iex> import Graphvix.HTMLRecord, only: [tr: 1, td: 2]
      iex> nested = Graphvix.HTMLRecord.new([tr([td("y", port: "inner")])])
      iex> Graphvix.HTMLRecord.new([tr([td("x", port: "outer"), td(nested, [])])])
      ...> |> Graphvix.HTMLRecord.ports()
      ["outer", "inner"]

  """
  @spec ports(t()) :: [term()]
  def ports(%__MODULE__{} = record),
    do: collect_ports(record) |> List.flatten() |> Enum.reject(&is_nil/1)

  defp collect_ports(cells) when is_list(cells), do: Enum.map(cells, &collect_ports/1)
  defp collect_ports(%__MODULE__{body: body, attrs: attrs}), do: collect_ports(body, attrs)
  defp collect_ports({_, body, attrs}), do: collect_ports(body, attrs)
  defp collect_ports(_), do: []

  defp collect_ports(body, attrs), do: [attrs[:port] | collect_ports(body)]

  @doc """
  Returns the attribute names Graphvix knows for `:table`, `:td` or
  `:font`, hyphenated, as documented by Graphvix 1.x.

  ## Examples

      iex> Graphvix.HTMLRecord.allowed_attributes(:font)
      ["color", "face", "point-size"]

  """
  @spec allowed_attributes(:table | :td | :font) :: [String.t()]
  def allowed_attributes(type), do: @allowed_attributes[type]

  @doc """
  Returns the label as one line of HTML-like markup, without the outer
  `<` `>` that DOT wraps around it.

  Accepts a table or any element or content inside one.
  """
  @spec to_label(t() | content()) :: String.t()
  def to_label(%__MODULE__{body: body, attrs: attrs}),
    do: "<table#{build_attrs(attrs)}>#{to_label(body)}</table>"

  def to_label(body) when is_binary(body), do: escape(body)
  def to_label(body) when is_list(body), do: Enum.map_join(body, "", &to_label/1)

  def to_label({type, body, attrs}) when type in [:tr, :td],
    do: "<#{type}#{build_attrs(attrs)}>#{to_label(body)}</#{type}>"

  def to_label({:br}), do: "<br/>"

  def to_label({:font, body, attrs}) do
    attrs = build_attrs(attrs)
    "<font#{attrs}>#{to_label(body)}</font>"
  end

  defp build_attrs([]), do: ""

  defp build_attrs(attrs),
    do:
      " " <>
        Enum.map_join(attrs, " ", fn {k, v} ->
          "#{format_key(k)}=#{inspect(escape(to_string(v)))}"
        end)

  defp format_key(k), do: to_string(k) |> String.replace("_", "-")

  defp escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end

  defimpl Inspect do
    def inspect(%@for{} = record, _opts) do
      "<" <> @for.to_label(record) <> ">"
    end
  end
end
