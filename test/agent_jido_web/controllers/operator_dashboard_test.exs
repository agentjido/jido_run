defmodule AgentJidoWeb.OperatorDashboardTest do
  use AgentJidoWeb.ConnCase, async: true

  import AgentJido.AccountsFixtures
  import Phoenix.LiveViewTest

  @pages [
    {"/dev/dashboard/metrics?nav=phoenix", "endpoint"},
    {"/dev/jido", "Studio"},
    {"/dev/jido/catalog", "Catalog"},
    {"/dev/jido/agents", "Agents"},
    {"/dev/jido/traces", "Traces"},
    {"/dev/jido/diagnostics", "Diagnostics"},
    {"/dev/dashboard/jido", "Jido Live Dashboard"},
    {"/dev/dashboard/jido_discovery", "Jido Discovery Catalog"},
    {"/dev/dashboard/jido_runtime", "Jido Runtime"},
    {"/dev/dashboard/jido_traces", "Jido Traces"}
  ]

  for {path, marker} <- @pages do
    describe path do
      test "requires login", %{conn: conn} do
        assert redirected_to(get(conn, unquote(path))) == ~p"/users/log-in"
      end

      test "requires admin rights", %{conn: conn} do
        conn = log_in_user(conn, user_fixture())
        assert redirected_to(get(conn, unquote(path))) == ~p"/"
      end

      # Studio can build the discovery catalog on the first connection.
      @tag timeout: 180_000
      test "mounts for an admin", %{conn: conn} do
        conn = log_in_user(conn, admin_user_fixture())
        # Jido Studio (a dependency) renders forms without ids.
        assert {:ok, _view, html} = live(conn, unquote(path), on_error: [missing_form_id: :ignore])
        assert html =~ unquote(marker)
      end
    end
  end
end
