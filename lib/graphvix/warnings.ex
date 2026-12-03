defmodule Graphvix.Warnings do
  @moduledoc """
  Finds the things Graphviz silently tolerates or silently resolves.

  `warnings/1` is pure: it walks the graph in render order and returns a list
  of tagged tuples, without logging, I/O or raising.
  """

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

  @spec warnings(Graph.t()) :: [tuple()]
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
