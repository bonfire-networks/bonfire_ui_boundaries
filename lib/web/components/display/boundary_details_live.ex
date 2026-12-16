defmodule Bonfire.UI.Boundaries.BoundaryDetailsLive do
  use Bonfire.UI.Common.Web, :stateless_component
  # TODO: make stateful?

  alias Bonfire.Boundaries.Acls
  alias Bonfire.Boundaries.Controlleds
  alias Bonfire.Boundaries.Roles

  # Tip: use `BoundaryIconLive` unless you don't want to preload boundaries, and instead a parent component is providing the `object_boundary` data
  prop object_id, :string, required: true
  prop object_boundary, :any, default: nil
  prop object_type, :any, default: nil
  prop boundary_preset, :any, default: nil
  prop is_caretaker, :any, default: nil
  prop has_full_control, :boolean, default: false

  prop scope, :any, default: nil
  prop phx_target, :any, default: nil

  prop to_circles, :list, default: []
  prop exclude_circles, :list, default: []

  prop preset_acls, :list, default: []
  prop custom_acls, :list, default: []

  prop show_general_boundary, :boolean, default: true

  def render(%{object_boundary: none} = assigns) when none in [nil, false] do
    assigns
    |> render_sface()
  end

  def render(assigns) do
    {role_atom, role_name, permissions} =
      case Roles.preset_boundary_role_from_acl(assigns[:object_boundary]) do
        {role_atom, role_name, permissions} -> {role_atom, role_name, permissions || []}
        _ -> {nil, nil, []}
      end
      |> debug("role")

    # not only with every verb: an author who turned replies off for everyone lacks `:reply` here, and must still be able to turn them on again
    is_caretaker =
      role_atom == :administer or
        may_configure?(assigns[:object_boundary], assigns[:__context__])

    assigns
    |> assign(
      role_name: role_name,
      is_caretaker: is_caretaker,
      has_full_control: role_atom == :administer,
      role_permissions: permissions
    )
    |> assign(
      for_view_edit(
        is_caretaker,
        assigns[:object_id],
        assigns[:object_type],
        assigns[:boundary_preset],
        assigns[:__context__]
      )
    )
    |> render_sface()
  end

  # read from the loaded verbs, as this renders once per activity
  defp may_configure?(%{object_id: _, verbs: verbs} = boundary, context) when is_list(verbs),
    do: Boundaries.can?(context, :configure, boundary) == true

  defp may_configure?(_, _), do: false

  defp for_view_edit(true, object_id, object_type, _boundary_preset, context)
       when is_binary(object_id) do
    # TODO: move logic to contexts

    # for caretaker
    # global_preset_acl_ids = Bonfire.Boundaries.Acls.preset_acl_ids()

    %{preset_acls: preset_acls, custom_acls: custom_acls} =
      list_object_boundaries_for_editing(object_id, current_user(context))

    to_boundaries =
      preset_acls
      #    |> Enum.reject(& id(&1) in global_preset_acl_ids)
      |> Enum.map(&{id(&1), e(&1, :named, :name, l("Unnamed preset boundary"))})
      |> debug("acls_to_boundaries")

    # TODO: use boundary summary instead so we get the computed boundary?
    # NOTE: custom_acls will be editable within AclLive, so only use preset_acls here
    {to_circles, exclude_circles} =
      Acls.acl_grants_to_tuples(current_user_required!(context), preset_acls)
      |> Roles.split_tuples_can_cannot()

    [
      # boundary_preset: e(List.first(to_boundaries), boundary_preset),
      boundary_preset: current_audience(object_id, object_type),
      #  TODO: this seems unused by SetBoundariesLive, do we need to compute to_circles instead?
      to_boundaries: to_boundaries,
      preset_acls: preset_acls,
      custom_acls: custom_acls,
      to_circles: to_circles,
      exclude_circles: exclude_circles
    ]
    |> debug("view boundaries")
  end

  defp for_view_edit(_, _, _, boundary_preset, _), do: [boundary_preset: boundary_preset]

  # looked up again rather than taken from the boundary loaded with the page, which is out of date once the audience is changed here: the editor decides from it what may be changed
  defp current_audience(object_id, object_type) do
    custom = {"custom", l("Custom")}
    preset = Controlleds.list_presets_on_objects([object_id])[object_id]

    Bonfire.Boundaries.Presets.preset_boundary_tuple_from_acl(
      %{object_id: object_id, preset: preset},
      object_type,
      custom_tuple: custom
    ) || custom
  end

  def list_object_boundaries_for_editing(object, _current_user) do
    # TODO: move logic to contexts

    # TODO: query only custom per-object ACL (stereotype 7HECVST0MAC1F0RAN0BJECTETC) instead?
    # TODO: check that we're the caretaker of an ACL (or it's a preset) to include it in preset_acls?
    object_acls = Boundaries.list_object_boundaries(object)
    # , exclude_ids: global_preset_acl_ids

    {preset_acls, custom_acls} =
      object_acls
      |> Enum.split_with(&e(&1, :named, nil))

    # # if there's no custom ACL yet, we create one
    # (replaced: this runs on every render of the Advanced modal, so it wrote on view, and two renders racing left a post with two custom ACLs. The editor  should instead create the post's custom ACL when a grant is first changed, see `AclLive` and `CustomizeBoundaryLive`)
    # custom_acls: e(custom_acls, nil) || init_object_custom_acl(object, current_user)
    %{
      preset_acls: preset_acls,
      custom_acls: custom_acls
    }
    |> debug()
  end

  # unused since the modal no longer creates a custom ACL on view
  # defp init_object_custom_acl(object_id, current_user) do
  #   case Acls.get_or_create_object_custom_acl(object_id, current_user) do
  #     {:ok, acl} ->
  #       [acl]
  #
  #     e ->
  #       error(e)
  #       []
  #   end
  # end
end
