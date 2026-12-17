defmodule BlockView.Block do
  @moduledoc """
  A trusted Phoenix component registered by the host. Defaults define required
  attribute keys. Declare additional keys with optional_attributes/0.
  Validation runs on the full attribute map, including settings.
  Use `use BlockView.Block` and `block/2` to generate these callbacks, or
  implement them directly with `use Phoenix.Component` and `@behaviour BlockView.Block`.
  Render content inputs inside the supplied form using names like `attrs[content]`.
  """
  @callback metadata() :: %{
              required(:label) => String.t(),
              optional(:category) => String.t(),
              optional(:description) => String.t(),
              optional(:keywords) => [String.t()],
              optional(:icon) => String.t(),
              optional(:thumbnail) => String.t() | nil,
              optional(atom()) => term()
            }
  @callback defaults() :: map()
  @callback optional_attributes() :: [String.t()]
  @callback validate(map()) :: {:ok, map()} | {:error, map()}
  @callback render(map()) :: Phoenix.LiveView.Rendered.t()
  @callback settings() :: [
              %{key: String.t(), label: String.t(), options: [{String.t(), String.t()}]}
            ]
  @optional_callbacks settings: 0, optional_attributes: 0

  defmacro __using__([]) do
    quote do
      use Phoenix.Component
      @behaviour BlockView.Block
      import BlockView.Block, only: [block: 2]
      @before_compile BlockView.Block
    end
  end

  @doc false
  defmacro __before_compile__(env) do
    unless Module.has_attribute?(env.module, :block_view_schema) do
      raise ArgumentError, "use BlockView.Block requires a block declaration"
    end

    quote do: :ok
  end

  @doc """
  Defines a block with content fields and optional select settings.

      use BlockView.Block

      block "Quote" do
        field :body, :text
        field :author, :string, default: "Anonymous"
        setting :alignment, options: ~w(left right)
      end

  Override `display/1` for read-only HEEx, `input/1` for a single control,
  or `edit/1` for the entire editing surface. All behaviour callbacks are
  overridable. See docs/authoring.md for field types and examples.
  """
  defmacro block(label, do: body) do
    entries =
      case body do
        {:__block__, _, entries} -> entries
        nil -> []
        entry -> [entry]
      end

    declarations = Enum.map(entries, &declaration/1)

    quote do
      if Module.has_attribute?(__MODULE__, :block_view_schema) do
        raise ArgumentError, "only one block declaration is allowed per module"
      end

      @block_view_schema BlockView.Block.Schema.build!(unquote(label), unquote(declarations))

      @impl true
      def metadata, do: %{label: @block_view_schema.label}
      @impl true
      def defaults, do: @block_view_schema.defaults
      @impl true
      def settings, do: @block_view_schema.settings
      @impl true
      def validate(attrs), do: BlockView.Block.Schema.validate(@block_view_schema.fields, attrs)

      @impl true
      def render(assigns) do
        assigns =
          assigns
          |> assign(:attrs, assigns.block["attrs"])
          |> assign(:fields, @block_view_schema.content)

        if assigns.editing, do: edit(assigns), else: display(assigns)
      end

      def display(assigns), do: BlockView.Block.Controls.display(assigns)
      def edit(assigns), do: BlockView.Block.Controls.edit(assign(assigns, :input, &input/1))
      def input(assigns), do: BlockView.Block.Controls.input(assigns)

      defoverridable metadata: 0,
                     defaults: 0,
                     settings: 0,
                     validate: 1,
                     render: 1,
                     display: 1,
                     edit: 1,
                     input: 1
    end
  end

  defp declaration({:field, _, [key, type]}),
    do: quote(do: {:field, unquote(key), unquote(type), []})

  defp declaration({:field, _, [key, type, opts]}),
    do: quote(do: {:field, unquote(key), unquote(type), unquote(opts)})

  defp declaration({:setting, _, [key, opts]}),
    do: quote(do: {:setting, unquote(key), :select, unquote(opts)})

  defp declaration({:setting, _, [key, type, opts]}),
    do: quote(do: {:setting, unquote(key), unquote(type), unquote(opts)})

  defp declaration(other),
    do: raise(ArgumentError, "expected a field or setting, got: #{Macro.to_string(other)}")
end
