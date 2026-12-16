defmodule Bonfire.UI.Boundaries.InstanceAclsLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:privacy_instance_acls,
    name: l("Boundary presets"),
    parent: :boundaries_section,
    link: "/settings/instance/boundaries/acls",
    scopes: [:instance],
    order: 11,
    access: [edit: :grant]
  )

  prop section, :any, default: nil

  Settings.declare_instance_tab(:acls, access: [edit: :grant])
end
