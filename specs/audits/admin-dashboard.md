# Admin dashboard audit for #361

Keep `jido_live_dashboard` until an operator confirms the checks below.
The [router](../../lib/agent_jido_web/router.ex) mounts Phoenix LiveDashboard
at `/dev/dashboard` and Studio at `/dev/jido`. The site control plane at
`/dashboard` is separate. Both developer tools use the login and admin
plugs and the same LiveView mount hooks.

## Operator checks

The [lockfile](../../mix.lock) pins Dashboard at `46c452ca` and Studio at
`14ede51b`. These are the four entries from `JidoLiveDashboard.pages/0`.
They show what is available. The repository has no record of which functions
operators use. Compare both tools on the same node and runtime.

| Page under /dev/dashboard | Studio view | Evidence required |
| --- | --- | --- |
| jido | /dev/jido and /dev/jido/diagnostics | Check runtime health and running agent counts. Record whether operators need the old trace buffer count and capacity. |
| jido_discovery | /dev/jido/catalog | Find a known agent, action, plugin and sensor. Check the metadata for each. |
| jido_runtime | /dev/jido/agents and /dev/jido/diagnostics | Find a running AgentServer by ID and verify its PID. No equivalent was found for worker pool counts or instance manager status. Keep these functions if required. |
| jido_traces | /dev/jido/traces | Follow a known trace ID to its events. Compare event order, spans and retention. Studio uses a separate buffer. |

The site has no explicit Dashboard pool or manager configuration. An empty
table does not prove that Studio can show these values. Record the operator,
date, revision, required functions and results before removal. Keep sensitive
trace data out of the record.

## Local results on base `97730647`

With the package installed, all 30 access checks passed. In a temporary
removal trial, all 18 remaining access checks and nine example tests passed.
The test build compiled with warnings as errors, the asset build passed,
and the link audit found no unmatched links among 471 internal links.
The default suite excluded the page tests tagged `flaky`. These results
verify routing and rendering. They do not establish operator usage or data
equivalence. The branch retains the dependency, lock entry and router option.

## Branch checks

Run the [access tests](../../test/agent_jido_web/controllers/operator_dashboard_test.exs)
with `mix test test/agent_jido_web/controllers/operator_dashboard_test.exs --include slow`.
Anonymous requests must redirect to `/users/log-in`. Signed-in users without
admin rights must return to `/`. Admins must connect to the LiveViews.
Check the Phoenix endpoint metrics at `/dev/dashboard/metrics?nav=phoenix`.

For the removal trial, remove the four old test entries, the router's
`additional_pages` option, the direct dependency and its lock entry together.
Update [dashboard wiring](../../priv/pages/features/observe-everything.md)
and [reference architectures](../../priv/pages/build/reference-architectures.md)
in the same change. Keep Phoenix metrics, Studio and both access controls.
Run the remaining access tests, example and page tests, `mix assets.build`
and `mix site.link_audit`. Repeat with a clean build before release.

## Evidence before production

1. Record the commit and successful Lint and Test jobs from [CI](../../.github/workflows/ci.yml).
   CI checks formatting, compilation, strict Credo, unused locks, the Hex audit,
   the stage health script and the database-backed tests. Run slow checks separately.
2. A successful push build on main starts [Deploy Fly STAGE](../../.github/workflows/fly-stage.yml)
   for that SHA. Record the workflow run and passing service checks on
   `agentjido-stage`. Health checks alone do not verify access.
3. On `stage.jido.run`, repeat the three roles, check metrics and Studio navigation,
   and repeat the operator checks against the recorded baseline. Check old bookmarks
   and confirm the replacement links. Stop if access or required data differs.
4. Record the approved SHA and the previous working revision for rollback.
   [Deploy Fly PROD](../../.github/workflows/fly-prod.yml) requires a separate
   manual dispatch and uses bluegreen deployment. This audit authorizes no deployment.
