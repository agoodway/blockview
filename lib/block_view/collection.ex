defmodule BlockView.Collection do
  @moduledoc """
  Composes trusted block collections without silently replacing a type.

  Pass a list of type maps or modules exporting `blocks/0`. Modules may declare
  package-relative stylesheets and JavaScript hook factories in `assets/0`.
  The host imports these assets at build time. Composition performs no I/O.
  """
  alias BlockView.Registry

  @type assets :: %{css: [String.t()], hooks: [{String.t(), String.t()}]}
  @callback blocks() :: Registry.t()
  @callback assets() :: assets()
  @optional_callbacks assets: 0

  @spec compose([Registry.t() | module()]) ::
          {:ok, %{registry: Registry.t(), assets: [{module(), assets()}]}} | {:error, term()}
  def compose(sources) when is_list(sources), do: collect(sources, %{}, [])

  defp collect([], blocks, assets) do
    with {:ok, registry} <- Registry.new(blocks) do
      {:ok, %{registry: registry, assets: Enum.reverse(assets)}}
    end
  end

  defp collect([source | rest], blocks, assets) do
    with {:ok, entries} <- entries(source),
         :ok <- unique_types(blocks, entries),
         {:ok, assets} <- add_assets(source, assets) do
      collect(rest, Map.merge(blocks, entries), assets)
    end
  end

  defp entries(map) when is_map(map) and not is_struct(map), do: {:ok, map}

  defp entries(source) do
    with true <- is_atom(source) and Code.ensure_loaded?(source),
         true <- function_exported?(source, :blocks, 0),
         map when is_map(map) and not is_struct(map) <- source.blocks() do
      {:ok, map}
    else
      _ -> {:error, {:invalid_collection, source}}
    end
  end

  defp unique_types(blocks, entries) do
    case entries |> Map.keys() |> Enum.filter(&Map.has_key?(blocks, &1)) |> Enum.sort() do
      [] -> :ok
      [type | _] -> {:error, {:duplicate_type, type}}
    end
  end

  defp add_assets(source, acc) do
    if is_atom(source) and function_exported?(source, :assets, 0) do
      with %{css: css, hooks: hooks} = assets when map_size(assets) == 2 <- source.assets(),
           true <- is_list(css) and Enum.all?(css, &relative_path?/1),
           true <- is_list(hooks) and Enum.all?(hooks, &hook?/1) do
        {:ok, [{source, assets} | acc]}
      else
        _ -> {:error, {:invalid_assets, source}}
      end
    else
      {:ok, acc}
    end
  end

  defp hook?({path, name}) when is_binary(name) do
    relative_path?(path) and Regex.match?(~r/\A[A-Za-z_$][A-Za-z0-9_$]*\z/, name)
  end

  defp hook?(_), do: false

  defp relative_path?(path) when is_binary(path) do
    String.valid?(path) and not String.contains?(path, ["\\", ":", "\0"]) and
      Enum.all?(String.split(path, "/"), &(&1 not in ["", ".", ".."]))
  end

  defp relative_path?(_), do: false
end
