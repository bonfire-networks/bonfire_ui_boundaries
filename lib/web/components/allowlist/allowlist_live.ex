defmodule Bonfire.UI.Boundaries.AllowlistLive do
  use Bonfire.UI.Common.Web, :stateful_component

  Bonfire.Common.Settings.declare_settings_category(:federation_allowlist,
    name: l("Federation allowlist"),
    parent: :federation,
    link: "/settings/instance/remote_allow_list",
    scopes: [:instance],
    order: 2,
    access: [edit: :block, read: :mediate],
    if: {Bonfire.UI.Me.SettingsNavConditions, :allowlist_only?}
  )

  Settings.declare_instance_tab(:remote_allow_list, access: [edit: :block, read: :mediate])

  prop selected_tab, :any
  prop name, :string, default: nil
  prop title, :string, default: nil
  prop description, :string, default: nil
  prop scope, :any, default: nil

  def update(assigns, socket) do
    context = assigns[:__context__] || assigns(socket)[:__context__]
    current_user = current_user(context)

    scope = e(assigns, :scope, nil)

    # editable by whoever the tab declares above may change it, as `Bonfire.Boundaries.Allowlist` checks on the write
    read_only =
      scope == :instance_wide and
        maybe_apply(Bonfire.UI.Me.InstanceSettings, :access, [context, :remote_allow_list],
          fallback_return: nil
        ) != :edit

    circle =
      case Bonfire.Boundaries.Allowlist.circle(
             if(scope == :instance_wide, do: :instance_wide, else: [current_user: current_user])
           ) do
        nil when not is_nil(current_user) and scope != :instance_wide ->
          case Bonfire.Boundaries.Circles.get_or_create_stereotype_circle(
                 current_user,
                 :allow_them
               ) do
            {:ok, c} -> c
            _ -> nil
          end

        c ->
          c
      end

    {:ok,
     socket
     |> assign(assigns)
     |> assign(
       scope: scope,
       read_only: read_only,
       circle: if(is_map(circle), do: circle),
       circle_id: id(circle),
       title: e(assigns, :title, nil),
       description: e(assigns, :description, nil)
     )}
  end
end
