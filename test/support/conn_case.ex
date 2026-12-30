defmodule AgentJidoWeb.ConnCase do
  @moduledoc """
  This module defines the test case to be used by
  tests that require setting up a connection.

  Such tests rely on `Phoenix.ConnTest` and also
  import other functionality to make it easier
  to build common data structures and query the data layer.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use AgentJidoWeb.ConnCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate
  alias AgentJido.Accounts.Scope
  alias Ecto.Adapters.SQL.Sandbox

  using do
    quote do
      # The default endpoint for testing
      @endpoint AgentJidoWeb.Endpoint

      use AgentJidoWeb, :verified_routes

      # Import conveniences for testing with connections
      import Plug.Conn
      import Phoenix.ConnTest
      import AgentJidoWeb.ConnCase
    end
  end

  setup tags do
    pid = Sandbox.start_owner!(AgentJido.Repo, shared: not tags[:async])
    on_exit(fn -> Sandbox.stop_owner(pid) end)

    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end

  @doc """
  Setup helper that registers and logs in users.

      setup :register_and_log_in_user

  It stores an updated connection and a registered user in the
  test context.
  """
  def register_and_log_in_user(%{conn: conn} = context) do
    user = AgentJido.AccountsFixtures.user_fixture()
    scope = Scope.for_user(user)

    opts =
      context
      |> Map.take([:token_authenticated_at])
      |> Enum.into([])

    %{conn: log_in_user(conn, user, opts), user: user, scope: scope}
  end

  @doc """
  Logs the given `user` into the `conn`.

  It returns an updated `conn`.
  """
  def log_in_user(conn, user, opts \\ []) do
    token = AgentJido.Accounts.generate_user_session_token(user)

    maybe_set_token_authenticated_at(token, opts[:token_authenticated_at])

    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session(:user_token, token)
  end

  @doc """
  Sends `message` to the test that started the current LiveView.

  Call it from a stub running in the LiveView or in a task it started: their
  `$callers` end with the test process.
  """
  def notify_test(message) do
    send(List.last(Process.get(:"$callers")), message)
  end

  @doc """
  Waits for `pid` to exit, then renders `view`.

  LiveView tasks send their result to the LiveView before they exit, so the
  render reflects it. Pair it with a stub that calls `notify_test({tag, self()})`.
  """
  def render_after_exit(view, pid) do
    ref = Process.monitor(pid)

    receive do
      {:DOWN, ^ref, :process, ^pid, _reason} -> Phoenix.LiveViewTest.render(view)
    after
      ExUnit.configuration()[:assert_receive_timeout] ->
        ExUnit.Assertions.flunk("expected #{inspect(pid)} to exit")
    end
  end

  defp maybe_set_token_authenticated_at(_token, nil), do: nil

  defp maybe_set_token_authenticated_at(token, authenticated_at) do
    AgentJido.AccountsFixtures.override_token_authenticated_at(token, authenticated_at)
  end
end
