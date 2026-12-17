defmodule DemoWeb.PlaygroundLive do
  use DemoWeb, :live_view
  alias BlockView.{Editor, Metadata}
  alias BlockView.Margin.Controls
  alias Demo.{Catalog, Playground, Profile}

  @pages [
    sandbox: {"Sandbox", "/playground"},
    gallery: {"Block gallery", "/playground/gallery"},
    examples: {"Source", "/playground/examples"},
    performance: {"Performance lab", "/playground/performance"}
  ]

  @external_resource Path.expand("../blocks/callout.ex", __DIR__)
  @external_resource Path.expand("../blocks/byline.ex", __DIR__)
  @external_resource Path.expand("../blocks/testimonial.ex", __DIR__)
  @sources %{
    "testimonial" => File.read!(Path.expand("../blocks/testimonial.ex", __DIR__)),
    "callout" => File.read!(Path.expand("../blocks/callout.ex", __DIR__)),
    "byline" => File.read!(Path.expand("../blocks/byline.ex", __DIR__))
  }

  @impl true
  def mount(_, _, socket) do
    registry = Catalog.registry()

    {:ok,
     assign(socket,
       registry: registry,
       sandbox: Playground.sandbox(),
       examples: Enum.sort(Catalog.examples()),
       pages: @pages,
       sizes: Profile.sizes()
     )}
  end

  @impl true
  def handle_params(params, _, socket) do
    action = socket.assigns.live_action
    {title, _path} = @pages[action]
    socket = assign(socket, page_title: title, lab: nil, metrics: nil)

    if action in [:gallery, :examples] do
      catalog = if action == :examples, do: Catalog.examples(), else: socket.assigns.registry
      default = if action == :examples, do: "callout", else: "heading"
      type = if Map.has_key?(catalog, params["type"]), do: params["type"], else: default
      entries = cards(catalog)
      detail = action == :examples or Map.has_key?(catalog, params["type"])

      {:noreply,
       assign(socket,
         detail: detail,
         entries: entries,
         matches: entries,
         filter: "",
         type: type,
         source: @sources[type],
         specimen_mode: "edit",
         specimen: Playground.specimen(type, socket.assigns.registry)
       )}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("filter", %{"filter" => filter}, %{assigns: %{live_action: :gallery}} = socket)
      when is_binary(filter) do
    matches = Enum.filter(socket.assigns.entries, &Metadata.matches?(&1, filter))
    {:noreply, assign(socket, filter: filter, matches: matches)}
  end

  def handle_event(
        "specimen_mode",
        %{"mode" => mode},
        %{assigns: %{live_action: action}} = socket
      )
      when action in [:gallery, :examples] and mode in ~w(edit display) do
    {:noreply, assign(socket, specimen_mode: mode)}
  end

  def handle_event("reset_specimen", _, %{assigns: %{live_action: action}} = socket)
      when action in [:gallery, :examples] do
    {:noreply,
     assign(socket, specimen: Playground.specimen(socket.assigns.type, socket.assigns.registry))}
  end

  def handle_event("reset", _, %{assigns: %{live_action: :sandbox}} = socket) do
    {:noreply, assign(socket, sandbox: Playground.sandbox())}
  end

  def handle_event("try", _, %{assigns: %{specimen: %{errors: errors}}} = socket)
      when map_size(errors) > 0, do: {:noreply, socket}

  def handle_event("try", _, %{assigns: %{live_action: action}} = socket)
      when action in [:gallery, :examples] do
    sandbox = Playground.try_in_sandbox(socket.assigns.sandbox, socket.assigns.specimen)
    {:noreply, socket |> assign(:sandbox, sandbox) |> push_patch(to: ~p"/playground")}
  end

  def handle_event(
        "profile",
        %{"size" => size},
        %{assigns: %{live_action: :performance}} = socket
      ) do
    case Enum.find(Profile.sizes(), &(to_string(&1) == size)) do
      nil ->
        {:reply, %{ok: false}, socket}

      count ->
        {lab, metrics} = Profile.run(count, socket.assigns.registry)
        {:reply, %{ok: true}, assign(socket, lab: lab, metrics: metrics)}
    end
  end

  def handle_event("block_view:" <> _ = event, params, socket) do
    case socket.assigns.live_action do
      :sandbox ->
        {:noreply, update(socket, :sandbox, &Editor.handle(&1, event, params))}

      :performance when socket.assigns.lab != nil ->
        {:noreply, update(socket, :lab, &Editor.handle(&1, event, params))}

      action when action in [:gallery, :examples] and event == "block_view:update" ->
        {:noreply, update(socket, :specimen, &Editor.handle(&1, event, params))}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("block_view_response", params, socket) do
    documents =
      case socket.assigns.live_action do
        :sandbox -> %{"sandbox" => socket.assigns.sandbox.document}
        :performance -> if lab = socket.assigns.lab, do: %{lab.id => lab.document}, else: %{}
        _ -> %{"result" => socket.assigns.specimen.document}
      end

    DemoWeb.Responses.submit(socket, params, documents)
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  @order ~w(text heading image divider quote list checklist code callout video audio gallery file
            section container columns column grid spacer hero button pricing byline testimonial
            marketing_testimonial writing_callout tabs accordion form live_component)
  @shortcuts %{
    "heading" => "#",
    "divider" => "---",
    "quote" => ">",
    "list" => "-",
    "checklist" => "[]",
    "code" => "```"
  }

  defp cards(catalog) do
    for type <- @order ++ (Map.keys(catalog) -- @order), module = catalog[type] do
      Map.put(Metadata.entry(type, module), :shortcut, @shortcuts[type])
    end
  end

  defp devices(assigns) do
    ~H"""
    <div class="pg-devices" role="group" aria-label="Preview width">
      <button
        :for={device <- ~w(desktop phone)}
        type="button"
        class="pg-icon"
        data-device={device}
        aria-pressed={to_string(device == "desktop")}
        aria-label={String.capitalize(device) <> " width"}
        title={String.capitalize(device) <> " width"}
      >
        <.icon name={device} />
      </button>
    </div>
    """
  end

  defp inspector(assigns) do
    ~H"""
    <aside id="pg-inspector" class="pg-inspector" aria-label="JSON inspector">
      <div class="pg-bar">
        <h2>Document JSON</h2>
        <button type="button" id="copy-json" class="pg-button" phx-hook="CopyJSON" aria-live="polite">
          Copy JSON
        </button>
        <button type="button" class="pg-icon" id="pg-close" aria-label="Close JSON">
          <.icon name="close" />
        </button>
      </div>
      <pre id="document-json" tabindex="0">{Jason.encode!(@document, pretty: true)}</pre>
      <small>Last valid document · v{@document["version"]} · {byte_size(Jason.encode!(@document))} bytes</small>
    </aside>
    """
  end

  defp fields(assigns) do
    block = List.last(BlockView.Document.entries(assigns.editor.document)).block
    {:ok, module} = BlockView.Registry.fetch(assigns.editor.registry, block["type"])
    settings = if function_exported?(module, :settings, 0), do: module.settings(), else: []
    assigns = assign(assigns, module: module, block: block, settings: settings)

    ~H"""
    <div data-block-view data-bv-theme="light" class="pg-fields" id={"fields-#{@block["id"]}"}>
      <form
        phx-change="block_view:update"
        phx-submit="block_view:update"
        phx-no-unused-field
        id={"form-#{@block["id"]}"}
        phx-value-id={@block["id"]}
      >
        <input type="hidden" name="editor_id" value={@editor.id} />
        <.content_field
          registry={@editor.registry}
          module={@module}
          block={@block}
          editor_id={@editor.id}
        />
      </form>
      <form
        :if={@settings != []}
        class="pg-settings"
        id={"settings-#{@block["id"]}"}
        phx-change="block_view:update"
        phx-submit="block_view:update"
        phx-no-unused-field
        phx-value-id={@block["id"]}
      >
        <input type="hidden" name="editor_id" value={@editor.id} />
        <label :for={setting <- @settings}>
          {setting.label}
          <select name={"attrs[#{setting.key}]"}>
            <option
              :for={{label, value} <- setting.options}
              value={value}
              selected={value == @block["attrs"][setting.key]}
            >
              {label}
            </option>
          </select>
        </label>
      </form>
      <p :for={{field, message} <- @editor.errors} class="bv-error" role="alert">
        {field} — {message}
      </p>
    </div>
    """
  end

  defp content_field(assigns) do
    assigns
    |> assign(:id, "field-#{assigns.block["id"]}")
    |> assign(:editing, true)
    |> assigns.module.render()
  end

  defp lab(assigns) do
    ~H"""
    <section id="lab" phx-hook="Profile">
      <div class="pg-split">
        <div class="pg-card">
          <h2 class="pg-kicker">Document</h2>
          <p>Choose a sample size. Running a new sample discards edits to the previous one.</p>
          <div class="pg-buttons">
            <button
              :for={size <- @sizes}
              type="button"
              class="pg-button pg-outline"
              data-size={size}
              aria-pressed={to_string(@metrics != nil and @metrics.size == size)}
            >{size} blocks</button>
          </div>
        </div>
        <div class="pg-card">
          <h2 class="pg-kicker">Scenario</h2>
          <h3>Edit the last paragraph</h3>
          <p>Validate → edit → render the entire editor</p>
          <output id="latency" phx-update="ignore" aria-live="polite">Choose a size to start.</output>
        </div>
      </div>
      <dl :if={@metrics} class="pg-metrics" id="measurements">
        <div
          :for={
            {label, key, unit} <- [
              {"Validate", :load, "µs"},
              {"Last edit", :update, "µs"},
              {"Editor render", :render, "µs"},
              {"Document JSON", :json_bytes, "B"},
              {"Editor HTML", :html_bytes, "B"}
            ]
          }
          class="pg-card"
        >
          <dt class="pg-kicker">{label}</dt><dd data-metric={key}>{@metrics[key]} {unit}</dd>
        </div>
      </dl>
      <p :if={@metrics}>
        Server timings for {@metrics.size} blocks · uncompressed sizes · browser time includes the server sample and LiveView patch.
      </p>
    </section>
    <section :if={@editor} id="lab-document" class="pg-card">
      <BlockView.editor
        editor={@editor}
        sortable={true}
        on_toggle_theme={JS.dispatch("click", to: "#pg-theme")}
      />
    </section>
    """
  end

  @icons %{
    "layers" => "M2 7l10-5 10 5-10 5ZM2 12l10 5 10-5M2 17l10 5 10-5",
    "sandbox" => "M5 2h9l5 5v15H5ZM14 2v6h5M9 12h6m-6 4h4",
    "code" => "M7 7l-5 5 5 5m10-10 5 5-5 5M14 3l-4 18",
    "performance" => "M3 7h4m4 0h10M3 17h10m4 0h4M7 5h4v4H7ZM13 15h4v4h-4Z",
    "desktop" => "M2 4h20v13H2Zm10 13v4m-4 0h8",
    "phone" => "M7 2h10v20H7Zm5 17h.01",
    "moon" => "M20 15A9 9 0 0 1 9 4a9 9 0 1 0 11 11Z",
    "search" => "M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0Zm-2 5 6 6",
    "close" => "M5 5l14 14M5 19 19 5",
    "add" => "M4 12h16M12 4v16",
    "menu" => "M3 5h18M3 12h18M3 19h18",
    "more" => "M4 12h.5m7.5 0h.5m7.5 0h.5"
  }

  defp icon(assigns) do
    assigns = assign(assigns, :path, Map.get(@icons, to_string(assigns.name), @icons["layers"]))

    ~H"""
    <svg
      width="18"
      height="18"
      aria-hidden="true"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.75"
      stroke-linecap="round"
      stroke-linejoin="round"
    >
      <path d={@path} />
    </svg>
    """
  end
end
