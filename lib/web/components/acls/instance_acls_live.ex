defmodule Bonfire.UI.Boundaries.InstanceAclsLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop section, :any, default: nil

  Settings.declare_instance_tab(:acls, access: [edit: :grant])
end
