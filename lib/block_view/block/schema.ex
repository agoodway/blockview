defmodule BlockView.Block.Schema do
  @moduledoc false

  @types ~w(text string image number boolean select)a

  def build!(label, declarations) do
    unless label?(label), do: raise(ArgumentError, "block label must be nonblank text")

    fields = Enum.map(declarations, &field!/1)
    keys = Enum.map(fields, & &1.key)

    case keys -- Enum.uniq(keys) do
      [key | _] -> raise ArgumentError, "duplicate block key #{inspect(key)}"
      [] -> :ok
    end

    {settings, content} = Enum.split_with(fields, & &1.setting)

    %{
      label: label,
      fields: fields,
      content: content,
      defaults: Map.new(fields, &{&1.key, &1.default}),
      settings: Enum.map(settings, &Map.take(&1, [:key, :label, :options]))
    }
  end

  defp field!({kind, key, type, opts}) do
    key =
      if is_atom(key) and not is_boolean(key) and not is_nil(key),
        do: Atom.to_string(key),
        else: key

    unless is_binary(key) and Regex.match?(~r/\A[a-z][a-zA-Z0-9_]*\z/, key),
      do: raise(ArgumentError, "invalid block key #{inspect(key)}")

    validate_type!(key, type)
    if kind == :setting and type != :select, do: invalid!(key, "settings must be selects")

    allowed =
      [:label, :default] ++
        case type do
          :select -> [:options]
          :number -> [:min, :max]
          _ -> []
        end

    unless Keyword.keyword?(opts) and Keyword.keys(opts) -- allowed == [],
      do: invalid!(key, "expected unique options from #{inspect(allowed)}")

    label = Keyword.get(opts, :label, Phoenix.Naming.humanize(key))
    unless label?(label), do: invalid!(key, "label must be nonblank text")

    options = if type == :select, do: options!(key, opts[:options]), else: []
    min = opts[:min]
    max = opts[:max]

    unless (is_nil(min) or is_number(min)) and (is_nil(max) or is_number(max)) and
             (is_nil(min) or is_nil(max) or min <= max),
           do: invalid!(key, "expected numeric bounds with min <= max")

    default =
      Keyword.get_lazy(opts, :default, fn ->
        case type do
          {:custom, _} -> invalid!(key, "custom fields require a default")
          :boolean -> false
          :number -> 0
          :select -> elem(hd(options), 1)
          _ -> ""
        end
      end)

    field = %{
      key: key,
      type: type,
      label: label,
      options: options,
      min: min,
      max: max,
      default: default,
      setting: kind == :setting
    }

    case normalize(field, default) do
      {:ok, ^default} -> field
      _ when is_tuple(type) -> invalid!(key, "invalid custom default #{inspect(default)}")
      _ -> invalid!(key, "invalid #{type} default #{inspect(default)}")
    end
  end

  defp validate_type!(_, type) when type in @types, do: :ok

  defp validate_type!(key, {:custom, module}) when is_atom(module) do
    unless match?({:module, _}, Code.ensure_compiled(module)) and
             Enum.all?(BlockView.Field.behaviour_info(:callbacks), fn {name, arity} ->
               function_exported?(module, name, arity)
             end),
           do: invalid!(key, "expected a BlockView.Field module, got #{inspect(module)}")
  end

  defp validate_type!(key, type), do: invalid!(key, "unknown type #{inspect(type)}")

  defp options!(key, options) when is_list(options) and options != [] do
    pairs =
      Enum.map(options, fn
        value when is_binary(value) -> {value, value}
        {label, value} -> {label, value}
        _ -> invalid!(key, "expected strings or {label, value} options")
      end)

    values = Enum.map(pairs, &elem(&1, 1))

    unless Enum.all?(pairs, fn {label, value} -> label?(label) and label?(value) end) and
             Enum.uniq(values) == values,
           do: invalid!(key, "expected nonblank labels and unique nonblank string values")

    pairs
  end

  defp options!(key, _), do: invalid!(key, "expected a nonempty options list")
  defp invalid!(key, reason), do: raise(ArgumentError, "block field #{inspect(key)}: #{reason}")
  defp label?(value), do: text?(value) and String.trim(value) != ""
  defp text?(value), do: is_binary(value) and String.valid?(value)

  def validate(fields, attrs) when is_map(attrs) and not is_struct(attrs) do
    {normalized, errors} =
      Enum.reduce(fields, {%{}, %{}}, fn field, {values, errors} ->
        case normalize(field, Map.get(attrs, field.key)) do
          {:ok, value} -> {Map.put(values, field.key, value), errors}
          {:error, message} -> {values, Map.put(errors, field.key, message)}
        end
      end)

    cond do
      errors != %{} -> {:error, errors}
      map_size(normalized) != map_size(attrs) -> {:error, %{"attrs" => "Unexpected attribute"}}
      true -> {:ok, normalized}
    end
  end

  def validate(_, _), do: {:error, %{"attrs" => "Expected an attribute map"}}

  defp normalize(%{type: {:custom, module}}, value) do
    case module.normalize(value) do
      {:ok, normalized} ->
        if BlockView.Registry.json?(normalized),
          do: {:ok, normalized},
          else: {:error, "Expected JSON data"}

      {:error, message} when is_binary(message) ->
        if text?(message), do: {:error, message}, else: {:error, "Invalid field value"}

      _ ->
        {:error, "Invalid field value"}
    end
  end

  defp normalize(%{type: type}, value) when type in [:text, :string] do
    if text?(value), do: {:ok, value}, else: {:error, "Expected text"}
  end

  defp normalize(%{type: :image}, value) do
    if value == "" or
         (text?(value) and
            match?({:ok, %URI{scheme: "https", host: <<_, _::binary>>}}, URI.new(value))),
       do: {:ok, value},
       else: {:error, "Enter an HTTPS URL with a host"}
  end

  defp normalize(%{type: :select, options: options}, value) do
    if List.keymember?(options, value, 1),
      do: {:ok, value},
      else: {:error, "Choose a listed option"}
  end

  defp normalize(%{type: :boolean}, value) when value in [true, "true"], do: {:ok, true}
  defp normalize(%{type: :boolean}, value) when value in [false, "false"], do: {:ok, false}
  defp normalize(%{type: :boolean}, _), do: {:error, "Expected true or false"}

  defp normalize(%{type: :number} = field, value) when is_binary(value) do
    case Integer.parse(value) do
      {number, ""} ->
        normalize(field, number)

      _ ->
        case Float.parse(value) do
          {number, ""} -> normalize(field, number)
          _ -> {:error, "Enter a number"}
        end
    end
  end

  defp normalize(%{type: :number, min: min, max: max}, value) do
    cond do
      not is_number(value) -> {:error, "Enter a number"}
      is_number(min) and value < min -> {:error, "Minimum is #{min}"}
      is_number(max) and value > max -> {:error, "Maximum is #{max}"}
      true -> {:ok, value}
    end
  end
end
