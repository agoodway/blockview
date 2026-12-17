defmodule Demo.Persistence do
  alias Demo.Persistence.{Repo, Writer}

  def children do
    if Application.get_env(:demo, Repo) do
      [Repo, {Ecto.Migrator, repos: [Repo]}]
    else
      []
    end
  end

  def open(slug) do
    with {:ok, document, head} <- open_draft(slug), do: {:ok, document, head.revision}
  end

  def open_draft(slug) do
    with {:ok, page} <- Writer.load(slug), do: {:ok, page.document, Writer.head(page)}
  end

  def save(slug, document, revision) do
    with {:ok, page} <- Writer.save(slug, document, revision), do: {:ok, page.revision}
  end

  def copy(source, target, document) do
    with {:ok, page} <- Writer.copy(source, target, document), do: {:ok, page.revision}
  end

  def transition(slug, expected_head, action) do
    with {:ok, page} <- Writer.transition(slug, expected_head, action) do
      {:ok, page.document, Writer.head(page)}
    end
  end
end
