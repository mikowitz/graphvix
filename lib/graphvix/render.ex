defmodule Graphvix.Render do
  @moduledoc """
  Turns a `Graphvix.Graph` into DOT text, writes it to disk and compiles it
  with Graphviz's `dot`.

  Call these through `Graphvix.to_dot/1`, `Graphvix.write/2` and
  `Graphvix.compile/3`, which delegate here.

  ## Warnings

  Each output call computes `Graphvix.warnings/1` and logs every entry once
  with `Logger.warning/1`, before returning the text, writing the file or
  running `dot`. Warnings never stop output.

  ## Output format

  The DOT text is fixed byte for byte, so output is reproducible and
  diffable:

    * The graph is always named `G`: `digraph G {`, `graph G {`, or either
      prefixed by `strict `.
    * Inside every block, statements come in this order: graph attributes,
      the `node [...]` default, the `edge [...]` default (root only),
      subgraphs, clusters, the block's own nodes, then edges (root only).
      Within each kind, statements are in the order they were added.
    * Each statement is on its own line, indented two spaces per level and
      ending in `;`. Blocks close with a bare `}`. There are no blank lines,
      and the text ends with `}` and a newline.
    * Graph attributes are one `key="value";` line each; node and edge
      attributes and defaults are a ` [k="v", k2="v2"]` list. Keys are
      sorted, and an empty list is left out. `nil` values are left out.
    * Ids, names, ports and values are double-quoted. A `"` gets a backslash
      unless it is already escaped, and a trailing backslash is doubled so
      the closing quote always closes; other backslashes are left as
      written, so Graphviz escapes such as `\\n` and `\\l` work.
    * Numbers, atoms and booleans are rendered as quoted text
      (`fontsize: 10` → `fontsize="10"`). Values are never otherwise
      rewritten.
    * A subgraph is `subgraph "<id>"`; a cluster is `subgraph "cluster_<id>"`.
    * Endpoints render as `"a"`, `"a":"p"`, `"a":"p":ne` and `"a":ne`. An
      invalid compass point is left out.
    * A `Graphvix.Record` label is rendered as a quoted string and a
      `Graphvix.HTMLRecord` label as `<...>`. A node whose own label is a
      record gets `shape="record"` (or `shape="plaintext"` for an HTML
      record) unless the node sets its own shape.

  For example:

  ```dot
  strict digraph G {
    rankdir="LR";
    node [shape="box"];
    subgraph "s1" {
      rank="same";
      "c";
      "d";
    }
    subgraph "cluster_outer" {
      label="Outer";
      "a" [label="Start"];
    }
    "a" [style="filled"];
    "a" -> "c";
  }
  ```
  """

  require Logger

  alias Graphvix.{Cluster, Graph, HTMLRecord, Record, Subgraph}

  @compass_points ~w(n ne e se s sw w nw c _)a

  @doc "Returns the graph as DOT text, logging its warnings. See `Graphvix.to_dot/1`."
  @spec to_dot(Graph.t()) :: String.t()
  def to_dot(%Graph{} = g) do
    log_warnings(g)
    dot(g)
  end

  @doc "Writes the DOT text to `basename.dot`. See `Graphvix.write/2`."
  @spec write(Graph.t(), Path.t()) :: :ok | {:error, term()}
  def write(%Graph{} = g, basename) do
    File.write(basename <> ".dot", to_dot(g))
  end

  @doc "Writes `basename.dot` and compiles it with `dot`. See `Graphvix.compile/3`."
  @spec compile(Graph.t(), Path.t(), atom()) :: {:ok, Path.t()} | {:error, term()}
  def compile(%Graph{} = g, basename, format \\ :png) do
    output = "#{basename}.#{format}"

    with :ok <- write(g, basename),
         {:ok, dot} <- find_dot(),
         {_, 0} <-
           System.cmd(dot, ["-T#{format}", "-o", output, basename <> ".dot"],
             stderr_to_stdout: true
           ) do
      {:ok, output}
    else
      {:error, reason} -> {:error, reason}
      {out, status} -> {:error, {:dot_failed, status, out}}
    end
  end

  defp find_dot do
    case System.find_executable("dot") do
      nil -> {:error, "cannot find `dot` on $PATH"}
      path -> {:ok, path}
    end
  end

  defp log_warnings(g) do
    for warning <- Graphvix.warnings(g), do: Logger.warning(inspect(warning))
    :ok
  end

  # -- DOT text ------------------------------------------------------------------

  defp dot(%Graph{} = g) do
    strict = if g.strict, do: "strict ", else: ""
    type = if g.digraph, do: "digraph", else: "graph"
    edge_op = if g.digraph, do: "->", else: "--"

    lines =
      ["#{strict}#{type} G {"] ++
        block_body(g, 1) ++
        Enum.map(g.edges, &line(1, edge(&1, edge_op))) ++
        ["}"]

    Enum.join(lines, "\n") <> "\n"
  end

  # graph attributes, node default, edge default, subgraphs, clusters, nodes
  defp block_body(block, depth) do
    attrs = block.attributes

    Enum.map(sorted(attrs[:graph]), fn {k, v} -> line(depth, "#{k}=#{value(v)};") end) ++
      default(depth, "node", attrs[:node]) ++
      default(depth, "edge", attrs[:edge]) ++
      Enum.flat_map(block.subgraphs, &subblock(&1, depth)) ++
      Enum.flat_map(block.clusters, &subblock(&1, depth)) ++
      Enum.map(block.nodes, &line(depth, node_statement(&1)))
  end

  defp subblock(block, depth) do
    [line(depth, "subgraph #{quote_string(name(block))} {")] ++
      block_body(block, depth + 1) ++
      [line(depth, "}")]
  end

  defp default(depth, kind, attrs) do
    case sorted(attrs) do
      [] -> []
      list -> [line(depth, "#{kind} [#{attr_list(list)}];")]
    end
  end

  defp node_statement(node) do
    attrs = present(node.attributes)

    attrs =
      case attrs["label"] do
        %Record{} -> Map.put_new(attrs, "shape", "record")
        %HTMLRecord{} -> Map.put_new(attrs, "shape", "plaintext")
        _ -> attrs
      end

    quote_string(node.id) <> attr_suffix(attrs) <> ";"
  end

  defp edge(edge, op) do
    "#{endpoint(edge.from)} #{op} #{endpoint(edge.to)}#{attr_suffix(edge.attributes)};"
  end

  defp attr_suffix(attrs) do
    case sorted(attrs) do
      [] -> ""
      list -> " [" <> attr_list(list) <> "]"
    end
  end

  defp attr_list(list), do: Enum.map_join(list, ", ", fn {k, v} -> "#{k}=#{value(v)}" end)

  defp sorted(nil), do: []
  defp sorted(attrs), do: attrs |> present() |> Enum.sort_by(&elem(&1, 0))

  defp present(attrs), do: attrs |> Enum.reject(fn {_, v} -> is_nil(v) end) |> Map.new()

  defp endpoint({node, port}), do: quote_string(node) <> ":" <> quote_string(port)
  defp endpoint({node, nil, compass}), do: compass(quote_string(node), compass)

  defp endpoint({node, port, compass}),
    do: compass(quote_string(node) <> ":" <> quote_string(port), compass)

  defp endpoint(node), do: quote_string(node)

  defp compass(text, compass) when compass in @compass_points, do: "#{text}:#{compass}"
  defp compass(text, _invalid), do: text

  defp name(%Subgraph{id: id}), do: id
  defp name(%Cluster{id: id}), do: "cluster_" <> id

  defp value(%HTMLRecord{} = v), do: "<" <> HTMLRecord.to_label(v) <> ">"
  defp value(%Record{} = v), do: quote_string(Record.to_label(v))
  defp value(v), do: quote_string(to_string(v))

  # Indents one statement. Never re-split: quoted ids may contain newlines.
  defp line(depth, text), do: String.duplicate("  ", depth) <> text

  @doc false
  def quote_string(text) do
    escaped =
      Regex.replace(~r/(\\*)"/, text, fn _, run ->
        if rem(byte_size(run), 2) == 0, do: run <> ~S(\"), else: run <> ~S(")
      end)

    escaped =
      case Regex.run(~r/\\+\z/, escaped) do
        [run] when rem(byte_size(run), 2) == 1 -> escaped <> "\\"
        _ -> escaped
      end

    ~s("#{escaped}")
  end
end
