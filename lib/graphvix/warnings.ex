defmodule Graphvix.Warnings do
  @moduledoc """
  Finds the things Graphviz silently tolerates or silently resolves.

  Call this through `Graphvix.warnings/1`. It is pure: it returns a list of
  tagged tuples and never logs, raises or touches the file system.
  `Graphvix.to_dot/1`, `Graphvix.write/2` and `Graphvix.compile/3` log the
  list when a graph is output. Warnings can only be computed once the whole
  graph exists, because subgraphs and clusters are built inside-out.

  The tuple shapes below are stable, so callers can pattern-match on them.

  ## Targets and paths

  Attribute warnings name a `t:target/0`:

    * `:graph` - the root graph's attributes.
    * `{:subgraph, path}`, `{:cluster, path}` - a subgraph's or cluster's
      graph attributes.
    * `{:node_default, path}`, `{:edge_default, path}` - a `node [...]` or
      `edge [...]` default.
    * `{:node, node_id}` - a node's own attributes.
    * `{:edge, from, to}` - an edge's attributes.

  A `t:path/0` is the list of **emitted** names of the blocks enclosing a
  statement, outermost first, including plain subgraphs:
  `["cluster_outer", "s1"]`. `[]` is the root. A subgraph's or cluster's own
  path ends with its own name.

  ## Kinds

    * `{:unknown_attribute, target, key}` - Graphviz does not know the
      attribute (`colour`, `Color`), so it is ignored. Checked against
      `Graphvix.Attributes`.
    * `{:unsupported_attribute, target, key}` - a known attribute on an
      element that does not use it, such as `rank` on the root graph or
      `shape` on an edge.
    * `{:multiple_clusters, node_id, kept: path, ignored: [path]}` - the node
      is listed in clusters that do not contain each other. Graphviz keeps
      it in the first one it reads and silently drops it from the rest.
    * `{:nested_clusters, node_id, placed: path, also: [path]}` - the node is
      listed in a cluster and in a cluster nested inside it. Graphviz places
      it in the deepest one.
    * `{:duplicate_name, name, [path]}` - two subgraphs or clusters have the
      same emitted name. DOT names are global, so they merge into one.
    * `{:unknown_port, {from, to}, node_id, port}` - an edge uses a port that
      no occurrence of the node defines in its `Graphvix.Record` or
      `Graphvix.HTMLRecord` label. Graphviz attaches the edge to the node
      itself.
    * `{:record_shape, node_id, shape}` - a node with a `Graphvix.Record`
      label sets a shape other than `record` or `Mrecord`, so the record
      syntax is printed as text.
    * `{:unknown_html_attribute, node_id, element, key}` - an attribute on a
      `:table`, `:td` or `:font` that is not in
      `Graphvix.HTMLRecord.allowed_attributes/1`.
    * `{:conflicting_attribute, node_id, key, winner: {path, value}, others:
      [{path, value}]}` - occurrences of the node in different blocks set the
      attribute to different values. Graphviz uses the value it reads last,
      `winner`. A block's own nodes are rendered after its nested blocks, so
      the root's value wins over a cluster's.
    * `{:record_label_misplaced, target}` - a `Graphvix.Record` used as a
      label anywhere other than a node's own label, where it is printed as
      text.
    * `{:invalid_compass_point, {from, to}, node_id, value}` - a compass
      point that is not one of `:n :ne :e :se :s :sw :w :nw :c :_`. It is
      left out of the output.

  `nil`-valued attributes are treated as not set. Attribute values are not
  validated.

  ## Cluster placement

  Placement warnings predict where Graphviz puts each node, and agree with
  `dot` 13.0.0. A node's occurrences are walked in the order Graphviz reads
  them, and only occurrences in clusters count. A subgraph is treated as a
  cluster when its id starts with `cluster` in any case, or when it sets
  `cluster: true`. Occurrences at the root, in plain subgraphs, or as edge
  endpoints never anchor a node, so declaring every node at the root and
  then grouping them never warns.

  Unless the root graph sets `newrank: true`, a subgraph with a non-empty
  `rank` pins its nodes to the cluster enclosing it (or the root), taking
  them out of any cluster outside it.

  ## Order

  The list is ordered by the position, in the rendered output, of the
  statement each warning concerns (for placement and conflict warnings, the
  node's first occurrence). Ties are broken by kind, in the order listed
  above, then by attribute key, an edge's `from` before its `to`, and HTML
  attributes in the order the label renders them.

  ## Example

      alias Graphvix.Cluster

      Graphvix.new()
      |> Graphvix.add_cluster(Cluster.new("1") |> Cluster.add_node("a"))
      |> Graphvix.add_cluster(Cluster.new("2") |> Cluster.add_node("a"))
      |> Graphvix.add_node("b", colour: "red")
      |> Graphvix.warnings()
      #=> [
      #=>   {:multiple_clusters, "a", kept: ["cluster_1"], ignored: [["cluster_2"]]},
      #=>   {:unknown_attribute, {:node, "b"}, "colour"}
      #=> ]
  """

  @typedoc "Emitted names of the enclosing blocks, outermost first; `[]` is the root."
  @type path :: [String.t()]

  @typedoc "The element an attribute warning concerns."
  @type target ::
          :graph
          | {:subgraph, path()}
          | {:cluster, path()}
          | {:node, String.t()}
          | {:edge, Graphvix.Edge.endpoint(), Graphvix.Edge.endpoint()}
          | {:node_default, path()}
          | {:edge_default, path()}

  @typedoc "One warning. See the module documentation for each kind."
  @type warning ::
          {:unknown_attribute, target(), String.t()}
          | {:unsupported_attribute, target(), String.t()}
          | {:multiple_clusters, String.t(), [kept: path(), ignored: [path()]]}
          | {:nested_clusters, String.t(), [placed: path(), also: [path()]]}
          | {:duplicate_name, String.t(), [path()]}
          | {:unknown_port, {Graphvix.Edge.endpoint(), Graphvix.Edge.endpoint()}, String.t(),
             String.t()}
          | {:record_shape, String.t(), term()}
          | {:unknown_html_attribute, String.t(), :table | :td | :font, String.t()}
          | {:conflicting_attribute, String.t(), String.t(),
             [winner: {path(), term()}, others: [{path(), term()}]]}
          | {:record_label_misplaced, target()}
          | {:invalid_compass_point, {Graphvix.Edge.endpoint(), Graphvix.Edge.endpoint()},
             String.t(), term()}

  alias Graphvix.{Attributes, Cluster, Graph, HTMLRecord, Record, Subgraph}

  @compass_points ~w(n ne e se s sw w nw c _)a

  # Tie-break order within one statement: the order the kinds appear in the intent.
  @kind_rank [
               :unknown_attribute,
               :unsupported_attribute,
               :multiple_clusters,
               :nested_clusters,
               :duplicate_name,
               :unknown_port,
               :record_shape,
               :unknown_html_attribute,
               :conflicting_attribute,
               :record_label_misplaced,
               :invalid_compass_point
             ]
             |> Enum.with_index()
             |> Map.new()

  @doc "Returns the warnings for `graph`. See `Graphvix.warnings/1`."
  @spec warnings(Graph.t()) :: [warning()]
  def warnings(%Graph{} = graph) do
    statements = graph |> statements() |> Enum.with_index()
    newrank = truthy?(attrs(graph.attributes, :graph)["newrank"])

    nodes = for {{:node, occ}, pos} <- statements, do: Map.put(occ, :pos, pos)
    blocks = for {{:block, block, _, _, _}, pos} <- statements, do: Map.put(block, :pos, pos)
    by_id = group_by_ordered(nodes, & &1.id)

    local =
      Enum.flat_map(statements, fn {stmt, pos} ->
        for w <- check(stmt, Map.new(by_id)), do: {pos, w}
      end)

    (local ++
       placement_warnings(by_id, newrank) ++
       conflict_warnings(by_id) ++
       duplicate_warnings(blocks))
    |> Enum.sort_by(fn {pos, w} -> {pos, Map.fetch!(@kind_rank, elem(w, 0))} end)
    |> Enum.map(&elem(&1, 1))
  end

  # -- render-order walk -------------------------------------------------------

  # Mirrors graphvix.render I2/I3: attrs, node default, edge default (root
  # only), subgraphs, clusters, own nodes, edges (root only).
  defp statements(%Graph{} = g) do
    [
      {:attrs, :graph, :G, attrs(g.attributes, :graph)},
      {:attrs, {:node_default, []}, :N, attrs(g.attributes, :node)},
      {:attrs, {:edge_default, []}, :E, attrs(g.attributes, :edge)}
    ] ++
      children(g, [], []) ++
      node_statements(g.nodes, [], []) ++
      Enum.map(g.edges, &{:edge, &1})
  end

  defp children(parent, path, chain) do
    addr = if chain == [], do: [], else: List.last(chain).addr

    subs =
      parent.subgraphs
      |> Enum.with_index()
      |> Enum.flat_map(fn {b, i} -> block_statements(b, addr ++ [{:s, i}], path, chain) end)

    clus =
      parent.clusters
      |> Enum.with_index()
      |> Enum.flat_map(fn {b, i} -> block_statements(b, addr ++ [{:c, i}], path, chain) end)

    subs ++ clus
  end

  defp block_statements(block, addr, path, chain) do
    own_path = path ++ [name(block)]
    graph_attrs = attrs(block.attributes, :graph)
    cluster? = cluster?(block, graph_attrs)

    desc = %{
      addr: addr,
      cluster?: cluster?,
      rank?: not cluster? and present?(graph_attrs["rank"])
    }

    {target, letter} =
      case block do
        %Cluster{} -> {{:cluster, own_path}, :C}
        %Subgraph{} -> {{:subgraph, own_path}, if(cluster?, do: :C, else: :S)}
      end

    chain = chain ++ [desc]

    [
      {:block, %{name: name(block), path: own_path}, target, letter, graph_attrs},
      {:attrs, {:node_default, own_path}, :N, attrs(block.attributes, :node)}
    ] ++
      children(block, own_path, chain) ++
      node_statements(block.nodes, own_path, chain)
  end

  defp node_statements(nodes, path, chain) do
    for node <- nodes do
      {:node, %{id: node.id, attrs: present(node.attributes), path: path, chain: chain}}
    end
  end

  # -- per-statement checks (I2, I3, I9, I10, I11, I13, I14) -------------------

  defp check({:attrs, target, letter, attrs}, _), do: attribute_checks(target, letter, attrs)

  defp check({:block, _, target, letter, attrs}, _), do: attribute_checks(target, letter, attrs)

  defp check({:node, %{id: id, attrs: attrs}}, _) do
    attribute_checks({:node, id}, :N, attrs, false) ++
      record_shape(id, attrs) ++
      html_checks(id, attrs["label"])
  end

  defp check({:edge, edge}, by_id) do
    pair = {edge.from, edge.to}
    endpoints = [edge.from, edge.to]

    attribute_checks({:edge, edge.from, edge.to}, :E, edge.attributes) ++
      for(
        {id, port} <- Enum.map(endpoints, &port/1),
        port != nil,
        port not in ports(by_id, id),
        do: {:unknown_port, pair, id, port}
      ) ++
      for(
        {id, compass} <- Enum.map(endpoints, &compass/1),
        compass != nil,
        compass not in @compass_points,
        do: {:invalid_compass_point, pair, id, compass}
      )
  end

  defp attribute_checks(target, letter, attrs, label_checked? \\ true) do
    attrs = present(attrs)

    key_checks =
      for key <- attrs |> Map.keys() |> Enum.sort(), reduce: [] do
        acc ->
          case Attributes.lookup(key) do
            :error ->
              acc ++ [{:unknown_attribute, target, key}]

            {:ok, letters} when is_list(letters) ->
              acc ++ unsupported(letter, letters, target, key)
          end
      end

    misplaced =
      if label_checked? and match?(%Record{}, attrs["label"]),
        do: [{:record_label_misplaced, target}],
        else: []

    key_checks ++ misplaced
  end

  defp unsupported(letter, letters, target, key) do
    if letter in letters, do: [], else: [{:unsupported_attribute, target, key}]
  end

  defp record_shape(id, %{"label" => %Record{}, "shape" => shape}) do
    if to_string(shape) in ["record", "Mrecord"], do: [], else: [{:record_shape, id, shape}]
  end

  defp record_shape(_, _), do: []

  defp html_checks(id, %HTMLRecord{} = label),
    do: Enum.map(html_attrs(label), &Tuple.insert_at(&1, 1, id))

  defp html_checks(_, _), do: []

  # unknown HTML attributes in the order the label renders them
  defp html_attrs(%HTMLRecord{body: body, attrs: attrs}),
    do: unknown_html(:table, attrs) ++ html_attrs(body)

  defp html_attrs(list) when is_list(list), do: Enum.flat_map(list, &html_attrs/1)
  defp html_attrs({:tr, body, _}), do: html_attrs(body)

  defp html_attrs({el, body, attrs}) when el in [:td, :font],
    do: unknown_html(el, attrs) ++ html_attrs(body)

  defp html_attrs(_), do: []

  defp unknown_html(element, attrs) do
    allowed = HTMLRecord.allowed_attributes(element)

    for {k, v} <- attrs,
        v != nil,
        key = k |> to_string() |> String.replace("_", "-"),
        key not in allowed,
        do: {:unknown_html_attribute, element, key}
  end

  defp port({id, port}), do: {id, port}
  defp port({id, port, _}), do: {id, port}
  defp port(id), do: {id, nil}

  defp compass({id, _, compass}), do: {id, compass}
  defp compass(id), do: {id, nil}

  defp ports(by_id, id) do
    by_id
    |> Map.get(id, [])
    |> Enum.flat_map(fn occ ->
      case occ.attrs["label"] do
        %Record{} = r -> Record.ports(r)
        %HTMLRecord{} = h -> HTMLRecord.ports(h)
        _ -> []
      end
    end)
    |> Enum.map(&to_string/1)
  end

  # -- placement (I4, I5, I6, I7) ------------------------------------------------

  defp placement_warnings(by_id, newrank) do
    Enum.flat_map(by_id, fn {id, occs} ->
      pos = hd(occs).pos

      occs =
        Enum.map(occs, fn occ ->
          {kind, cluster} = occurrence_cluster(occ.chain, newrank)
          %{path: occ.path, kind: kind, cluster: cluster}
        end)

      for w <- placement(id, occs), do: {pos, w}
    end)
  end

  # {:rank | :plain, address of the occurrence's cluster or nil}
  defp occurrence_cluster(chain, newrank) do
    case if(newrank, do: nil, else: Enum.find_index(chain, & &1.rank?)) do
      nil -> {:plain, innermost_cluster(chain)}
      i -> {:rank, innermost_cluster(Enum.take(chain, i))}
    end
  end

  defp innermost_cluster(chain) do
    case chain |> Enum.filter(& &1.cluster?) |> List.last() do
      nil -> nil
      desc -> desc.addr
    end
  end

  defp placement(id, occs) do
    case place(occs) do
      nil ->
        []

      {placement, setter} ->
        counted = Enum.reject(occs, &is_nil(&1.cluster))

        ignored =
          Enum.reject(counted, &(placement != :root and ancestor_or_self?(&1.cluster, placement)))

        also =
          Enum.filter(counted, &(placement != :root and strict_ancestor?(&1.cluster, placement)))

        multiple =
          if ignored == [],
            do: [],
            else: [
              {:multiple_clusters, id, kept: setter.path, ignored: Enum.map(ignored, & &1.path)}
            ]

        nested =
          if also == [],
            do: [],
            else: [{:nested_clusters, id, placed: setter.path, also: Enum.map(also, & &1.path)}]

        multiple ++ nested
    end
  end

  # The I4 walk. Returns nil (no placement) or {placement, setting occurrence},
  # where placement is a cluster address or :root.
  defp place(occs) do
    case Enum.reduce_while(occs, {nil, false, nil}, &place_step/2) do
      {nil, _, _} -> nil
      {placement, _, setter} -> {placement, setter}
    end
  end

  # One step of the I4 walk; the accumulator is {placement, pinned?, setter}.
  # (1) a rank occurrence with no cluster pins the root and ends the walk
  defp place_step(%{kind: :rank, cluster: nil} = occ, _), do: {:halt, {:root, true, occ}}
  # occurrences with no cluster are skipped
  defp place_step(%{cluster: nil}, acc), do: {:cont, acc}
  # (2) the first cluster occurrence sets the placement
  defp place_step(%{cluster: c} = occ, {nil, _, _}), do: {:cont, {c, occ.kind == :rank, occ}}

  defp place_step(%{cluster: c, kind: kind} = occ, {placement, pinned, _} = acc) do
    cond do
      # (3) a rank occurrence at or above the placement pins it there
      kind == :rank and ancestor_or_self?(c, placement) -> {:cont, {c, true, occ}}
      # (4) a strict descendant of an unpinned placement moves it deeper
      not pinned and strict_ancestor?(placement, c) -> {:cont, {c, kind == :rank, occ}}
      # (5) anything else changes nothing
      true -> {:cont, acc}
    end
  end

  defp ancestor_or_self?(a, b), do: List.starts_with?(b, a)
  defp strict_ancestor?(a, b), do: a != b and List.starts_with?(b, a)

  # -- conflicts (I12) -----------------------------------------------------------

  defp conflict_warnings(by_id) do
    for {id, [first | _] = occs} <- by_id,
        length(occs) > 1,
        key <- occs |> Enum.flat_map(&Map.keys(&1.attrs)) |> Enum.uniq() |> Enum.sort(),
        values = for(occ <- occs, Map.has_key?(occ.attrs, key), do: {occ.path, occ.attrs[key]}),
        values |> Enum.uniq_by(&elem(&1, 1)) |> length() > 1 do
      {others, [winner]} = Enum.split(values, -1)
      {first.pos, {:conflicting_attribute, id, key, winner: winner, others: others}}
    end
  end

  # -- duplicate names (I8) ------------------------------------------------------

  defp duplicate_warnings(blocks) do
    for {name, [first | _] = same} <- group_by_ordered(blocks, & &1.name), length(same) > 1 do
      {first.pos, {:duplicate_name, name, Enum.map(same, & &1.path)}}
    end
  end

  # -- helpers -------------------------------------------------------------------

  defp name(%Subgraph{id: id}), do: id
  defp name(%Cluster{id: id}), do: "cluster_" <> id

  defp cluster?(%Cluster{}, _), do: true

  defp cluster?(%Subgraph{id: id}, graph_attrs),
    do: String.downcase(id) |> String.starts_with?("cluster") or truthy?(graph_attrs["cluster"])

  defp truthy?(v), do: v in [true, "true"]

  defp present?(nil), do: false
  defp present?(v), do: to_string(v) != ""

  defp attrs(attributes, key), do: present(Map.get(attributes, key) || %{})

  defp present(attrs), do: attrs |> Enum.reject(fn {_, v} -> is_nil(v) end) |> Map.new()

  # group_by that keeps first-seen key order and in-group order
  defp group_by_ordered(items, fun) do
    groups = Enum.group_by(items, fun)
    items |> Enum.map(fun) |> Enum.uniq() |> Enum.map(&{&1, Map.fetch!(groups, &1)})
  end
end
