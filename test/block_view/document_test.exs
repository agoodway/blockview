defmodule BlockView.DocumentTest do
  use ExUnit.Case, async: true
  alias BlockView.Document

  test "empty v1 document and unique DOM-safe ids" do
    assert Document.empty() == %{"version" => 1, "blocks" => []}
    id = Document.new_id()
    assert id =~ ~r/\A[A-Za-z0-9_-]+\z/
    refute id == Document.new_id()
  end
end
