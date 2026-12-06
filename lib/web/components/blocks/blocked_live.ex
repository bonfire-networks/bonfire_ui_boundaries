defmodule Bonfire.UI.Boundaries.BlockedLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Settings.declare_instance_tab(:blocked, access: [edit: :block, read: :mediate])
end
