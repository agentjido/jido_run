%{
  title: "undoc",
  description: "Lets Jido agents read PDF, Word, PowerPoint, Excel and other documents, in pure Elixir.",
  project_url: "https://github.com/eduardperreca/undoc",
  repo_url: "https://github.com/eduardperreca/undoc",
  tags: ["jido_action", "documents", "community"],
  featured: false,
  status: :live,
  sort_order: 50
}
---

undoc converts documents to Markdown without Python or NIFs. Its `Undoc.Jido` action gives an
agent a `read_document` tool that reads long files part by part, only in the directories you allow.
