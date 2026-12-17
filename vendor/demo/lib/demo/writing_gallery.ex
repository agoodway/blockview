defmodule Demo.WritingGallery do
  alias BlockView.Collections.{Marketing, Writing}

  def blocks do
    {callout, writing} = Map.pop!(Writing.blocks(), "callout")
    {testimonial, marketing} = Map.pop!(Marketing.blocks(), "testimonial")

    writing
    |> Map.put("writing_callout", callout)
    |> Map.put("marketing_testimonial", testimonial)
    |> Map.merge(marketing)
  end

  def document do
    modules = blocks()

    examples = [
      {"hero",
       %{
         "title" => "Field Notes",
         "content" =>
           "A Saturday workshop for writers who want to tell stories about the places they live.",
         "label" => "Explore the workshop",
         "url" => "https://example.org/workshop"
       }},
      {"quote",
       %{
         "content" => "Start with a detail you could only find on this street.",
         "attribution" => "The Field Notes handbook"
       }},
      {"list",
       %{
         "items" =>
           "Walk the neighborhood\nSketch a scene in 150 words\nRead your draft to a partner",
         "style" => "numbered"
       }},
      {"checklist",
       %{
         "items" => [
           %{"text" => "Reserve a seat", "done" => true},
           %{"text" => "Pack a notebook and pen", "done" => false}
         ]
       }},
      {"writing_callout",
       %{"tone" => "tip", "content" => "Bring an umbrella. We walk even when it rains."}},
      {"code",
       %{
         "language" => "html",
         "content" => "<article>\n  <h2>On the corner of Pine and Third</h2>\n</article>"
       }},
      {"marketing_testimonial",
       %{
         "name" => "Sam Rivera",
         "role" => "Spring workshop participant",
         "content" =>
           "I’ve walked past the old station a hundred times. Now I have a story about the man who winds its clock."
       }},
      {"pricing",
       %{
         "plan" => "Saturday workshop",
         "price" => "$45",
         "period" => "per person",
         "features" => "Guided walk\nSmall group feedback\nPrinted handbook",
         "label" => "Reserve a seat",
         "url" => "https://example.org/reserve",
         "style" => "featured"
       }},
      {"button",
       %{
         "label" => "Browse more dates",
         "url" => "https://example.org/dates",
         "style" => "outline"
       }}
    ]

    blocks =
      for {type, patch} <- examples do
        attrs = Map.merge(Map.fetch!(modules, type).defaults(), patch)
        %{"id" => type, "type" => type, "attrs" => attrs}
      end

    %{"version" => 1, "blocks" => blocks}
  end
end
