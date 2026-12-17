defmodule BlockView.HistoryControls do
  @moduledoc "Optional editor controls. Register historyHooks() before enabling shortcuts."
  use Phoenix.Component
  alias BlockView.Editor

  @doc "Attach the editor's keyboard and block clipboard shortcuts to custom history controls."
  def shortcut_attributes(editor, enabled \\ true) do
    %{
      "phx-hook" => if(enabled, do: "BlockViewHistory"),
      "data-editor-id" => editor.id,
      "data-active-id" => editor.selected_id,
      "data-revision" => editor.revision,
      "data-selection" =>
        if(enabled and editor.selected_ids != [], do: JSON.encode!(Editor.selection(editor)))
    }
  end

  attr :editor, :map, required: true
  attr :shortcuts, :boolean, default: false

  def render(assigns) do
    ~H"""
    <div
      :if={@editor.mode == :edit}
      id={"bv-history-#{@editor.id}"}
      role="group"
      aria-label="Block history and selection"
      class="bv-history"
      data-bv-theme="light"
      {shortcut_attributes(@editor, @shortcuts)}
    >
      <button
        :for={{action, label, disabled} <- actions(@editor)}
        type="button"
        phx-click={"block_view:" <> action}
        phx-value-editor_id={@editor.id}
        disabled={disabled}
      >
        {String.replace_suffix(label, " blocks", "")}<span
          :if={String.ends_with?(label, " blocks")}
          class="bv-sr-only"
        > blocks</span>
      </button>
      <span :if={@editor.selected_ids != []} aria-live="polite">{length(@editor.selected_ids)} selected</span>
      <span :if={Editor.dirty?(@editor)} class="bv-dirty">Unsaved changes</span>
    </div>
    """
  end

  defp actions(editor) do
    none = editor.selected_ids == []

    [
      {"undo", "Undo", editor.history.past == []},
      {"redo", "Redo", editor.history.future == []},
      {"select_all", "Select all blocks", editor.document["blocks"] == []},
      {"copy", "Copy blocks", none},
      {"cut", "Cut blocks", none},
      {"paste", "Paste blocks", is_nil(editor.clipboard)}
    ]
  end
end
