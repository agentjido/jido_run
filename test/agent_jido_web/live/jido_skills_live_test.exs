defmodule AgentJidoWeb.JidoSkillsLiveTest do
  use AgentJidoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "renders the vendored upstream skills catalog page", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/skills")

    assert html =~ "Package skills for contributors and adopters"
    assert html =~ "one card per external package skill"
    assert html =~ "Router Skill"
    assert html =~ "jido-skill-router"
    assert html =~ "jido-action"
    assert html =~ "req-llm"
    assert html =~ ~s(href="https://github.com/arrowcircle/jido-skills")
    assert html =~ ~s(href="/ecosystem/req_llm")
    assert html =~ ~s(href="/skills")
  end

  test "the builder card links to both the demo and its source files", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/skills")
    example = "/examples/jido-ai-skills-runtime-foundations"

    assert has_element?(view, "#basic-skills-card", "Basic Skillset")
    assert has_element?(view, "#basic-skills-card h3", "Workbench builder skills")
    assert has_element?(view, ~s(#basic-skills-card a[href="#{example}?tab=demo"]), "Open Builder Skills Demo")
    assert has_element?(view, ~s(#basic-skills-card a[href="#{example}?tab=source"]), "View Source Files")
    assert has_element?(view, ~s([id^="router-skill-card-"] a), "Open Upstream Skill")
  end
end
