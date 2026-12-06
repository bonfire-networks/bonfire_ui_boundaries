defmodule Bonfire.Web.Storybook.Boundaries.YesMaybeFalse do
  use PhoenixStorybook.Story, :component

  alias Bonfire.UI.Boundaries.YesMaybeFalseLive.Examples

  def function, do: Examples.function()

  def variations do
    for example <- Examples.examples() do
      %Variation{
        id: example.id,
        description: example.description,
        attributes: example.attributes
      }
    end
  end
end
