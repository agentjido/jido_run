defmodule AgentJidoWeb.SitePresenceTest do
  use AgentJidoWeb.ConnCase, async: true

  alias AgentJidoWeb.Presence
  alias AgentJidoWeb.SitePresence

  test "snapshot distinguishes unique visitors from total sessions" do
    # A topic of its own keeps other tests' visitors out of the counts.
    topic = "site:presence:test-#{System.unique_integer([:positive])}"
    key = "visitor:test"

    assert {:ok, _meta} = Presence.track(self(), topic, key, %{connected_at: "test:self"})

    parent = self()

    pid =
      spawn_link(fn ->
        Presence.track(self(), topic, key, %{connected_at: "test:other"})
        send(parent, :tracked_other_session)

        receive do
          :stop -> :ok
        end
      end)

    assert_receive :tracked_other_session

    # Tracking is a synchronous call to the local tracker, so both sessions are listed.
    assert SitePresence.snapshot(topic) == %{active_visitors: 1, active_sessions: 2}

    send(pid, :stop)
  end
end
