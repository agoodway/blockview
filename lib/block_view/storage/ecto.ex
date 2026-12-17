if Code.ensure_loaded?(Ecto.ParameterizedType) do
  defmodule BlockView.Storage.Type do
    @moduledoc """
    Optional Ecto parameterized type for a non-null map column. Set
    `registry:` to a registry map or a zero-arity function returning one.
    Set `storage:` to options for BlockView.Storage or a zero-arity function.
    Cast accepts current documents. Dump and load use versioned envelopes.
    """
    use Ecto.ParameterizedType
    alias BlockView.{Codec, Storage}

    def init(opts), do: {Keyword.fetch!(opts, :registry), Keyword.get(opts, :storage, [])}
    def type(_), do: :map
    def embed_as(_, _), do: :dump
    def equal?(a, b, _), do: a === b

    def cast(value, {registry, _}) do
      case Codec.load(value, resolve(registry)) do
        {:ok, _} = ok -> ok
        {:error, reason} -> {:error, [message: "is not a valid document", reason: reason]}
      end
    end

    def load(value, _, {registry, opts}),
      do: result(Storage.load(value, resolve(registry), resolve(opts)))

    def dump(nil, _, _), do: {:ok, nil}

    def dump(value, _, {registry, opts}),
      do: result(Storage.dump(value, resolve(registry), resolve(opts)))

    defp resolve(fun) when is_function(fun, 0), do: fun.()
    defp resolve(value), do: value

    defp result({:ok, _} = ok), do: ok
    defp result({:error, _}), do: :error
  end

  defmodule BlockView.Storage.Changeset do
    @moduledoc "Optional Ecto helper for hosts with a plain :map field."

    @doc "Validate and normalize a changed document before saving."
    def validate_document(changeset, field, registry) do
      case Ecto.Changeset.fetch_change(changeset, field) do
        :error ->
          changeset

        {:ok, value} ->
          case BlockView.Codec.load(value, registry) do
            {:ok, valid} ->
              Ecto.Changeset.put_change(changeset, field, valid)

            {:error, reason} ->
              Ecto.Changeset.add_error(changeset, field, "is not a valid document",
                reason: reason
              )
          end
      end
    end
  end
end
