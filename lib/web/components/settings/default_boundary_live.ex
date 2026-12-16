defmodule Bonfire.UI.Boundaries.DefaultBoundaryLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop scope, :any, default: nil

  Bonfire.Common.Settings.declare_settings_category(:privacy_default_boundary,
    name: l("Default boundary"),
    parent: :boundaries_section,
    link: "/settings/user/bonfire_ui_boundaries",
    scopes: [:user],
    order: 6
  )

  Bonfire.Common.Settings.declare_settings_category(:privacy_instance_default_boundary,
    name: l("Default boundary"),
    parent: :boundaries_section,
    link: "/settings/instance/bonfire_ui_boundaries",
    scopes: [:instance],
    order: 6
  )

  declare_settings_component(l("Default boundary"),
    icon: "fluent:people-team-16-filled",
    description: l("Specify your default boundary when publishing a new activity")
  )
end
