defmodule DemoWeb.RevisionControls do
  use DemoWeb, :html

  defmodule PreviewForm do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <fieldset disabled>
        <BlockView.Collections.Interactive.Form.render
          id={@id}
          editor_id={@editor_id}
          block={@block}
          editing={false}
        />
      </fieldset>
      """
    end
  end

  attr :head, :map, required: true
  attr :status, :atom, required: true
  attr :ready, :boolean, required: true
  attr :can_publish, :boolean, required: true
  attr :entries, :list, required: true
  attr :next_cursor, :integer, default: nil
  attr :preview, :map, default: nil
  attr :registry, :map, required: true
  attr :theme, :string, default: "light"
  attr :public_path, :string, required: true
  attr :notice, :string, default: nil

  def panel(assigns) do
    ~H"""
    <div id="revision-panel" phx-hook="RevisionConfirm">
      <div id="revision-prompts" data-bv-shell data-journal-theme={@theme} phx-update="ignore">
        <dialog class="bv-confirm" id="revision-confirm"></dialog>
      </div>
      <div class="revision-row">
        <strong id="publication-status">{status(@status)}</strong>
        <a
          :if={@head.published_number}
          id="live-page"
          href={@public_path}
          target="_blank"
          rel="noopener"
        >
          View live page
        </a>
        <div :if={@can_publish} class="revision-actions">
          <button
            :if={@head.draft_number > 0 and @status != :published}
            id="publish"
            type="button"
            phx-click="publish"
            phx-value-revision={@head.revision}
            phx-value-number={@head.draft_number}
            disabled={!@ready}
          >
            Publish version {@head.draft_number}
          </button>
          <button
            :if={@head.published_number}
            id="unpublish"
            type="button"
            phx-click="unpublish"
            phx-value-revision={@head.revision}
            disabled={!@ready}
            data-confirm="Take this page offline? Your saved versions will stay in the history."
          >
            Unpublish
          </button>
        </div>
      </div>
      <p :if={!@ready} class="revision-hint">
        Resolve any errors and use <a href="#save">Save now</a> to save pending edits.
      </p>
      <div aria-live="polite">{@notice}</div>
      <section id="revision-history" aria-labelledby="history-title">
        <h2 id="history-title">Version history</h2>
        <p :if={@entries == [] && @head.draft_number == 0}>Your first save will appear here.</p>
        <ol>
          <li
            :for={entry <- @entries}
            :key={entry.number}
            id={"version-#{entry.number}"}
            class="revision-row"
          >
            <div>
              <strong>Version {entry.number}</strong>
              <span :if={entry.number == @head.draft_number} class="revision-badge">Current draft</span>
              <span :if={entry.number == @head.published_number} class="revision-badge">Published</span>
              <div class="revision-meta">
                {origin(entry)} ·
                <time datetime={DateTime.to_iso8601(entry.inserted_at)}>
                  {Calendar.strftime(entry.inserted_at, "%d %b %Y, %H:%M:%S UTC")}
                </time>
              </div>
            </div>
            <div class="revision-actions">
              <button
                id={"preview-#{entry.number}"}
                type="button"
                phx-click="preview_version"
                phx-value-number={entry.number}
                aria-expanded={to_string(@preview != nil and @preview.number == entry.number)}
              >
                Preview version {entry.number}
              </button>
              <button
                :if={entry.number < @head.draft_number}
                id={"restore-#{entry.number}"}
                type="button"
                phx-click="restore_version"
                phx-value-revision={@head.revision}
                phx-value-number={entry.number}
                disabled={!@ready}
                data-confirm={"Restore version #{entry.number} as a new draft? The live page will stay unchanged."}
              >
                Restore version {entry.number}
              </button>
            </div>
            <div :if={@preview && @preview.number == entry.number} class="revision-preview">
              <div class="revision-row">
                <strong>Preview of version {entry.number}</strong>
                <button id="close-preview" type="button" phx-click="close_preview">Close preview</button>
              </div>
              <BlockView.render
                id={"history-#{entry.number}"}
                document={@preview.document}
                media_urls={Map.get(@preview, :media_urls, %{})}
                registry={@registry}
                theme={@theme}
                renderers={%{"form" => PreviewForm}}
              />
            </div>
          </li>
        </ol>
        <button :if={@next_cursor} id="older-versions" type="button" phx-click="older_versions">
          Load older versions
        </button>
      </section>
    </div>
    """
  end

  defp status(:draft_only), do: "Draft only"
  defp status(:published), do: "Published"
  defp status(:unpublished_changes), do: "Unpublished changes"

  defp origin(%{kind: "initial"}), do: "Initial migration"
  defp origin(%{kind: "save"}), do: "Saved"
  defp origin(%{kind: "restore", restored_from: n}), do: "Restored from version #{n}"
end
