defmodule AgentJidoWeb.AdminDashboardPresenceLiveTest do
  # Synchronous: the dashboard counts every visitor on the site-wide presence
  # topic, which async LiveView tests join and leave concurrently.
  use AgentJidoWeb.ConnCase, async: false

  import AgentJido.AccountsFixtures
  import Phoenix.LiveViewTest

  test "updates live presence counts when another visitor connects", %{conn: conn} do
    {:ok, dashboard_view, _html} = live(log_in_user(conn, admin_user_fixture()), "/dashboard")
    {initial_visitors, initial_sessions} = live_presence_counts(render(dashboard_view))

    assert initial_visitors >= 1
    assert initial_sessions >= 1

    # Trace the dashboard so the test sees it receive the join broadcast.
    :erlang.trace(dashboard_view.pid, true, [:receive])
    {:ok, _other_view, _html} = live(build_conn(), "/")

    assert_receive {:trace, _pid, :receive, %Phoenix.Socket.Broadcast{event: "presence_diff", payload: %{joins: joins}}}
                   when map_size(joins) > 0

    :erlang.trace(dashboard_view.pid, false, [:receive])

    {visitors, sessions} = live_presence_counts(render(dashboard_view))
    assert visitors >= initial_visitors + 1
    assert sessions >= initial_sessions + 1
  end

  defp live_presence_counts(html) do
    {:ok, document} = Floki.parse_document(html)
    [presence_node] = Floki.find(document, "#dashboard-live-presence")

    {count_attribute(presence_node, "data-active-visitors"), count_attribute(presence_node, "data-active-sessions")}
  end

  defp count_attribute(node, name) do
    node |> Floki.attribute(name) |> List.first() |> String.to_integer()
  end
end
