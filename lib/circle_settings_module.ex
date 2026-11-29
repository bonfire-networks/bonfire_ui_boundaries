defmodule Bonfire.UI.Boundaries.CircleSettingsModule do
  @moduledoc """
  Lets an extension add a section to the settings of a circle (the "Manage" view of a circle, `Bonfire.UI.Boundaries.CirclesManagerLive`), such as "Offer paid membership".

  To add one, a stateful component declares `@behaviour Bonfire.UI.Boundaries.CircleSettingsModule` and defines `circle_settings_component/0`. The component gets the circle as its `circle` prop, and decides for itself whether it applies to that circle and to the viewer (and renders nothing when it does not). A component of an extension that is not installed, or is disabled, is not shown.

  Example:
  ```
  @behaviour Bonfire.UI.Boundaries.CircleSettingsModule
  def circle_settings_component, do: __MODULE__
  ```
  """
  @behaviour Bonfire.Common.ExtensionBehaviour

  @doc "Declares the stateful component to show in the settings of a circle."
  @callback circle_settings_component() :: module()

  @spec modules() :: [atom]
  def modules() do
    Bonfire.Common.ExtensionBehaviour.behaviour_modules(__MODULE__)
  end

  @doc "The components that the installed and enabled extensions add to the settings of a circle."
  @spec components() :: [module()]
  def components() do
    modules()
    |> Enum.filter(&Bonfire.Common.Extend.module_enabled?/1)
    |> Enum.map(& &1.circle_settings_component())
  end
end
