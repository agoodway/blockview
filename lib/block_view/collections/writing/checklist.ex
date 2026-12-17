defmodule BlockView.Collections.Writing.Checklist do
  @moduledoc "An editable task list with completion state stored alongside each task."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Writing.Fields

  @limit 100

  def metadata, do: %{label: "Checklist"}
  def defaults, do: %{"items" => [], "completed" => "strike"}
  @completed [{"Strike through", "strike"}, {"Keep plain", "keep"}]
  def settings, do: [%{key: "completed", label: "Completed tasks", options: @completed}]

  def validate(%{"items" => items, "completed" => completed} = attrs) when map_size(attrs) == 2 do
    if Enum.any?(@completed, fn {_, value} -> value == completed end) do
      with {:ok, tasks} <- tasks(items), do: {:ok, %{attrs | "items" => tasks}}
    else
      {:error, %{"completed" => "Choose a completed task style"}}
    end
  end

  def validate(_), do: {:error, %{"attrs" => "Expected items and completed style"}}

  defp tasks(items) when is_list(items) and length(items) <= @limit do
    if Enum.all?(items, &valid_task?/1), do: {:ok, items}, else: invalid()
  end

  defp tasks(rows) when is_map(rows) and not is_struct(rows) and map_size(rows) <= @limit + 1 do
    {action, rows} = Map.split(rows, ["add", "remove"])
    indices = for i <- 0..(map_size(rows) - 1)//1, do: Integer.to_string(i)

    with {:ok, items} <- tasks(Enum.map(indices, &task(rows[&1]))) do
      case action do
        %{"add" => "true"} when map_size(action) == 1 ->
          tasks(items ++ [%{"text" => "", "done" => false}])

        %{"remove" => index} when map_size(action) == 1 ->
          if index in indices,
            do: {:ok, List.delete_at(items, String.to_integer(index))},
            else: invalid()

        _ when map_size(action) == 0 and items != [] ->
          {:ok, items}

        _ ->
          invalid()
      end
    end
  end

  defp tasks(_), do: invalid()

  defp task(%{"text" => text, "done" => done} = row)
       when map_size(row) == 2 and done in ["true", "false"],
       do: %{"text" => text, "done" => done == "true"}

  defp task(_), do: :invalid

  defp valid_task?(%{"text" => text, "done" => done} = item) when map_size(item) == 2,
    do: is_boolean(done) and Fields.text?(text, 300, false)

  defp valid_task?(_), do: false

  defp invalid, do: {:error, %{"items" => "Use up to 100 tasks of up to 300 characters each"}}

  def render(assigns) do
    items = assigns.block["attrs"]["items"]
    assigns = assign(assigns, items: items, limit: @limit)

    ~H"""
    <fieldset :if={@editing} id={@id} class="bv-tasks-editor">
      <legend>Checklist</legend>
      <span role="status">{length(@items)} of {@limit} tasks</span>
      <button type="submit" name="attrs[items][add]" value="true" disabled={length(@items) >= @limit}>Add task</button>
      <div :for={{item, i} <- Enum.with_index(@items)} class="bv-task">
        <label>
          Task {i + 1}
          <input type="text" name={"attrs[items][#{i}][text]"} value={item["text"]} />
        </label>
        <label>
          <input type="hidden" name={"attrs[items][#{i}][done]"} value="false" />
          <input
            type="checkbox"
            name={"attrs[items][#{i}][done]"}
            checked={item["done"]}
            value="true"
            aria-label={"Task #{i + 1} done"}
          /> Done
        </label>
        <button
          type="submit"
          name="attrs[items][remove]"
          value={i}
          aria-label={"Remove task #{i + 1}"}
        >Remove</button>
      </div>
    </fieldset>
    <ul :if={!@editing} id={@id} class="bv-tasks" data-completed={@block["attrs"]["completed"]}>
      <li :for={item <- @items} data-done={to_string(item["done"])}>
        <span>{if item["done"], do: "Done", else: "To do"}</span>
        <span>{item["text"]}</span>
      </li>
    </ul>
    """
  end
end
