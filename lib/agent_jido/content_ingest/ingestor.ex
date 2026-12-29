defmodule AgentJido.ContentIngest.Ingestor do
  @moduledoc """
  Idempotent Arcana synchronization for locally managed content.
  """

  import Ecto.Query

  alias AgentJido.ContentIngest.Inventory
  alias AgentJido.ContentIngest.Source
  alias Arcana.Collection
  alias Arcana.Document

  @doc """
  Synchronizes managed sources into Arcana.

  ## Options

    * `:repo` - Ecto repo (defaults to Arcana `:repo` config)
    * `:dry_run` - If true, computes actions without writing
    * `:reconcile_stale` - If true, deletes managed docs not present in sources (default: true)
    * `:graph` - Toggle Arcana graph extraction (default: auto from config + LLM availability)
    * `:graph_concurrency` - Arcana graph extraction concurrency (default: `:agent_jido, :arcana_graph_ingest_concurrency`)
    * `:only` - Scope list from `Inventory.valid_scopes/0`
    * `:sources` - Explicit source list (for tests)
    * `:managed_collections` - Explicit collection names to reconcile stale docs

  Returns a summary map.
  """
  @spec sync(keyword()) :: map()
  def sync(opts \\ []) do
    repo = require_repo!(opts)
    dry_run = Keyword.get(opts, :dry_run, false)
    reconcile_stale = resolve_reconcile_stale_option(opts)
    graph = resolve_graph_option(opts)
    graph_concurrency = resolve_graph_concurrency(opts)
    sources = Keyword.get_lazy(opts, :sources, fn -> Inventory.build(only: Keyword.get(opts, :only)) end)

    validate_sources!(sources)

    collection_names =
      Keyword.get_lazy(opts, :managed_collections, fn ->
        sources
        |> Enum.map(& &1.collection)
      end)
      |> Enum.uniq()

    existing_docs = fetch_existing_managed_documents(repo, collection_names)

    existing_by_source =
      existing_docs
      |> Enum.group_by(& &1.source_id)

    source_ids =
      sources
      |> Enum.map(& &1.source_id)
      |> MapSet.new()

    summary =
      Enum.reduce(
        sources,
        base_summary(sources, collection_names, dry_run, reconcile_stale, graph, graph_concurrency),
        fn source, acc ->
          docs = Map.get(existing_by_source, source.source_id, [])
          sync_source(repo, source, docs, acc)
        end
      )

    summary =
      if reconcile_stale do
        stale_docs = Enum.reject(existing_docs, &MapSet.member?(source_ids, &1.source_id))
        stale_ids = Enum.map(stale_docs, & &1.id)

        if stale_ids == [] do
          summary
        else
          maybe_delete_documents(repo, stale_ids, dry_run)
          Map.update!(summary, :deleted, &(&1 + length(stale_ids)))
        end
      else
        summary
      end

    Map.put(summary, :failed_count, length(summary.failed))
  end

  defp sync_source(repo, %Source{} = source, docs, summary) do
    target_hash = metadata_value(source.metadata, "content_hash")

    {matching_docs, non_matching_docs} =
      Enum.split_with(docs, fn doc ->
        metadata_value(doc.metadata, "content_hash") == target_hash
      end)

    cond do
      docs == [] ->
        insert_source(repo, source, summary)

      matching_docs != [] ->
        keep_doc = hd(matching_docs)
        duplicate_ids = Enum.reject(docs, &(&1.id == keep_doc.id)) |> Enum.map(& &1.id)

        if duplicate_ids != [] do
          maybe_delete_documents(repo, duplicate_ids, summary.dry_run)
        end

        summary
        |> Map.update!(:skipped, &(&1 + 1))
        |> Map.update!(:deleted, &(&1 + length(duplicate_ids)))

      non_matching_docs != [] ->
        update_source(repo, source, docs, summary)
    end
  end

  defp insert_source(repo, source, summary) do
    case maybe_ingest_source(
           repo,
           source,
           summary.dry_run,
           summary.graph,
           summary.graph_concurrency
         ) do
      :ok ->
        Map.update!(summary, :inserted, &(&1 + 1))

      {:error, reason} ->
        add_failure(summary, source.source_id, reason)
    end
  end

  defp update_source(repo, source, docs, summary) do
    case maybe_ingest_source(
           repo,
           source,
           summary.dry_run,
           summary.graph,
           summary.graph_concurrency
         ) do
      :ok ->
        old_ids = Enum.map(docs, & &1.id)
        maybe_delete_documents(repo, old_ids, summary.dry_run)

        summary
        |> Map.update!(:updated, &(&1 + 1))
        |> Map.update!(:deleted, &(&1 + length(old_ids)))

      {:error, reason} ->
        add_failure(summary, source.source_id, reason)
    end
  end

  defp add_failure(summary, source_id, reason) do
    Map.update!(summary, :failed, &[{source_id, reason} | &1])
  end

  defp maybe_ingest_source(_repo, _source, true, _graph, _graph_concurrency), do: :ok

  defp maybe_ingest_source(repo, source, false, graph, graph_concurrency) do
    options = [
      repo: repo,
      source_id: source.source_id,
      metadata: source.metadata,
      collection: %{name: source.collection, description: source.collection_description},
      graph: graph
    ]

    options =
      if graph do
        Keyword.put(options, :concurrency, graph_concurrency)
      else
        options
      end

    case Arcana.ingest(source.text, options) do
      {:ok, _document} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp maybe_delete_documents(_repo, _ids, true), do: :ok
  defp maybe_delete_documents(_repo, [], _dry_run), do: :ok

  defp maybe_delete_documents(repo, ids, false) do
    from(d in Document, where: d.id in ^ids)
    |> repo.delete_all()

    :ok
  end

  defp fetch_existing_managed_documents(_repo, []), do: []

  defp fetch_existing_managed_documents(repo, collection_names) do
    managed_by = Inventory.managed_by()

    query =
      from(d in Document,
        join: c in Collection,
        on: c.id == d.collection_id,
        where: c.name in ^collection_names,
        where: not is_nil(d.source_id),
        where: fragment("?->>'managed_by' = ?", d.metadata, ^managed_by),
        order_by: [desc: d.inserted_at],
        select: %{
          id: d.id,
          source_id: d.source_id,
          collection: c.name,
          metadata: d.metadata,
          inserted_at: d.inserted_at
        }
      )

    repo.all(query)
  end

  defp base_summary(sources, collection_names, dry_run, reconcile_stale, graph, graph_concurrency) do
    %{
      mode: if(dry_run, do: :dry_run, else: :apply),
      dry_run: dry_run,
      reconcile_stale: reconcile_stale,
      graph: graph,
      graph_concurrency: graph_concurrency,
      total_sources: length(sources),
      collections: collection_names,
      inserted: 0,
      updated: 0,
      skipped: 0,
      deleted: 0,
      failed: []
    }
  end

  defp resolve_reconcile_stale_option(opts) do
    case Keyword.get(opts, :reconcile_stale, true) do
      value when is_boolean(value) ->
        value

      other ->
        raise ArgumentError,
              "invalid reconcile_stale option: #{inspect(other)} (expected boolean)"
    end
  end

  defp resolve_graph_option(opts) do
    llm_configured? = not is_nil(Application.get_env(:arcana, :llm))

    case Keyword.fetch(opts, :graph) do
      {:ok, value} when is_boolean(value) ->
        if value and not llm_configured? do
          raise ArgumentError,
                "graph: true requires Arcana LLM configuration (set ARCANA_LLM/OPENAI_API_KEY) or pass graph: false"
        end

        value

      {:ok, other} ->
        raise ArgumentError, "invalid graph option: #{inspect(other)} (expected boolean)"

      :error ->
        graph_enabled_in_config?() and llm_configured?
    end
  end

  defp graph_enabled_in_config? do
    case Application.get_env(:arcana, :graph, []) do
      cfg when is_map(cfg) -> Map.get(cfg, :enabled, false)
      cfg when is_list(cfg) -> Keyword.get(cfg, :enabled, false)
      _other -> false
    end
  end

  defp resolve_graph_concurrency(opts) do
    default =
      Application.get_env(:agent_jido, :arcana_graph_ingest_concurrency, 1)
      |> normalize_graph_concurrency!()

    case Keyword.get(opts, :graph_concurrency, default) do
      value when is_integer(value) and value > 0 ->
        value

      other ->
        raise ArgumentError,
              "invalid graph_concurrency option: #{inspect(other)} (expected positive integer)"
    end
  end

  defp normalize_graph_concurrency!(value) when is_integer(value) and value > 0, do: value

  defp normalize_graph_concurrency!(other) do
    raise ArgumentError,
          "invalid :agent_jido, :arcana_graph_ingest_concurrency value #{inspect(other)} (expected positive integer)"
  end

  defp metadata_value(metadata, key) when is_map(metadata) do
    case Map.fetch(metadata, key) do
      {:ok, value} ->
        value

      :error ->
        Enum.find_value(metadata, &string_key_value(&1, key))
    end
  end

  defp string_key_value({atom_key, value}, key) when is_atom(atom_key) do
    if Atom.to_string(atom_key) == key, do: value
  end

  defp string_key_value(_entry, _key), do: nil

  defp require_repo!(opts) do
    Keyword.get(opts, :repo) ||
      Application.get_env(:arcana, :repo) ||
      raise ArgumentError, "repo is required"
  end

  defp validate_sources!(sources) when is_list(sources) do
    case Enum.find(sources, &(not match?(%Source{}, &1))) do
      nil -> :ok
      invalid -> raise ArgumentError, "invalid source: #{inspect(invalid)}"
    end
  end
end
