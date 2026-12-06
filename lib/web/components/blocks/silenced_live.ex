defmodule Bonfire.UI.Boundaries.SilencedLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Settings.declare_instance_tab(:silenced, access: [edit: :block, read: :mediate])
end
