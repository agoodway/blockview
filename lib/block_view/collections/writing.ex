defmodule BlockView.Collections.Writing do
  @moduledoc "Optional writing blocks. Merge into your host catalog before calling Registry.new/1."

  @spec blocks() :: BlockView.Registry.t()
  def blocks do
    %{
      "quote" => __MODULE__.Quote,
      "list" => __MODULE__.List,
      "checklist" => __MODULE__.Checklist,
      "code" => __MODULE__.Code,
      "callout" => __MODULE__.Callout
    }
  end
end
