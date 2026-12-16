defmodule Bonfire.UI.Boundaries.InstanceCirclesLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:privacy_instance_circles,
    name: l("Instance circles"),
    parent: :boundaries_section,
    link: "/settings/instance/boundaries/circles",
    scopes: [:instance],
    order: 9,
    access: [edit: :assign]
  )

  Settings.declare_instance_tab(:circles, access: [edit: :assign])
end
