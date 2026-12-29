include_livebook_tests? =
  System.get_env("INCLUDE_LIVEBOOK_TESTS") in ["1", "true", "TRUE", "yes", "YES"]

include_flaky_tests? =
  System.get_env("INCLUDE_FLAKY_TESTS") in ["1", "true", "TRUE", "yes", "YES"]

exclude =
  [github_agent: true, content_ops: true, slow: true]
  |> then(fn tags ->
    if include_livebook_tests?, do: tags, else: Keyword.put(tags, :livebook, true)
  end)
  |> then(fn tags ->
    if include_flaky_tests?, do: tags, else: Keyword.put(tags, :flaky, true)
  end)

ExUnit.start(exclude: exclude, capture_log: true)
Ecto.Adapters.SQL.Sandbox.mode(AgentJido.Repo, :manual)

# Jido.AI starts its skill registry lazily and links it to the first caller.
# Start it here so it outlives the async tests that register demo skills. Tests
# that change the registry share the :skill_registry ExUnit group, so they never
# run at the same time.
:ok = Jido.AI.Skill.Registry.ensure_started()

# Warm two one-time costs in the background while test files compile. Start
# them last: they keep the code server busy, which would stall the setup above.
#
# * Jido.Discovery (started with :jido) and Jido Studio's agent page scan every
#   module of every loaded application. Loading those modules in parallel takes a
#   few seconds; leaving the scans to load them one at a time takes far longer and
#   stalls whichever test reaches them first.
# * The first Jido.AI agent to resolve a model spec loads the LLMDB catalog, which
#   takes about three seconds.
spawn(fn ->
  Application.loaded_applications()
  |> Enum.flat_map(fn {app, _description, _vsn} ->
    case :application.get_key(app, :modules) do
      {:ok, modules} -> modules
      :undefined -> []
    end
  end)
  |> :code.ensure_modules_loaded()
end)

spawn(fn -> LLMDB.models() end)
