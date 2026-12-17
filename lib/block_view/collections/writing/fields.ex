defmodule BlockView.Collections.Writing.Fields do
  @moduledoc false
  use Phoenix.Component

  def choice(key, values) do
    %{
      key: key,
      label: String.capitalize(key),
      options: Enum.map(values, &{String.capitalize(&1), &1})
    }
  end

  def alignment, do: choice("alignment", ~w(left center right))

  def validate(attrs, defaults, settings)
      when is_map(attrs) and not is_struct(attrs) and map_size(attrs) == map_size(defaults) do
    case validate_iter(:maps.iterator(defaults), attrs, settings, %{}) do
      errors when map_size(errors) == 0 -> {:ok, attrs}
      errors -> {:error, errors}
    end
  end

  def validate(_, _, _), do: {:error, %{"attrs" => "Unexpected attributes"}}

  defp validate_iter(iter, attrs, settings, errors) do
    case :maps.next(iter) do
      :none ->
        errors

      {key, _default, next_iter} ->
        case error(key, attrs[key], find_setting(settings, key)) do
          nil -> validate_iter(next_iter, attrs, settings, errors)
          message -> validate_iter(next_iter, attrs, settings, Map.put(errors, key, message))
        end
    end
  end

  defp find_setting([], _key), do: nil
  defp find_setting([%{key: key} = setting | _], key), do: setting
  defp find_setting([_ | rest], key), do: find_setting(rest, key)

  defp error(_key, value, %{options: options}) do
    unless valid_option?(options, value), do: "Choose a listed option"
  end

  defp error("url", value, _) do
    unless value == "" or https?(value), do: "Enter an HTTPS URL with a host"
  end

  defp error(key, value, _) do
    multiline = key in ["content", "features", "items"]
    limit = if multiline, do: 10_000, else: 300
    unless text?(value, limit, multiline), do: "Enter up to #{limit} characters"
  end

  defp valid_option?([], _value), do: false
  defp valid_option?([{_, value} | _], value), do: true
  defp valid_option?([_ | rest], value), do: valid_option?(rest, value)

  def text?(value, limit, multiline) when is_binary(value) do
    String.valid?(value) and valid_chars?(value, multiline) and
      (byte_size(value) <= limit or String.length(value) <= limit)
  end

  def text?(_, _, _), do: false

  defp valid_chars?(value, true), do: :binary.match(value, <<0>>) == :nomatch

  defp valid_chars?(value, false), do: no_control_crlf_or_nul?(value)

  defp no_control_crlf_or_nul?(<<>>), do: true
  defp no_control_crlf_or_nul?(<<0, _::binary>>), do: false
  defp no_control_crlf_or_nul?(<<?\r, _::binary>>), do: false
  defp no_control_crlf_or_nul?(<<?\n, _::binary>>), do: false
  defp no_control_crlf_or_nul?(<<_, rest::binary>>), do: no_control_crlf_or_nul?(rest)

  def https?("https://" <> _ = url) do
    text?(url, 2048, false) and
      match?(
        {:ok, %URI{scheme: "https", host: <<_, _::binary>>, userinfo: nil, port: port}}
        when port in 1..65535,
        URI.new(url)
      )
  end

  def https?(_), do: false

  def lines(value) do
    value |> String.split(["\r\n", "\n", "\r"]) |> Enum.reject(&(String.trim(&1) == ""))
  end

  attr :attrs, :map, required: true
  attr :field, :string, required: true
  attr :label, :string, required: true
  attr :rows, :integer, default: nil
  attr :code, :boolean, default: false

  def field(assigns) do
    ~H"""
    <label class="bv-copy-field">
      {@label}
      <%= if @rows do %>
        <textarea name={"attrs[#{@field}]"} rows={@rows} spellcheck={if @code, do: "false"}>{Phoenix.HTML.Form.normalize_value("textarea", @attrs[@field])}</textarea>
      <% else %>
        <input
          type={if @field == "url", do: "url", else: "text"}
          name={"attrs[#{@field}]"}
          value={@attrs[@field]}
        />
      <% end %>
    </label>
    """
  end
end
