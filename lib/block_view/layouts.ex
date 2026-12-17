defmodule BlockView.Layouts do
  @moduledoc "Optional page layout blocks. Import priv/static/layouts.css with the editor CSS."

  def blocks do
    %{
      "section" => __MODULE__.Section,
      "container" => __MODULE__.Container,
      "columns" => __MODULE__.Columns,
      "column" => __MODULE__.Column,
      "grid" => __MODULE__.Grid,
      "spacer" => __MODULE__.Spacer
    }
  end

  @spacing ~w(medium none small large)
  @tracks [{"gap", @spacing}, {"columns", ~w(2 1 3 4)}, {"narrow", ~w(1 2 3 4)}]
  @content %{"content" => :any}

  for {mod, label, slots, fields} <- [
        {Section, "Section", %{"content" => :any, "footer" => :any},
         [{"padding", @spacing}, {"gap", @spacing}]},
        {Container, "Container", @content,
         [{"width", ~w(standard narrow wide full)}, {"gap", @spacing}]},
        {Columns, "Columns", %{"columns" => ["column"]}, @tracks},
        {Column, "Column", @content, [{"gap", @spacing}, {"align", ~w(start center end)}]},
        {Grid, "Grid", @content, @tracks},
        {Spacer, "Spacer", %{}, [{"size", @spacing}, {"compact", ~w(small none medium large)}]}
      ] do
    defmodule Module.concat(__MODULE__, mod) do
      @moduledoc false
      @behaviour BlockView.Block
      @label label
      @slots slots
      @defaults Map.new(fields, fn {key, values} -> {key, hd(values)} end)
      @settings (for {key, values} <- fields do
                   name =
                     Map.get(
                       %{"narrow" => "Narrow columns", "compact" => "Narrow size"},
                       key,
                       String.capitalize(key)
                     )

                   %{
                     key: key,
                     label: name,
                     options: Enum.map(values, &{String.capitalize(&1), &1})
                   }
                 end)
      def metadata, do: %{label: @label}
      def defaults, do: @defaults
      def settings, do: @settings
      def slots, do: @slots

      if __MODULE__ == BlockView.Layouts.Column do
        def parents, do: ["columns"]
      end

      def validate(attrs) do
        errors =
          for field <- @settings,
              not Enum.any?(field.options, fn {_, value} -> attrs[field.key] == value end),
              into: %{} do
            {field.key, "Choose a valid option"}
          end

        if errors == %{}, do: {:ok, attrs}, else: {:error, errors}
      end

      defdelegate render(assigns), to: BlockView.Layouts.View
    end
  end
end
