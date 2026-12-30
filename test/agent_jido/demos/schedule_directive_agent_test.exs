defmodule AgentJido.Demos.ScheduleDirectiveAgentTest do
  use ExUnit.Case, async: true

  alias AgentJido.Demos.ScheduleDirectiveAgent
  alias Jido.AgentServer
  alias Jido.Signal

  test "start_timer transitions to ticked via scheduled signal" do
    {:ok, pid} = start_server()
    watch_signals(pid)

    {:ok, agent} =
      AgentServer.call(
        pid,
        Signal.new!("start_timer", %{delay_ms: 60, timer_id: "T-1"}, source: "/test")
      )

    assert agent.state.status == :waiting

    assert_receive {:signal_processed, "timer.tick"}, 1_000

    {:ok, state} = AgentServer.state(pid)
    assert state.agent.state.status == :ticked
    assert state.agent.state.tick_count == 1
  end

  test "start_retry completes after max attempts" do
    {:ok, pid} = start_server()

    {:ok, _agent} =
      AgentServer.call(
        pid,
        Signal.new!("start_retry", %{max_attempts: 3, retry_delay_ms: 30}, source: "/test")
      )

    assert {:ok, %{status: :completed}} = AgentServer.await_completion(pid, timeout: 1_000)

    {:ok, state} = AgentServer.state(pid)
    assert state.agent.state.attempts == 3
  end

  test "manual cron.tick increments cron counter" do
    {:ok, pid} = start_server()

    {:ok, agent} = AgentServer.call(pid, Signal.new!("cron.tick", %{}, source: "/test"))
    assert agent.state.cron_ticks == 1
  end

  defp start_server do
    {:ok, pid} =
      AgentServer.start_link(
        jido: AgentJido.Jido,
        agent: ScheduleDirectiveAgent,
        id: "schedule-test-#{System.unique_integer([:positive])}"
      )

    on_exit(fn ->
      AgentJido.TestProcess.stop(pid)
    end)

    {:ok, pid}
  end

  # Forwards Jido's signal-processed telemetry from this test's server only.
  defp watch_signals(server_pid) do
    test_pid = self()
    handler_id = {__MODULE__, make_ref()}

    :ok =
      :telemetry.attach(
        handler_id,
        [:jido, :agent_server, :signal, :stop],
        fn _event, _measurements, metadata, _config ->
          if self() == server_pid, do: send(test_pid, {:signal_processed, metadata[:signal_type]})
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler_id) end)
  end
end
