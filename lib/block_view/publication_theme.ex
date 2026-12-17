defmodule BlockView.PublicationTheme do
  @moduledoc """
  A reusable set of presentation defaults for `BlockView.render/1`.

  Implement `theme/0` in trusted application code. Return a map with optional
  `:base` ("light" or "dark"), `:classes` and `:renderers`. Use `:root` for
  the reader class and atom or string block types for block classes. Renderer
  keys must be registered type strings and values must export `render/1`.
  Explicit classes and renderers replace the corresponding entries by key.
  """

  @callback theme() :: map()

  @doc "Resolves and validates a reader's presentation before rendering any blocks."
  @spec resolve!(map(), map()) :: map()
  def resolve!(options, registry) do
    theme = theme!(Map.get(options, :theme, "light"))
    base = Map.get(theme, :base, "light")

    unless base in ~w(light dark),
      do: raise(ArgumentError, "invalid theme base: #{inspect(base)}")

    classes = Map.merge(classes!(theme, registry), classes!(options, registry))
    {root_class, classes} = Map.pop(classes, :root)

    %{
      mode: mode!(Map.get(options, :margin, true), Map.get(options, :headless, false)),
      base: base,
      root_class: root_class,
      classes: classes,
      renderers: Map.merge(renderers!(theme, registry), renderers!(options, registry))
    }
  end

  defp mode!(margin, _) when not is_boolean(margin),
    do: raise(ArgumentError, "expected boolean margin, got: #{inspect(margin)}")

  defp mode!(_, true), do: :headless
  defp mode!(true, false), do: :margin
  defp mode!(false, false), do: :classic

  defp mode!(_, value),
    do: raise(ArgumentError, "expected boolean headless, got: #{inspect(value)}")

  defp theme!(base) when base in ~w(light dark), do: %{base: base}

  defp theme!(module) do
    unless exports?(module, :theme, 0) do
      raise ArgumentError,
            "expected theme \"light\", \"dark\" or a module exporting theme/0, got: #{inspect(module)}"
    end

    theme = map!(module.theme(), :theme)

    case Map.keys(theme) -- [:base, :classes, :renderers] do
      [] -> theme
      keys -> raise ArgumentError, "unknown theme options: #{inspect(keys)}"
    end
  end

  defp classes!(source, registry) do
    source
    |> Map.get(:classes, %{})
    |> map!(:classes)
    |> Enum.reduce(%{}, fn {key, value}, classes ->
      type = if is_atom(key) and key != :root, do: Atom.to_string(key), else: key

      cond do
        type != :root and not is_map_key(registry, type) ->
          raise ArgumentError, "unknown block type in classes: #{inspect(key)}"

        Map.has_key?(classes, type) ->
          raise ArgumentError, "duplicate block type in classes: #{inspect(type)}"

        not is_binary(value) or not String.valid?(value) ->
          raise ArgumentError,
                "expected a string in classes for #{inspect(key)}, got: #{inspect(value)}"

        true ->
          Map.put(classes, type, value)
      end
    end)
  end

  defp renderers!(source, registry) do
    renderers = map!(Map.get(source, :renderers, %{}), :renderers)

    Enum.each(renderers, fn {type, module} ->
      unless is_binary(type) and Map.has_key?(registry, type) do
        raise ArgumentError,
              "expected a registered block type string in renderers, got: #{inspect(type)}"
      end

      unless exports?(module, :render, 1) do
        raise ArgumentError,
              "expected a module exporting render/1 in renderers for #{inspect(type)}, got: #{inspect(module)}"
      end
    end)

    renderers
  end

  defp map!(value, _) when is_map(value) and not is_struct(value), do: value

  defp map!(value, key),
    do: raise(ArgumentError, "expected a map for #{key}, got: #{inspect(value)}")

  defp exports?(module, name, arity),
    do:
      is_atom(module) and Code.ensure_loaded?(module) and function_exported?(module, name, arity)
end
