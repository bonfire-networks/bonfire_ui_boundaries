defmodule Bonfire.UI.Boundaries.FakeCircleSettingsLive do
  @moduledoc """
  A section of a circle's settings that an extension could add through `Bonfire.UI.Boundaries.CircleSettingsModule`, for the tests of that extension point. It shows only on a circle named `"circle with a fake section"`, so other tests are not affected by it being installed.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  @behaviour Bonfire.UI.Boundaries.CircleSettingsModule

  @impl Bonfire.UI.Boundaries.CircleSettingsModule
  def circle_settings_component, do: __MODULE__

  prop circle, :any, default: nil

  def render(assigns) do
    ~F"""
    <div class="contents">
      <section
        :if={e(@circle, :named, :name, nil) == "circle with a fake section"}
        data-role="fake_circle_settings"
      >
        {l("A fake section")}
      </section>
    </div>
    """
  end
end
