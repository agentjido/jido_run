# Security Policy

## Supported Versions

JidoRun has no versioned releases. Security fixes land on the `main` branch and
are deployed to [jido.run](https://jido.run). Only the current deployment and
`main` are supported.

This policy covers the code in this repository and the services it runs at
jido.run, including the docs MCP endpoint at `https://jido.run/mcp/docs`.
Report a vulnerability in a Jido package, such as `jido` or `req_llm`, to that
package's repository instead.

## Report a Vulnerability

Report a suspected vulnerability with
[GitHub private vulnerability reporting](https://github.com/agentjido/jido_run/security/advisories/new).

Do not report a vulnerability in a public issue, discussion, or pull request.

Include this information when possible:

- A clear description of the vulnerability
- The affected URL, route, or commit
- Reproduction steps or a proof of concept
- The affected files or functions
- The possible confidentiality, integrity, or availability impact
- Known workarounds or a proposed fix
- Whether you shared the information with another party
- Whether you want public credit

Do not include real API keys, access tokens, passwords, or user data.

## What to Expect

We aim to acknowledge a report within two business days. We will assess its
scope and severity, keep the reporter informed of important changes, and
develop and test a fix in private.

We use coordinated vulnerability disclosure. We will agree on a public
disclosure date with the reporter. The date can depend on severity, active
exploitation, and fix complexity. A fix may be deployed to jido.run before the
advisory is published.

We will give public credit when the reporter requests it.

## Research Guidelines

Make a good-faith effort to:

- Avoid privacy violations
- Avoid service disruption or data destruction, including load testing
  jido.run
- Access only the data that is necessary to demonstrate the vulnerability
- Test against a local instance where you can, as the README describes
- Keep vulnerability details private during the coordinated disclosure

We will not start legal action for good-faith security research that follows
this policy.

This project does not operate a bug bounty program or promise payment for
reports.
