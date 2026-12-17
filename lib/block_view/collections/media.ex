defmodule BlockView.Collections.Media do
  @moduledoc "Optional native media blocks. Merge blocks/0 into the host catalog before registry creation."
  alias BlockView.Collections.Media

  def blocks do
    %{
      "video" => Media.Video,
      "audio" => Media.Audio,
      "gallery" => Media.Gallery,
      "file" => Media.File
    }
  end
end
