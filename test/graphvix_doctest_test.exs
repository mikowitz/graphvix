defmodule Graphvix.DoctestTest do
  use ExUnit.Case, async: true

  doctest Graphvix
  doctest Graphvix.Attributes
  doctest Graphvix.Cluster
  doctest Graphvix.HTMLRecord
  doctest Graphvix.Record
  doctest Graphvix.Subgraph
end
