defmodule Bonfire.UI.Boundaries.InstanceCirclesLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Settings.declare_instance_tab(:circles, access: [edit: :assign])
end
