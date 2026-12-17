defmodule BlockView.Media do
  @moduledoc """
  Server-side configuration and host callbacks for managing media. Hosts own
  authorization, storage and delivery. The upload path is valid only during
  consumption. Use the request ID to make storage retries idempotent.
  """
  @enforce_keys [:adapter, :context]
  defstruct @enforce_keys

  @type context :: %{
          required(:actor) => term(),
          required(:document_id) => term(),
          required(:editor_id) => String.t(),
          required(:generation) => term(),
          optional(atom()) => term()
        }
  @type t :: %__MODULE__{adapter: module(), context: context()}
  @type action :: :upload | :list | :attach | :read
  @type kind :: :image | :audio | :video | :file
  @type reason :: :forbidden | :invalid | :too_large | :unavailable | :stale | :busy
  @type source :: {:asset, String.t()} | {:url, String.t()}
  @type asset :: %{kind: kind(), source: source()}
  @type file :: %{
          path: String.t(),
          name: String.t(),
          mime: String.t(),
          size: non_neg_integer(),
          request_id: String.t()
        }
  @type item :: %{
          required(:kind) => kind(),
          required(:source) => {:asset, String.t()},
          required(:label) => String.t(),
          optional(:thumbnail_url) => String.t()
        }
  @type urls :: %{optional(String.t()) => String.t()}
  @callback options(context()) :: keyword()
  @callback authorize(context(), action(), String.t() | nil) :: :ok | {:error, reason()}
  @callback upload(file(), context()) :: {:ok, asset()} | {:error, reason()}
  @callback resolve([String.t()], context()) :: urls()
  @callback list(String.t(), term(), context()) :: {:ok, [item()], term()} | {:error, reason()}
  @optional_callbacks list: 3

  @spec new(module(), context()) :: t()
  def new(adapter, context), do: %__MODULE__{adapter: adapter, context: context}
end
