defmodule BlockView.Registry do
  @moduledoc "A map of type names to trusted, host-supplied block modules."

  @type t :: %{optional(String.t()) => module()}

  @spec new(map()) :: {:ok, t()} | {:error, term()}
  def new(entries) when is_map(entries) and not is_struct(entries) do
    case Enum.find(entries, fn {type, module} -> not valid_entry?(type, module) end) do
      nil -> {:ok, entries}
      {type, _} -> {:error, {:invalid_block, type}}
    end
  end

  def new(_), do: {:error, :invalid_registry}

  @spec fetch(t(), term()) :: {:ok, module()} | :error
  def fetch(registry, type), do: Map.fetch(registry, type)

  defp valid_entry?(type, module) do
    with true <- is_binary(type) and type != "" and String.valid?(type),
         true <- is_atom(module) and Code.ensure_loaded?(module),
         true <- function_exported?(module, :metadata, 0),
         true <- function_exported?(module, :defaults, 0),
         true <- function_exported?(module, :validate, 1),
         true <- function_exported?(module, :render, 1),
         true <- BlockView.Metadata.valid?(module.metadata()),
         defaults when is_map(defaults) <- module.defaults(),
         true <- valid_optional?(module, defaults),
         {:ok, _} <- validate(module, defaults) do
      not function_exported?(module, :settings, 0) or valid_settings?(module.settings(), defaults)
    else
      _ -> false
    end
  end

  defp valid_optional?(module, defaults) do
    keys = optional_attributes(module)
    is_list(keys) and Enum.all?(keys, &(is_binary(&1) and not Map.has_key?(defaults, &1)))
  end

  defp optional_attributes(module) do
    if function_exported?(module, :optional_attributes, 0),
      do: module.optional_attributes(),
      else: []
  end

  defp valid_settings?(settings, defaults) do
    is_list(settings) and
      Enum.all?(settings, fn
        %{key: key, label: label, options: options} when is_binary(label) and is_list(options) ->
          Map.has_key?(defaults, key) and
            Enum.all?(options, fn
              {name, value} -> is_binary(name) and is_binary(value)
              _ -> false
            end)

        _ ->
          false
      end)
  end

  @doc false
  def validate(module, attrs) do
    defaults = module.defaults()
    optional = optional_attributes(module)

    with true <- valid_attrs?(attrs, defaults, optional),
         {:ok, normalized} <- module.validate(attrs),
         true <- normalized === attrs or valid_attrs?(normalized, defaults, optional) do
      {:ok, normalized}
    else
      {:error, errors} when is_map(errors) and not is_struct(errors) and map_size(errors) > 0 ->
        if Enum.all?(errors, fn {field, message} -> is_binary(field) and is_binary(message) end) do
          {:error, errors}
        else
          {:error, :invalid_attributes}
        end

      _ ->
        {:error, :invalid_attributes}
    end
  end

  defp valid_attrs?(attrs, defaults, []) when is_map(attrs) and not is_struct(attrs) do
    map_size(attrs) == map_size(defaults) and valid_attr_entries?(:maps.iterator(attrs), defaults)
  end

  defp valid_attrs?(attrs, defaults, optional) when is_map(attrs) and not is_struct(attrs) do
    expected = map_size(defaults)
    size = map_size(attrs)

    size >= expected and
      valid_attr_entries_with_optional?(:maps.iterator(attrs), defaults, optional, 0) == expected
  end

  defp valid_attrs?(_, _, _), do: false

  defp valid_attr_entries?(iter, defaults) do
    case :maps.next(iter) do
      :none ->
        true

      {key, value, next_iter} ->
        is_binary(key) and Map.has_key?(defaults, key) and String.valid?(key) and json?(value) and
          valid_attr_entries?(next_iter, defaults)
    end
  end

  defp valid_attr_entries_with_optional?(iter, defaults, optional, matched) do
    case :maps.next(iter) do
      :none ->
        matched

      {key, value, next_iter} ->
        cond do
          not is_binary(key) or not String.valid?(key) or not json?(value) ->
            -1

          Map.has_key?(defaults, key) ->
            valid_attr_entries_with_optional?(next_iter, defaults, optional, matched + 1)

          key in optional ->
            valid_attr_entries_with_optional?(next_iter, defaults, optional, matched)

          true ->
            -1
        end
    end
  end

  @doc false
  def json?(value) when is_binary(value), do: String.valid?(value)
  def json?(value) when is_number(value) or is_boolean(value) or is_nil(value), do: true

  def json?(value) when is_map(value) and not is_struct(value) do
    json_map?(:maps.iterator(value))
  end

  def json?(value) when is_list(value), do: json_list?(value)
  def json?(_), do: false

  defp json_map?(iter) do
    case :maps.next(iter) do
      :none ->
        true

      {key, item, next_iter} ->
        is_binary(key) and String.valid?(key) and json?(item) and json_map?(next_iter)
    end
  end

  defp json_list?([]), do: true
  defp json_list?([head | tail]), do: json?(head) and json_list?(tail)
  defp json_list?(_), do: false
end
