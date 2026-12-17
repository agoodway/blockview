defmodule BlockView.Collections.Interactive.Panels do
  @moduledoc false
  use Phoenix.Component
  alias BlockView.Collections.Interactive

  @max 12

  def defaults(label), do: %{"label" => label, "items" => [item(1), item(2)]}
  defp item(n), do: %{"title" => "Section #{n}", "body" => "Details for section #{n}."}

  def validate(%{"label" => label, "items" => items} = attrs, min) when map_size(attrs) == 2 do
    with true <- Interactive.label?(label),
         {:ok, panels} <- normalize(items, min) do
      {:ok, %{attrs | "items" => panels}}
    else
      false ->
        {:error, %{"label" => "Enter a group label (up to 256 bytes)"}}

      :error ->
        {:error,
         %{
           "items" =>
             "Provide #{min}–#{@max} sections with titles (up to 256 bytes) and text (up to 16000 bytes)"
         }}
    end
  end

  def validate(_, _), do: {:error, %{"attrs" => "Expected a label and sections"}}

  defp normalize(items, min) when is_list(items) and length(items) in min..@max//1 do
    if Enum.all?(items, &valid?/1), do: {:ok, items}, else: :error
  end

  defp normalize(%{"count" => count} = fields, min) when map_size(fields) in 2..(@max + 1)//1 do
    items = for i <- 1..(map_size(fields) - 1), do: fields[to_string(i)]

    with n when is_integer(n) <- Enum.find(min..@max, &(to_string(&1) == count)),
         {:ok, _} <- normalize(items, min) do
      {:ok, for(i <- 1..n, do: Enum.at(items, i - 1) || item(i))}
    else
      _ -> :error
    end
  end

  defp normalize(_, _), do: :error

  defp valid?(%{"title" => title, "body" => body} = item) when map_size(item) == 2 do
    Interactive.label?(title) and is_binary(body) and byte_size(body) <= 16000 and
      String.valid?(body)
  end

  defp valid?(_), do: false

  def fields(assigns) do
    ~H"""
    <fieldset id={@id} class="bv-questions">
      <legend>{@name}</legend>
      <label>Group label <input name="attrs[label]" value={@attrs["label"]} required /></label>
      <label>
        Sections (reducing removes the last sections)
        <select name="attrs[items][count]">
          <option :for={n <- @min..12} selected={n == length(@attrs["items"])} value={n}>{n}</option>
        </select>
      </label>
      <fieldset :for={{item, n} <- Enum.with_index(@attrs["items"], 1)}>
        <legend>Section {n}</legend>
        <label>Title <input name={"attrs[items][#{n}][title]"} value={item["title"]} required /></label>
        <label>Content <textarea name={"attrs[items][#{n}][body]"}>{Phoenix.HTML.Form.normalize_value("textarea", item["body"])}</textarea></label>
      </fieldset>
    </fieldset>
    """
  end
end
