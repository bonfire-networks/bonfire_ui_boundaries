defmodule Bonfire.UI.Boundaries.SetBoundariesLive do
  use Bonfire.UI.Common.Web, :stateful_component
  use Bonfire.Common.Utils

  # declare_module_optional(l("Custom boundaries in composer"),
  #   description:
  #     l(
  #       "Enable selecting custom roles for specific circles or users in the composer when drafting a post. "
  #     )
  # )

  # prop create_object_type, :any, default: nil
  prop to_boundaries, :any, default: nil
  prop to_circles, :list, default: []
  prop exclude_circles, :list, default: []
  prop verb_permissions, :map, default: %{}
  prop parent_id, :string, default: nil
  prop setting_boundaries, :atom, default: nil
  prop show_general_boundary, :boolean, default: false
  prop read_only, :boolean, default: false
  prop selected_users, :list, default: []
  prop my_circles, :list, default: nil

  # Verb filtering options (computed by parent)
  prop available_verbs, :list, default: []
  prop preset_boundary, :any, default: nil

  # prop showing_within, :atom, default: nil

  prop open_boundaries, :boolean, default: false
  # prop hide_breakdown, :boolean, default: false
  # prop click_override, :boolean, default: false
  prop is_caretaker, :boolean, default: true

  @presets ["public", "local", "mentions", "custom"]
  def presets, do: @presets

  @doc """
  Get the value for a specific verb-circle combination from verb_permissions.
  This is called on-demand from the template.
  """
  def get_verb_value_for_display(verb_permissions, verb_slug, circle_id) do
    ed(verb_permissions, to_string(verb_slug), circle_id, nil)
  end

  def reject_presets(to_boundaries)
      when is_list(to_boundaries) and to_boundaries != [] and to_boundaries != [nil],
      do: Keyword.drop(to_boundaries, presets())

  def reject_presets(_), do: []

  def boundaries_to_preset(to_boundaries) do
    List.wrap(to_boundaries)
    |> Enum.filter(fn
      {x, _} when x in @presets -> true
      x when x in @presets -> true
      _ -> false
    end)
    |> List.first()
  end

  def boundaries_to_preset_name(to_boundaries) do
    List.wrap(to_boundaries)
    |> Enum.map(fn
      {x, _} when x in @presets -> x
      x when x in @presets -> x
      _ -> nil
    end)
    |> Enum.reject(&is_nil/1)
    |> List.first()
  end

  # def set_clean_boundaries(to_boundaries, "custom", _name) do
  #   Keyword.drop(to_boundaries, ["public", "local", "mentions"])
  # end

  def get_preset_circles_info({preset_key, _name}), do: get_preset_circles_info(preset_key)

  def get_preset_circles_info(boundary_preset) when is_binary(boundary_preset) do
    # Get ACL names for this preset
    acl_names = Bonfire.Boundaries.Presets.acls_from_preset_boundary_names(boundary_preset)

    # Get grants for each ACL from configuration and return as tuples for BoundaryItemsLive
    acl_names
    |> Enum.flat_map(fn acl_name ->
      case Bonfire.Boundaries.Grants.get(acl_name) do
        grants when is_map(grants) ->
          Enum.map(grants, fn {circle_slug, role_or_verbs} ->
            circle = Bonfire.Boundaries.Circles.get_built_in(circle_slug)
            role = if(is_atom(role_or_verbs), do: role_or_verbs, else: :custom)

            # Return tuple format expected by BoundaryItemsLive
            {circle, role}
          end)

        _ ->
          []
      end
    end)
    |> Enum.reject(fn {circle, _role} -> is_nil(circle) end)
  end

  def get_preset_circles_info(_), do: []

  def get_preset_verb_permissions(boundary_preset, verb)
      when is_binary(boundary_preset) and is_atom(verb) do
    # Get ACL names for this preset
    acl_names = Bonfire.Boundaries.Presets.acls_from_preset_boundary_names(boundary_preset)

    # Get grants for each ACL and extract verb permissions
    acl_names
    |> Enum.flat_map(fn acl_name ->
      case Bonfire.Boundaries.Grants.get(acl_name) do
        grants when is_map(grants) ->
          Enum.map(grants, fn {circle_slug, role_or_verbs} ->
            circle = Bonfire.Boundaries.Circles.get_built_in(circle_slug)

            # Convert role to verbs or use verbs directly
            verbs =
              if is_atom(role_or_verbs) do
                # Get verbs for role
                case Bonfire.Boundaries.Roles.verbs_for_role(role_or_verbs, %{}) do
                  {:ok, can_verbs, cannot_verbs} ->
                    {can_verbs, cannot_verbs}

                  _ ->
                    {[], []}
                end
              else
                # Direct verbs
                {List.wrap(role_or_verbs), []}
              end

            # Check if the specific verb is in can/cannot lists
            {can_verbs, cannot_verbs} = verbs
            verb_atom = maybe_to_atom(verb)

            value =
              cond do
                verb_atom in can_verbs -> :can
                verb_atom in cannot_verbs -> :cannot
                true -> nil
              end

            {id(circle), value}
          end)
          |> Enum.reject(fn {circle_id, _} -> is_nil(circle_id) end)

        _ ->
          []
      end
    end)
    # A circle usually appears in SEVERAL of a preset's ACLs, each answering about a different verb, so the pairs are merged rather than collected: `:cannot` anywhere is authoritative, then any `:can`, and `nil` only when no ACL mentioned the verb. `Map.new/1` keeps whichever pair came last, so a preset carrying a narrow ACL alongside a broad one (`local` → `locals_may_reply` + `everyone_may_request`) would report the broad grant as absent.
    |> Enum.reduce(%{}, fn {circle_id, value}, acc ->
      Map.update(acc, circle_id, value, &merge_verb_permission(&1, value))
    end)
  end

  def get_preset_verb_permissions(_, _), do: %{}

  defp merge_verb_permission(:cannot, _), do: :cannot
  defp merge_verb_permission(_, :cannot), do: :cannot
  defp merge_verb_permission(:can, _), do: :can
  defp merge_verb_permission(_, :can), do: :can
  defp merge_verb_permission(existing, _), do: existing

  # TODO: unused, nothing in the module or its template parses a verbs param
  # Helper function to parse verbs into a list of atoms consistently
  # defp parse_verbs(verbs) do
  #   case verbs do
  #     verbs_string when is_binary(verbs_string) ->
  #       verbs_string |> String.split(",") |> Enum.map(&maybe_to_atom/1)
  #
  #     verb_list when is_list(verb_list) ->
  #       Enum.map(verb_list, &maybe_to_atom/1)
  #
  #     single_verb ->
  #       [maybe_to_atom(single_verb)]
  #   end
  # end

  def set_clean_boundaries(to_boundaries, acl_id, name)
      when acl_id in @presets do
    reject_presets(to_boundaries) ++
      [{acl_id, name}]
  end

  def set_clean_boundaries(to_boundaries, acl_id, name) do
    to_boundaries ++ [{acl_id, name}]
  end

  def list_my_circles(scope) do
    Bonfire.Boundaries.Circles.list_my_for_sidebar(scope,
      exclude_block_stereotypes: true
    )
  end

  def circles_for_multiselect(context, circle_field \\ :to_circles)

  def circles_for_multiselect(context, circle_field) do
    case current_user_or_id(context) do
      nil ->
        []

      current_user ->
        (e(context, :my_circles, nil) ||
           (warn("my_circles should be preloaded at top level") && list_my_circles(current_user)))
        |> results_for_multiselect(circle_field)
    end
  end

  def selected_users_for_tags(my_circles) do
    # Filter out only users (not circles) and format them for LiveSelect tags
    my_circles
    |> Enum.filter(fn item -> e(item, :user_type, nil) == "permission_entry" end)
    |> Enum.map(fn user ->
      name = e(user, :name, "Unnamed User")
      username = e(user, :character, :username, nil)
      display_name = if username, do: "#{name} (@#{username})", else: name

      # Return just a simple tuple with display name and user ID
      # LiveSelect doesn't need the full user object for tags display
      {display_name, e(user, :id)}
    end)
  end

  def results_for_multiselect(results, circle_field \\ :to_circles) do
    results
    |> Enum.map(fn
      %Bonfire.Data.AccessControl.Acl{} = acl ->
        name = e(acl, :named, :name, nil) || e(acl, :stereotyped, :named, :name, nil)

        {name,
         %{
           id: e(acl, :id, nil),
           field: :to_boundaries,
           name: name,
           type: "acl"
         }}

      %Bonfire.Data.AccessControl.Circle{} = circle ->
        name = e(circle, :named, :name, nil) || e(circle, :stereotyped, :named, :name, nil)

        {name,
         %{
           id: e(circle, :id, nil),
           field: circle_field,
           name: name,
           type: "circle"
         }}

      user ->
        name = e(user, :profile, :name, nil)
        username = e(user, :character, :username, nil)

        if is_nil(name) and is_nil(username) do
          nil
        else
          {"#{name || ""} - #{username || ""}",
           %{
             id: e(user, :id, nil),
             field: circle_field,
             icon: Media.avatar_url(user),
             name: name,
             username: username,
             type: "user"
           }}
        end
    end)
    |> Enum.reject(&is_nil/1)

    # Reduce the results to show in dropdown for clarity to 4 items
    # |> Enum.take(4)
  end

  @doc """
  Partition a list of items into two lists of {item, value} tuples:
  - items where get_verb_value_for_display/3 returns a non-nil value for the given verb
  - items where it returns nil

  ## Examples

      iex> maybe_partition_nil_permission_items(false,
      ...>   [%{id: 1}, %{id: 2}],
      ...>   %{"read" => %{1 => :can}},
      ...>   "read"
      ...> )
      { [ {%{id: 1}, :can} ], [ {%{id: 2}, nil} ] }

  """
  def maybe_partition_nil_permission_items(
        _setting_boundaries,
        items,
        verb_permissions,
        verb_slug
      ) do
    # if setting_boundaries == :create_object do
    #   # don't partition
    #   {[],
    #    Enum.map(items, fn %{id: id} = item ->
    #      {item, get_verb_value_for_display(verb_permissions, verb_slug, id)}
    #    end)}
    # else
    # Always partition since we use them in any case for giving more info
    Enum.reduce(items, {[], []}, fn %{id: id} = item, {with_value, without_value} ->
      value = get_verb_value_for_display(verb_permissions, verb_slug, id)

      if not is_nil(value) do
        {[{item, value} | with_value], without_value}
      else
        {with_value, [{item, nil} | without_value]}
      end
    end)

    # |> then(fn {with_value, without_value} ->
    #   {Enum.reverse(with_value), Enum.reverse(without_value)}
    # end)
    # end
  end
end
