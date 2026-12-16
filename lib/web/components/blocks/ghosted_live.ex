defmodule Bonfire.UI.Boundaries.GhostedLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:privacy_ghosted,
    name: l("Ghosted"),
    parent: :privacy_safety,
    link: "/settings/boundaries/ghosted",
    scopes: [:user],
    order: 4
  )

  Bonfire.Common.Settings.declare_settings_category(:privacy_instance_ghosted,
    name: l("Ghosted instance-wide"),
    parent: :privacy_safety,
    link: "/settings/instance/boundaries/ghosted",
    scopes: [:instance],
    order: 4,
    access: [edit: :block, read: :mediate]
  )

  Settings.declare_instance_tab(:ghosted, access: [edit: :block, read: :mediate])
end
