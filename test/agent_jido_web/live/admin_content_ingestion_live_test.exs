defmodule AgentJidoWeb.AdminContentIngestionLiveTest do
  use AgentJidoWeb.ConnCase, async: true

  import AgentJido.AccountsFixtures, only: [admin_user_fixture: 0]
  import Phoenix.LiveViewTest

  alias AgentJido.ContentIngest.Inventory

  defmodule ContentIngestStub do
    def sync(opts) do
      AgentJidoWeb.ConnCase.notify_test({:ingest_task, self()})
      dry_run? = Keyword.get(opts, :dry_run, false)
      selected_sources = Keyword.get(opts, :sources, [])

      if selected_sources != [] and Keyword.get(opts, :reconcile_stale, true) do
        raise "targeted ingest must set reconcile_stale: false"
      end

      total_sources = if selected_sources == [], do: 12, else: length(selected_sources)

      %{
        mode: if(dry_run?, do: :dry_run, else: :apply),
        dry_run: dry_run?,
        total_sources: total_sources,
        inserted: if(selected_sources == [], do: 3, else: total_sources),
        updated: if(selected_sources == [], do: 2, else: 0),
        skipped: if(selected_sources == [], do: 7, else: 0),
        deleted: if(selected_sources == [], do: 1, else: 0),
        failed: [],
        failed_count: 0
      }
    end
  end

  defmodule ContentAuditStub do
    @issue_order [
      :missing,
      :orphaned,
      :collection_mismatch,
      :stale_hash,
      :duplicate_source_id,
      :errored_or_unchunked
    ]

    def audit(opts) do
      sources =
        opts
        |> Keyword.get(:sources, [])
        |> Enum.sort_by(&{&1.collection, &1.source_id})

      expected = Enum.map(sources, &expected_from_source/1)

      rows =
        expected
        |> Enum.with_index()
        |> Enum.map(fn {source, idx} -> row_for_index(source, idx) end)
        |> maybe_append_orphaned_row(sources)

      ingested =
        rows
        |> Enum.map(& &1.ingested)
        |> Enum.reject(&is_nil/1)

      %{
        expected: expected,
        ingested: ingested,
        rows: rows,
        summary: summary(rows, expected, ingested)
      }
    end

    defp row_for_index(source, 0) do
      stale_hash =
        case source.content_hash do
          value when is_binary(value) and value != "" -> "#{value}:stale"
          _other -> "stale-hash"
        end

      %{
        source_id: source.source_id,
        status: :stale_hash,
        issues: [:stale_hash],
        expected: source,
        ingested: ingested_from_source(source, stale_hash)
      }
    end

    defp row_for_index(source, 1) do
      %{
        source_id: source.source_id,
        status: :missing,
        issues: [:missing],
        expected: source,
        ingested: nil
      }
    end

    defp row_for_index(source, _idx) do
      %{
        source_id: source.source_id,
        status: :ok,
        issues: [],
        expected: source,
        ingested: ingested_from_source(source, source.content_hash)
      }
    end

    defp maybe_append_orphaned_row(rows, []), do: rows

    defp maybe_append_orphaned_row(rows, _sources) do
      rows ++
        [
          %{
            source_id: "orphan:legacy",
            status: :orphaned,
            issues: [:orphaned],
            expected: nil,
            ingested:
              ingested_from_source(
                %{
                  source_id: "orphan:legacy",
                  collection: "site_blog",
                  content_hash: "orphan-hash",
                  title: "Legacy orphan",
                  path: "/legacy/orphan",
                  metadata: %{"content_hash" => "orphan-hash", "title" => "Legacy orphan", "path" => "/legacy/orphan"}
                },
                "orphan-hash"
              )
          }
        ]
    end

    defp expected_from_source(source) do
      metadata = source.metadata || %{}

      %{
        source_id: source.source_id,
        collection: source.collection,
        content_hash: Map.get(metadata, "content_hash"),
        title: Map.get(metadata, "title") || Map.get(metadata, "name"),
        path: Map.get(metadata, "path") || Map.get(metadata, "url"),
        metadata: metadata
      }
    end

    defp ingested_from_source(source, content_hash) do
      metadata = Map.put(source.metadata || %{}, "content_hash", content_hash)

      %{
        source_id: source.source_id,
        collection: source.collection,
        document_id: Ecto.UUID.generate(),
        content_hash: content_hash,
        title: source.title,
        path: source.path,
        metadata: metadata,
        document_status: "indexed",
        document_error: nil,
        declared_chunk_count: 1,
        actual_chunk_count: 1,
        updated_at: DateTime.utc_now(),
        duplicate_count: 0,
        duplicate_document_ids: []
      }
    end

    defp summary(rows, expected, ingested) do
      issue_counts =
        Enum.reduce(@issue_order, %{}, fn issue, acc ->
          count = Enum.count(rows, &Enum.member?(&1.issues || [], issue))
          Map.put(acc, issue, count)
        end)

      status_counts =
        [:ok | @issue_order]
        |> Enum.map(&{&1, 0})
        |> Map.new()
        |> Map.merge(Enum.frequencies_by(rows, & &1.status))

      ok_count = Map.get(status_counts, :ok, 0)

      %{
        expected_count: length(expected),
        ingested_count: length(ingested),
        compared_count: length(rows),
        ok_count: ok_count,
        blocking_count: length(rows) - ok_count,
        issue_counts: issue_counts,
        status_counts: status_counts
      }
    end
  end

  defmodule EcosystemDocsStub do
    @key {__MODULE__, :state}

    def seed!(state), do: :persistent_term.put(@key, state)
    def clear!, do: :persistent_term.erase(@key)

    # Reports each status read made by the connected LiveView (the static render
    # runs in the test process itself, which has no $callers).
    def status do
      status = state().status
      if Process.get(:"$callers"), do: AgentJidoWeb.ConnCase.notify_test({:ecosystem_docs_status, status})
      status
    end

    def snapshot, do: state().snapshot

    def sync do
      current = state()

      seed!(%{
        current
        | status: %{
            current.status
            | running: true,
              last_started_at: DateTime.utc_now() |> DateTime.truncate(:second)
          }
      })

      :ok
    end

    def finish! do
      seed!(%{
        status: %{
          enabled: true,
          running: false,
          last_started_at: DateTime.utc_now() |> DateTime.truncate(:second),
          last_finished_at: DateTime.utc_now() |> DateTime.truncate(:second),
          last_summary: %{
            mode: :apply,
            inserted: 2,
            updated: 1,
            deleted: 0,
            skipped: 5,
            eligible_packages: 3,
            skipped_unpublished_count: 1,
            total_sources: 8,
            failed: [],
            failed_count: 0
          }
        },
        snapshot: %{
          total_documents: 8,
          package_count: 3,
          latest_crawled_at: DateTime.utc_now() |> DateTime.truncate(:second),
          packages: []
        }
      })
    end

    defp state do
      :persistent_term.get(@key, %{
        status: %{
          enabled: true,
          running: false,
          last_started_at: nil,
          last_finished_at: nil,
          last_summary: nil
        },
        snapshot: %{total_documents: 4, package_count: 2, latest_crawled_at: nil, packages: []}
      })
    end
  end

  setup %{conn: conn} do
    EcosystemDocsStub.seed!(%{
      status: %{
        enabled: true,
        running: false,
        last_started_at: nil,
        last_finished_at: nil,
        last_summary: nil
      },
      snapshot: %{total_documents: 4, package_count: 2, latest_crawled_at: nil, packages: []}
    })

    on_exit(&EcosystemDocsStub.clear!/0)

    admin_conn =
      conn
      |> log_in_user(admin_user_fixture())
      |> put_session(:dashboard_ingest_module, ContentIngestStub)
      |> put_session(:dashboard_content_audit_module, ContentAuditStub)
      |> put_session(:dashboard_ecosystem_docs_module, EcosystemDocsStub)
      |> put_session(:dashboard_ecosystem_docs_poll_interval_ms, 1)

    %{admin_conn: admin_conn}
  end

  # One mount covers every action: mounting scans the whole content inventory.
  test "renders the status page and runs each ingest action", %{admin_conn: admin_conn} do
    sources = Inventory.build() |> Enum.sort_by(&{&1.collection, &1.source_id})
    [first_source | _] = sources

    {:ok, view, html} = live(admin_conn, "/dashboard/content-ingestion")

    assert has_element?(view, "#admin-shell")
    assert has_element?(view, "a[data-admin-nav-path='/dashboard/content-ingestion'][data-admin-nav-active='true']", "Content Ingestion")
    refute has_element?(view, "a[data-admin-nav-path='/dashboard/content-ingestion/audit']")
    assert html =~ "Content Ingestion Status"
    assert html =~ "Current state"
    assert html =~ "Package docs crawl"
    assert html =~ "Source status"
    assert has_element?(view, "button[phx-click='refresh_status']", "Refresh status")
    assert has_element?(view, "button[phx-click='ingest_needs_refresh']", "Ingest needs refresh")
    assert has_element?(view, "button[phx-click='ingest_all']", "Ingest all")
    assert has_element?(view, "button[phx-click='sync_ecosystem_docs']", "Sync package docs now")

    # The audit stub marks the first two sources out of date.
    view |> element("button[phx-click='ingest_needs_refresh']") |> render_click()
    html = render_after_ingest(view)
    assert html =~ "Last run: Ingest needs refresh"
    assert html =~ "sources: #{min(length(sources), 2)}"

    view |> element("button[phx-click='ingest_all']") |> render_click()
    html = render_after_ingest(view)
    assert html =~ "Last run: Ingest all sources"
    assert html =~ "deleted: 1"
    assert html =~ "Run completed successfully"

    view
    |> element("button[phx-click='ingest_source'][phx-value-source-id='#{first_source.source_id}']")
    |> render_click()

    html = render_after_ingest(view)
    assert html =~ "Last run: Re-ingest #{first_source.source_id}"
    assert html =~ "sources: 1"
    assert html =~ "inserted: 1"

    # Package docs sync runs on its own; the LiveView polls until the crawl finishes.
    view |> element("button[phx-click='sync_ecosystem_docs']") |> render_click()
    EcosystemDocsStub.finish!()
    assert_receive {:ecosystem_docs_status, %{running: false, last_summary: %{}}}

    html = render(view)
    assert html =~ "Last package docs run"
    assert html =~ "eligible: 3"
    assert html =~ "pages: 8"
  end

  defp render_after_ingest(view) do
    assert_receive {:ingest_task, task_pid}
    render_after_exit(view, task_pid)
  end
end
