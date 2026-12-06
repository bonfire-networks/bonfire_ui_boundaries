defmodule Bonfire.UI.Boundaries.YesMaybeFalseLive.Examples do
  @moduledoc "Examples of `Bonfire.UI.Boundaries.YesMaybeFalseLive` with fake data and no database, to show the real component in help pages and in the dev component catalogue (`/storybook`)."

  alias Bonfire.UI.Boundaries.YesMaybeFalseLive

  @doc "The function that renders the component."
  def function, do: &YesMaybeFalseLive.render/1

  @doc "The examples, each with an `id`, a `description` for developers, and the component's `attributes`."
  def examples do
    [
      %{
        id: :can,
        description: "Guests can quote",
        attributes: %{role: "guest", verb: "quote", value: :can}
      },
      %{
        id: :undefined,
        description: "Not defined, so another rule decides",
        attributes: %{role: "guest", verb: "quote", value: nil}
      },
      %{
        id: :cannot,
        description: "Guests cannot quote",
        attributes: %{role: "guest", verb: "quote", value: :cannot}
      },
      %{
        id: :read_only,
        description: "Set by the preset boundary, so it cannot be changed here",
        attributes: %{role: "guest", verb: "quote", value: :can, read_only: true}
      }
    ]
  end

  @doc "Applies a click on the toggle to an example's `attributes`, so a live example (see `Bonfire.UI.Common.LiveExampleLive`) changes as the real screen does, without saving anything."
  def handle_event("edit_verb_value", %{"status" => status}, attributes) do
    Map.put(attributes, :value, status_value(status))
  end

  def handle_event(_event, _params, attributes), do: attributes

  # the toggle sends 1 for can, 0 for cannot, and "" for not defined
  defp status_value("1"), do: :can
  defp status_value("0"), do: :cannot
  defp status_value(_), do: nil
end
