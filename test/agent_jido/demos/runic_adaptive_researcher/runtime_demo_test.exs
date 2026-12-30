defmodule AgentJido.Demos.RunicAdaptiveResearcher.RuntimeDemoTest do
  use ExUnit.Case, async: true

  alias AgentJido.Demos.RunicAdaptiveResearcher.RuntimeDemo

  test "rich topic selects the full adaptive branch" do
    demo =
      RuntimeDemo.new("incident-retro-rich")
      |> RuntimeDemo.run()

    assert demo.status == :success
    assert demo.phase_2_type == :full
    assert demo.selected_workflow == :phase_2_full
    assert demo.summary_length > 180
    assert demo.article_markdown =~ "## Research Sources"
    # Graph nodes come from the workflow's component map, so their order is unspecified.
    assert demo.phase_2_graph.nodes |> Enum.map(& &1.name) |> Enum.sort() ==
             [:build_outline, :draft_article, :edit_and_assemble]
  end

  test "thin topic selects the slim adaptive branch" do
    demo =
      RuntimeDemo.new("release-brief-slim")
      |> RuntimeDemo.run()

    assert demo.status == :success
    assert demo.phase_2_type == :slim
    assert demo.selected_workflow == :phase_2_slim
    assert demo.summary_length < 180
    assert demo.article_markdown =~ "## Takeaway"
    assert demo.phase_2_graph.nodes |> Enum.map(& &1.name) |> Enum.sort() == [:draft_article, :edit_and_assemble]
  end
end
