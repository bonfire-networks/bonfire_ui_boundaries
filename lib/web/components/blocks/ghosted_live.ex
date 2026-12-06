defmodule Bonfire.UI.Boundaries.GhostedLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Settings.declare_instance_tab(:ghosted, access: [edit: :block, read: :mediate])
end
