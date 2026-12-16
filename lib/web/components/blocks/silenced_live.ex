defmodule Bonfire.UI.Boundaries.SilencedLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:privacy_silenced,
    name: l("Silenced"),
    parent: :privacy_safety,
    link: "/settings/boundaries/silenced",
    scopes: [:user],
    order: 5
  )

  Bonfire.Common.Settings.declare_settings_category(:privacy_instance_silenced,
    name: l("Silenced instance-wide"),
    parent: :privacy_safety,
    link: "/settings/instance/boundaries/silenced",
    scopes: [:instance],
    order: 5,
    access: [edit: :block, read: :mediate]
  )

  Settings.declare_instance_tab(:silenced, access: [edit: :block, read: :mediate])
end
