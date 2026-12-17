defmodule BlockView.Collections.Interactive.Form do
  @moduledoc """
  A required, single-question visitor form. The parent LiveView handles
  "block_view_response". Responses are never written to the document.
  """
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Interactive

  @kinds ~w(text email textarea)

  def metadata, do: %{label: "Form"}

  def defaults,
    do: %{"prompt" => "What would you like to know?", "kind" => "text", "submit" => "Send"}

  def validate(%{"prompt" => prompt, "kind" => kind, "submit" => submit} = attrs)
      when map_size(attrs) == 3 do
    cond do
      not Interactive.label?(prompt) ->
        {:error, %{"prompt" => "Enter a question (up to 256 bytes)"}}

      not Interactive.label?(submit) ->
        {:error, %{"submit" => "Enter a button label (up to 256 bytes)"}}

      kind not in @kinds ->
        {:error, %{"kind" => "Choose a response format"}}

      true ->
        {:ok, attrs}
    end
  end

  def validate(_), do: {:error, %{"attrs" => "Expected form attributes"}}

  @doc """
  Check submission parameters against the expected render scope and a form
  block from the host's authorized document. Returns only the trimmed answer.
  """
  def response(scope, %{"type" => "form", "id" => id, "attrs" => %{"kind" => kind}}, %{
        "scope" => scope,
        "block_id" => id,
        "answer" => answer
      })
      when kind in @kinds and is_binary(answer) and byte_size(answer) <= 8000 do
    with true <- String.valid?(answer),
         value = String.trim(answer),
         true <- value != "" and String.length(value) <= limit(kind),
         true <- kind != "email" or Regex.match?(~r/\A[^\s@]+@[^\s@]+\z/u, value) do
      {:ok, value}
    else
      _ -> {:error, :invalid_response}
    end
  end

  def response(_, _, _), do: {:error, :invalid_response}

  defp limit("textarea"), do: 2000
  defp limit(_), do: 254

  def render(assigns) do
    assigns =
      assign(assigns, attrs: assigns.block["attrs"], base: Interactive.instance_id(assigns))

    ~H"""
    <%= if @editing do %>
      <fieldset id={@id} class="bv-questions">
        <legend>Form</legend>
        <label>Question <input name="attrs[prompt]" value={@attrs["prompt"]} required /></label>
        <label>
          Response format
          <select name="attrs[kind]">
            <option
              :for={
                {kind, label} <- [
                  {"text", "Short answer"},
                  {"textarea", "Long answer"},
                  {"email", "Email"}
                ]
              }
              value={kind}
              selected={@attrs["kind"] == kind}
            >
              {label}
            </option>
          </select>
        </label>
        <label>Button label <input name="attrs[submit]" value={@attrs["submit"]} required /></label>
      </fieldset>
    <% else %>
      <form
        id={@id}
        class="bv-questions"
        aria-labelledby={@base <> "-prompt"}
        method="post"
        phx-submit="block_view_response"
      >
        <input type="hidden" name="scope" value={@editor_id} />
        <input type="hidden" name="block_id" value={@block["id"]} />
        <label id={@base <> "-prompt"} for={@base <> "-answer"}>{@attrs["prompt"]}</label>
        <textarea
          :if={@attrs["kind"] == "textarea"}
          id={@base <> "-answer"}
          name="answer"
          required
          maxlength={limit("textarea")}
        ></textarea>
        <input
          :if={@attrs["kind"] in ["email", "text"]}
          id={@base <> "-answer"}
          type={@attrs["kind"]}
          name="answer"
          required
          maxlength={limit(@attrs["kind"])}
        />
        <button type="submit" class="bv-primary">{@attrs["submit"]}</button>
      </form>
    <% end %>
    """
  end
end
