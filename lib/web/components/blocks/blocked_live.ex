defmodule Bonfire.UI.Boundaries.BlockedLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:privacy_blocked,
    name: l("Blocked"),
    parent: :privacy_safety,
    link: "/settings/boundaries/blocked",
    scopes: [:user],
    order: 3
  )

  Bonfire.Common.Settings.declare_settings_category(:privacy_instance_blocked,
    name: l("Blocked instance-wide"),
    parent: :privacy_safety,
    link: "/settings/instance/boundaries/blocked",
    scopes: [:instance],
    order: 3,
    access: [edit: :block, read: :mediate]
  )

  Settings.declare_instance_tab(:blocked, access: [edit: :block, read: :mediate])
end
