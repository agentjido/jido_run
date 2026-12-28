# JidoRun

[![CI](https://github.com/agentjido/jido_run/actions/workflows/ci.yml/badge.svg)](https://github.com/agentjido/jido_run/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/agentjido/jido_run.svg)](https://github.com/agentjido/jido_run/blob/main/LICENSE)
[![Live site](https://img.shields.io/badge/live-jido.run-0ea5e9.svg)](https://jido.run)
[![Discord](https://img.shields.io/badge/discord-join-5865F2.svg?logo=discord&logoColor=white)](https://jido.run/discord)

JidoRun is the Phoenix LiveView application behind [jido.run](https://jido.run),
the website for the Jido agent framework. Elixir developers run it locally to
fix or add documentation, examples and blog posts, check them exactly as the
site renders them, and change how the site works before it ships.

This repository powers jido.run and is not a library. It runs on Jido 2.4,
which `mix setup` installs. To build agents in your own application, start
with [Jido](https://hexdocs.pm/jido/).
[Live site](https://jido.run) · [Jido ecosystem](https://jido.run/ecosystem)

> **Status:** JidoRun is not published on Hex. Don't add it as a dependency;
> clone it to run the site. See [Versions and support](#versions-and-support).

## Why run JidoRun locally?

The pages on jido.run are Markdown and LiveView templates compiled into the
application, so a change to a doc only shows its real layout, navigation and
links inside the running site. Editing on GitHub and waiting for a production
deploy hides broken links and rendering mistakes until readers find them.
Running JidoRun gives you the site itself, with no paid service required:

- **A live preview of any page.** Edit Markdown under `priv/` and the page
  reloads in your browser. See [Edit a docs page and preview it](#edit-a-docs-page-and-preview-it).
- **Broken links caught before review.** One task checks every internal link
  in content and templates. See [Check links before opening a pull request](#check-links-before-opening-a-pull-request).
- **The admin dashboard without production access.** A seed script creates a
  local admin account. See [Sign in as a local admin](#sign-in-as-a-local-admin).
- **The published docs for AI coding assistants.** A read-only MCP server
  answers search and page requests, over HTTP or stdio. See
  [Ask the docs MCP server a question](#ask-the-docs-mcp-server-a-question).

## Requirements

- Elixir 1.20.4 on Erlang/OTP 29.1.2, the versions pinned in `.tool-versions`
  and tested in CI, with Hex 2.5.4 or later (`mix local.hex`).
- PostgreSQL 16 with the [pgvector](https://github.com/pgvector/pgvector)
  extension, on `localhost:5432` with user and password `postgres`.
- Git, Node.js with npm, and a C compiler (`build-essential` on Debian or
  Ubuntu, Xcode command line tools on macOS). On Linux, live reload also needs
  `inotify-tools`.

No API keys are needed to run the site.

## Installation

If PostgreSQL with pgvector isn't running yet, start it with Docker. Then
clone the repository and run the setup alias:

```bash
docker run -d --name jido-run-pg -p 5432:5432 -e POSTGRES_PASSWORD=postgres pgvector/pgvector:pg16
git clone https://github.com/agentjido/jido_run.git
cd jido_run
cp .env.example .env
mix setup
```

`mix setup` fetches dependencies, installs the Git hooks, creates and migrates
the `agent_jido_dev` database, seeds it, and installs and builds the assets
with npm, Tailwind and esbuild. The first run compiles every dependency and
takes several minutes. The copied `.env` holds local settings; the defaults
work as they are.

> **Known issue:** on `main`, `mix setup` stops with `max_path_length_reached`
> while downloading Tailwind, because the locked `tailwind` 0.5.2 rejects
> GitHub's current certificate chain. Run `mix deps.update tailwind` to move to
> 0.5.3, which fixes the download, then run `mix setup` again. This changes
> `mix.lock`; leave that change out of your pull request.

## Quick start

Start the server from the repository root:

```bash
mix phx.server
```

Open <http://localhost:4000>. You see the jido.run home page with the heading
"Build AI agents that run in production.", and
<http://localhost:4000/docs/getting-started> shows the "Getting started" guide
with the same navigation as the live site. Stop the server with `Ctrl+C`
twice.

On start, the server requests star counts from the public GitHub API without a
token. Rate-limit warnings from `GithubStarsTracker` in the log are harmless.

## How the site is put together

JidoRun is one Phoenix application. The OTP application is `:agent_jido` and
its modules live under `AgentJido` (content, accounts, search, agents) and
`AgentJidoWeb` (LiveViews, controllers, routes).

```text
priv/pages, priv/blog, priv/examples, priv/ecosystem   (Markdown + metadata)
  -> compiled into the app by NimblePublisher
  -> rendered by LiveViews at /docs, /blog, /examples, /ecosystem
  -> indexed into Arcana (Postgres + pgvector) by mix content.ingest.local
  -> searched by /search and served to AI tools at /mcp/docs
```

- **Content** is plain Markdown with an Elixir metadata header, compiled at
  build time. A content change ships only when the app is redeployed.
- **Briefs** in `priv/content_plan` record what each page should cover. Update
  the brief with the page when the intent changes.
- **PostgreSQL** stores user accounts, analytics, search logs, Oban jobs and
  the Arcana search index.
- **Docs search** for MCP clients uses the Arcana index when it exists and
  otherwise falls back to a keyword search over the compiled pages, so it
  answers without an OpenAI key.
- **Admin pages** such as `/dashboard`, `/arcana` and `/dev/dashboard`
  require a signed-in admin. Self-service signup is disabled.

Production runs the same app on Fly.io at jido.run.

## Examples

Each example runs from the repository root after [Installation](#installation),
with no API key.

### Edit a docs page and preview it

Docs pages live in `priv/pages/docs`, and each file's path is its URL. With
`mix phx.server` running, open <http://localhost:4000/docs/getting-started>,
then change the `title:` in the metadata block at the top of
`priv/pages/docs/getting-started.md`:

```elixir
%{
  title: "Getting started with Jido",
  description: "Choose the right path into Jido based on your background and start building.",
```

Save the file. The browser reloads and the page heading reads "Getting started
with Jido". Revert the change with `git checkout priv/pages/docs/getting-started.md`.
Blog posts, examples and ecosystem entries work the same way under
`priv/blog`, `priv/examples` and `priv/ecosystem`. When a page's purpose
changes, update its brief under `priv/content_plan` too, as
[Contributing](https://github.com/agentjido/jido_run/blob/main/CONTRIBUTING.md#content-edits)
describes.

### Check links before opening a pull request

The link audit checks every internal link in the content and in HEEx
templates. It reads files only and needs no running server:

```bash
mix site.link_audit --include-heex
```

After some compiler deprecation warnings, it prints the number of route
patterns and internal links checked, ending with `Unmatched internal links: 0`
when everything resolves. It writes the full report to
`tmp/link_audit_report.md`, and exits non-zero with `Link audit failed` when it
finds a blocking problem, such as a link to a page that doesn't exist. Two
options are useful:

```bash
# Also request every external URL (slower, makes network requests)
mix site.link_audit --include-heex --check-external

# Accept links under a route prefix that is hidden on purpose
mix site.link_audit --include-heex --allow-prefix /training
```

[Before You Open a PR](https://github.com/agentjido/jido_run/blob/main/CONTRIBUTING.md#before-you-open-a-pr)
lists the other checks to run for content and code changes.

### Sign in as a local admin

Self-service signup is disabled, so the seed script creates the first account.
It writes the admin user to your local database and refreshes the
tracked-package rows that `mix setup` already seeded:

```bash
ADMIN_EMAIL=you@example.com ADMIN_PASSWORD='choose-a-local-password' mix run priv/repo/seeds.exs
```

The script prints `Seeded admin user: you@example.com (password login
enabled).` Sign in at <http://localhost:4000/users/log-in> with that email and
password, then open <http://localhost:4000/dashboard> for the admin dashboard.
The password must be at least 12 characters. Without `ADMIN_PASSWORD` the
account uses magic links: request one on the login page, and read the email at
<http://localhost:4000/dev/mailbox>, because local mail never leaves your
machine. Rerun the script whenever you want to reset the account. If you put
`ADMIN_EMAIL` and `ADMIN_PASSWORD` in `.env` instead, `mix setup` creates the
account too. The [seed script](https://github.com/agentjido/jido_run/blob/main/priv/repo/seeds.exs)
shows everything it writes.

### Ask the docs MCP server a question

The site serves its published docs to AI tools over the
[Model Context Protocol](https://modelcontextprotocol.io). The server is read
only and offers three tools: `search_docs`, `get_doc` and `list_sections`.
With `mix phx.server` running, ask the local HTTP endpoint from a second
terminal:

```bash
export MCP_DOCS_URL=http://localhost:4000/mcp/docs
mix run scripts/ask_mcp_docs.exs -- "How do plugins work?"
mix run scripts/ask_mcp_docs.exs -- --sections
mix run scripts/ask_mcp_docs.exs -- --get /docs/getting-started
```

The first command prints the five best-matching pages with their paths and a
preview of the top one. Without a local search index it reports
`Retrieval status: fallback` and ranks pages by keyword matches. The second
lists the six docs sections and their pages. The third prints the page's
title, canonical URL and the start of its Markdown. Without `MCP_DOCS_URL` the
script asks `http://localhost:4001/mcp/docs` and fails to connect. The script
only reaches plain `http://` endpoints; MCP clients can use the hosted
endpoint at `https://jido.run/mcp/docs` directly.

To give a coding assistant the docs over stdio, run `mix compile` once, then
point the assistant's MCP configuration at this command, run in the repository
root:

```bash
mix mcp.docs
```

The server reads JSON-RPC messages on standard input and answers `initialize`
and `tools/list` with the same three tools. Compiling first keeps compiler
output off standard output, which the protocol reserves for those messages.
The [tool definitions](https://github.com/agentjido/jido_run/blob/main/lib/agent_jido/mcp/docs_tools.ex)
give each tool's input and output schema.

## Configuration essentials

In development, `config/runtime.exs` reads `.env` and then the process
environment, so a variable set in your shell wins. The defaults in
`.env.example` run the whole public site locally. Set these only for the
features that need them:

```bash
# Embeddings for the search index and the site's AI features (paid OpenAI requests)
OPENAI_API_KEY=your-openai-key

# The ContentOps chat bridge to Telegram and Discord
CONTENTOPS_CHAT_ENABLED=true
TELEGRAM_BOT_TOKEN=your-telegram-bot-token
DISCORD_BOT_TOKEN=your-discord-bot-token
```

With `OPENAI_API_KEY` set, `mix content.ingest.local` rebuilds the local
search index. It sends every page to OpenAI for embeddings, which is billed to
that key; `mix content.ingest.local --dry-run` lists what it would ingest
without calling OpenAI. Replace each `your-...` value with your own
credential. In production the app refuses to start without `SECRET_KEY_BASE`,
`DATABASE_URL` and `BREVO_API_KEY`, and needs `PHX_HOST` set to its public
host. `.env` is ignored by Git, so your keys stay out of commits.

## When to use something else

- To build agents in your own application, use the
  [Jido package](https://hexdocs.pm/jido/), not this repository.
- To add AI reasoning, model calls or other capabilities to an agent, pick the
  package from the [Jido ecosystem](https://jido.run/ecosystem).
- To read the docs, use [jido.run](https://jido.run). To feed them to an AI
  tool without running anything, use [jido.run/llms.txt](https://jido.run/llms.txt)
  or the hosted MCP endpoint at `https://jido.run/mcp/docs`.

## Documentation

- [Getting started on jido.run](https://jido.run/docs/getting-started): the
  guide this site publishes for people building with Jido.
- [Jido on HexDocs](https://hexdocs.pm/jido/): the framework's API reference.
- [Contributing](https://github.com/agentjido/jido_run/blob/main/CONTRIBUTING.md):
  the content workflow, checks to run, and pull request guidelines.
- [Router](https://github.com/agentjido/jido_run/blob/main/lib/agent_jido_web/router.ex):
  every public, admin and MCP route the app serves.

## Versions and support

- Current release: the `main` branch. JidoRun has no Hex releases or version
  line; the `0.1.0` in `mix.exs` is not maintained. Maintainers deploy chosen
  revisions of `main` to jido.run with the `Deploy Fly PROD` workflow.
- Supported: `mix.exs` accepts Elixir 1.18 or later, but CI tests only
  Elixir 1.20.4 on OTP 29.1.2 with PostgreSQL 16 and pgvector, so use those to
  run it locally.
- Maintenance: fixes land on `main` only. No older revision is supported.
- Security: this repository has no private vulnerability reporting yet. Don't
  post security details in a public issue; ask a maintainer for a private
  contact in the [Jido Discord](https://jido.run/discord). Changes are recorded
  in the [commit history of `main`](https://github.com/agentjido/jido_run/commits/main).

## Community and contributing

- [Join the Jido Discord](https://jido.run/discord)
- [Report an issue](https://github.com/agentjido/jido_run/issues)
- [Contributing](https://github.com/agentjido/jido_run/blob/main/CONTRIBUTING.md)

## License

[Apache-2.0](https://github.com/agentjido/jido_run/blob/main/LICENSE)
