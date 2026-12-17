defmodule BlockView.Storage.EctoTest do
  use ExUnit.Case, async: true
  alias BlockView.Storage.{Changeset, Type}
  alias Ecto.ParameterizedType

  @document BlockView.Document.empty()

  test "parameterized type validates current data on cast and dump and upgrades on load" do
    type =
      ParameterizedType.init(Type,
        registry: BlockView.builtins(),
        storage: [
          schema_version: 2,
          migrations: %{1 => %{document: fn _ -> {:ok, @document} end}}
        ]
      )

    assert {:ok, @document} = Ecto.Type.cast(type, @document)

    assert {:ok, %{"document" => @document, "schema_version" => 2}} =
             Ecto.Type.dump(type, @document)

    assert {:ok, @document} = Ecto.Type.load(type, %{"version" => 1, "blocks" => ["legacy"]})

    assert {:ok, %{"schema_version" => 2, "document" => @document} = stored} =
             Ecto.Type.embedded_dump(type, @document, :json)

    assert {:ok, @document} = Ecto.Type.embedded_load(type, stored, :json)

    assert {:ok, @document} =
             Ecto.Type.embedded_load(type, %{"version" => 1, "blocks" => ["legacy"]}, :json)

    assert {:error, _} = Ecto.Type.cast(type, %{})
    assert :error = Ecto.Type.dump(type, %{})
    assert :error = Ecto.Type.load(type, %{})
  end

  test "plain map fields receive changeset errors" do
    validate = fn doc ->
      {%{}, %{body: :map}}
      |> Ecto.Changeset.cast(%{body: doc}, [:body])
      |> Changeset.validate_document(:body, BlockView.builtins())
    end

    assert validate.(@document).valid?
    assert [{:body, {_, [reason: :invalid_document]}}] = validate.(%{}).errors
  end
end
