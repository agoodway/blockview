defmodule BlockView.Collections.Media.Fields do
  @moduledoc false
  use Phoenix.Component

  alias BlockView.Media.Source

  def validate(%{"asset_id" => _} = attrs, fields) do
    if Source.valid_reference?(attrs) do
      with {:ok, _} <- validate(Map.delete(attrs, "asset_id"), fields), do: {:ok, attrs}
    else
      {:error, %{"asset_id" => "Invalid media source"}}
    end
  end

  def validate(attrs, fields) when is_map(attrs) and map_size(attrs) == length(fields) do
    errors =
      for {key, _, kind} <- fields, reason = error(kind, attrs[key]), into: %{}, do: {key, reason}

    if errors == %{}, do: {:ok, attrs}, else: {:error, errors}
  end

  def validate(_, _), do: {:error, %{"attrs" => "Unexpected media attributes"}}

  defp error(_, value) when not is_binary(value), do: "Expected text"

  defp error(kind, value) do
    cond do
      not String.valid?(value) ->
        "Expected UTF-8 text"

      kind == :url and value != "" and not Source.valid_display_url?(value) ->
        "Enter an HTTPS URL or a local path starting with /"

      true ->
        nil
    end
  end

  def label(value, fallback), do: if(String.trim(value) == "", do: fallback, else: value)

  attr :id, :string, required: true
  attr :fields, :list, required: true
  attr :attrs, :map, required: true
  attr :prefix, :string, default: "attrs"

  def inputs(assigns) do
    ~H"""
    <input
      :if={@attrs["asset_id"] && @prefix != "attrs"}
      type="hidden"
      name={"#{@prefix}[url]"}
      value=""
    />
    <input
      :if={@attrs["asset_id"] && @prefix != "attrs"}
      type="hidden"
      name={"#{@prefix}[asset_id]"}
      value={@attrs["asset_id"]}
    />
    <div :for={{key, label, kind} <- @fields} :if={key != "url" || !@attrs["asset_id"]}>
      <label for={"#{@id}-#{key}"}>{label}</label>
      <textarea :if={kind == :textarea} id={"#{@id}-#{key}"} name={"#{@prefix}[#{key}]"}>{Phoenix.HTML.Form.normalize_value("textarea", @attrs[key])}</textarea>
      <input
        :if={kind != :textarea}
        type="text"
        inputmode={kind == :url && "url"}
        id={"#{@id}-#{key}"}
        name={"#{@prefix}[#{key}]"}
        value={@attrs[key]}
      />
    </div>
    """
  end
end
