defmodule Bonfire.Boundaries.LiveHandler do
  use Bonfire.UI.Common.Web, :live_handler
  use Untangle
  # import Bonfire.Boundaries.Integration
  alias Bonfire.Boundaries.Acls
  alias Bonfire.Boundaries.Roles
  # alias Bonfire.Boundaries.Grants

  def handle_event(
        "multi_select",
        %{data: %{"id" => id, "username" => username}} = _params,
        socket
      )
      when not is_nil(id) and not is_nil(username) do
    {:noreply, preview(socket, id, username)}
  end

  def handle_event("set_default_boundary", %{"id" => id, "scope" => scope} = _params, socket) do
    # Persist to the same path that `Bonfire.Boundaries.Presets.default_boundaries/1`
    # and the settings UI both read from — otherwise the click saves a value
    # that nothing else looks at.
    Bonfire.Common.Settings.LiveHandler.handle_event(
      "set",
      %{"bonfire_boundaries" => %{"default_boundary_preset" => id}, "scope" => scope},
      socket
    )
  end

  def handle_event("blocks", %{"id" => id} = attrs, socket)
      when is_binary(id) do
    info(attrs)
    current_user = current_user_required!(socket)
    opts = [current_user: current_user]

    can_instance_wide = Bonfire.Boundaries.can?(assigns(socket)[:__context__], :block, :instance)

    with {:ok, a} <-
           if(attrs["silence"],
             do: Bonfire.Boundaries.Blocks.block(id, :silence, opts),
             else: {:ok, nil}
           ),
         {:ok, b} <-
           if(attrs["ghost"],
             do: Bonfire.Boundaries.Blocks.block(id, :ghost, opts),
             else: {:ok, nil}
           ),
         {:ok, c} <-
           if(can_instance_wide && attrs["instance_wide"]["silence"],
             do:
               Bonfire.Boundaries.Blocks.block(id, :silence,
                 current_user: current_user,
                 scope: :instance_wide
               ),
             else: {:ok, nil}
           ),
         {:ok, d} <-
           if(can_instance_wide && attrs["instance_wide"]["ghost"],
             do:
               Bonfire.Boundaries.Blocks.block(id, :ghost,
                 current_user: current_user,
                 scope: :instance_wide
               ),
             else: {:ok, nil}
           ) do
      Bonfire.UI.Common.OpenModalLive.close()

      {:noreply, assign_flash(socket, :info, Enum.join(filter_empty([a, b, c, d], []), "\n"))}
    end
  end

  def handle_event("block", %{"id" => id, "scope" => scope} = attrs, socket)
      when is_binary(id) do
    # current_user = current_user_required!(socket)

    can_instance_wide = Bonfire.Boundaries.can?(assigns(socket)[:__context__], :block, :instance)

    with {:ok, status} <-
           (if can_instance_wide do
              Bonfire.Boundaries.Blocks.block(
                id,
                maybe_to_atom(attrs["block_type"]),
                # an instance-wide one names the admin who made it, for its record
                case maybe_to_atom(scope) do
                  scope when scope in [:instance_wide, :instance] ->
                    [current_user: current_user(assigns(socket)), scope: :instance_wide]

                  _other ->
                    socket
                end
              )
            else
              debug("not admin, fallback to user-level block")

              Bonfire.Boundaries.Blocks.block(
                id,
                maybe_to_atom(attrs["block_type"]),
                socket
              )
            end) do
      Bonfire.UI.Common.OpenModalLive.close()

      {:noreply, assign_flash(socket, :info, status)}
    end
  end

  def handle_event("block", %{"id" => id} = attrs, socket) when is_binary(id) do
    with {:ok, status} <-
           Bonfire.Boundaries.Blocks.block(
             id,
             maybe_to_atom(attrs["block_type"]),
             socket
           ) do
      Bonfire.UI.Common.OpenModalLive.close()

      {:noreply, assign_flash(socket, :info, status)}
    end
  end

  def handle_event("unblock", %{"id" => id, "scope" => scope} = attrs, socket)
      when is_binary(id) do
    unblock(id, maybe_to_atom(attrs["block_type"]), scope, socket)
  end

  def handle_event("unblock", %{"id" => id} = attrs, socket)
      when is_binary(id) do
    unblock(id, maybe_to_atom(attrs["block_type"]), assigns(socket)[:scope], socket)
  end

  def handle_event("acl_create", %{"name" => name} = attrs, socket) do
    acl_create(Map.merge(attrs, %{named: %{name: name}}), socket)
  end

  def handle_event("acl_create", attrs, socket) do
    acl_create(attrs, socket)
  end

  def handle_event("acl_validate", _attrs, socket) do
    {:noreply, socket}
  end

  def handle_event("open_boundaries", _params, socket) do
    debug("open_boundaries")
    {:noreply, assign(socket, :open_boundaries, true)}
  end

  def handle_event("close_boundaries", _params, socket) do
    debug("close_boundaries")
    {:noreply, assign(socket, :open_boundaries, false)}
  end

  def handle_event("replace_boundary", %{"id" => acl_id} = params, socket) do
    debug(acl_id, "replace_boundary")

    new_to_boundaries = [{acl_id, e(params, "name", acl_id)}]

    # Reset circles when changing boundaries (they'll be rebuilt from the new boundary if needed)
    reset_circles = []

    maybe_send_update(
      Bonfire.UI.Boundaries.CustomizeBoundaryLive,
      "customize_boundary_live",
      to_boundaries: new_to_boundaries
    )

    # Also send the update to SmartInputContainerLive for form submission
    maybe_send_update(
      Bonfire.UI.Common.SmartInputContainerLive,
      :smart_input,
      %{
        to_boundaries: new_to_boundaries,
        to_circles: reset_circles,
        exclude_circles: reset_circles
      }
    )

    # Sync the host LiveView's copies too (eg. sticky PersistentLive, whose template
    # re-passes these as props on re-render — a stale copy would undo this selection)
    send_self_global(
      to_boundaries: new_to_boundaries,
      to_circles: reset_circles,
      exclude_circles: reset_circles
    )

    {:noreply,
     socket
     |> assign(:to_boundaries, new_to_boundaries)
     |> assign(:to_circles, reset_circles)
     |> assign(:exclude_circles, reset_circles)}
  end

  def handle_event("select_boundary", %{"id" => acl_id} = params, socket) do
    debug(acl_id, "select_boundary")

    new_to_boundaries =
      Bonfire.UI.Boundaries.SetBoundariesLive.set_clean_boundaries(
        e(assigns(socket), :to_boundaries, []),
        acl_id,
        e(params, "name", acl_id)
      )

    # Reset circles when changing boundaries (they'll be rebuilt from the new boundary if needed)
    reset_circles = []

    # Send the update to SmartInputContainerLive for form submission
    maybe_send_update(
      Bonfire.UI.Common.SmartInputContainerLive,
      :smart_input,
      %{
        to_boundaries: new_to_boundaries,
        to_circles: reset_circles,
        exclude_circles: reset_circles
      }
    )

    # Keep the host LiveView's copies in sync too (see `replace_boundary`)
    send_self_global(
      to_boundaries: new_to_boundaries,
      to_circles: reset_circles,
      exclude_circles: reset_circles
    )

    {:noreply,
     socket
     |> assign(:to_boundaries, new_to_boundaries)
     |> assign(:to_circles, reset_circles)
     |> assign(:exclude_circles, reset_circles)}
  end

  def handle_event("remove_boundary", %{"id" => id} = _params, socket) do
    debug(id, "remove_boundary")

    {:noreply,
     assign(
       socket,
       :to_boundaries,
       e(assigns(socket), :to_boundaries, [])
       |> Keyword.drop([id])
     )}
  end

  # def handle_event("input", %{"circles" => selected_circles} = _attrs, socket) when is_list(selected_circles) and length(selected_circles)>0 do
  #   previous_circles = e(assigns(socket), :to_circles, []) #|> Enum.uniq()
  #   new_circles = set_circles(selected_circles, previous_circles)

  #   {:noreply,
  #       socket
  #       |> assign_global(
  #         to_circles: new_circles
  #       )
  #   }
  # end

  # def handle_event("input", _attrs, socket) do # no circle
  #   {:noreply,
  #     socket
  #       |> assign_global(
  #         to_circles: []
  #       )
  #   }
  # end

  def handle_event(action, %{"id" => selected} = _attrs, socket)
      when action in ["select", "select_circle"] and is_binary(selected) do
    {:noreply,
     Bonfire.Boundaries.Circles.LiveHandler.set_circles_tuples(:to_circles, [selected], socket)}

    #
    #  assign(socket,
    #    to_circles: set_circles([selected], e(assigns(socket), :to_circles, []), true)
    #  )
  end

  def handle_event(
        "multi_select",
        %{data: data, text: _text},
        socket
      ) do
    # debug(data, text)

    field =
      maybe_to_atom(e(data, "field", :to_boundaries))
      |> debug("field")

    appended_data =
      case field do
        :to_boundaries ->
          # [{"public", l("Public")}]
          []
          |> (e(assigns(socket), field, ...) ++
                [{id(data), data}])

        :to_circles ->
          e(assigns(socket), field, []) ++
            [{data, nil}]

        :exclude_circles ->
          e(assigns(socket), field, []) ++
            [{data, nil}]

        _ ->
          e(assigns(socket), field, []) ++
            [{data, id(data)}]
      end
      |> debug("list")
      |> Enum.uniq()
      |> debug("uniq")

    maybe_send_update(
      Bonfire.UI.Boundaries.CustomizeBoundaryLive,
      "customize_boundary_live",
      %{field => appended_data}
    )

    {:noreply,
     socket
     |> assign(
       field,
       appended_data
     )
     |> assign_global(
       _already_live_selected_:
         Enum.uniq(e(assigns(socket), :__context, :_already_live_selected_, []) ++ [field])
     )}
  end

  def handle_event(
        "select",
        %{"to_circles" => to_circles, "exclude_circles" => exclude_circles} = _params,
        socket
      ) do
    updated_socket =
      socket
      |> Bonfire.Boundaries.Circles.LiveHandler.set_circles_tuples(:to_circles, to_circles, ...)
      |> Bonfire.Boundaries.Circles.LiveHandler.set_circles_tuples(
        :exclude_circles,
        exclude_circles,
        ...
      )

    # Sync the updated data with SmartInputContainerLive for form submission
    maybe_send_update(
      Bonfire.UI.Common.SmartInputContainerLive,
      :smart_input,
      %{
        to_circles: e(assigns(updated_socket), :to_circles, []),
        exclude_circles: e(assigns(updated_socket), :exclude_circles, [])
      }
    )

    # Keep the host LiveView's copies in sync too (see `replace_boundary`)
    send_self_global(
      to_circles: e(assigns(updated_socket), :to_circles, []),
      exclude_circles: e(assigns(updated_socket), :exclude_circles, [])
    )

    {:noreply, updated_socket}
  end

  def handle_event("multi_select", _params, socket) do
    {:noreply, socket}
  end

  def handle_event("select", %{"to_circles" => circles} = _params, socket) do
    updated_socket =
      socket
      |> Bonfire.Boundaries.Circles.LiveHandler.set_circles_tuples(:to_circles, circles, ...)

    # Sync the updated to_circles with SmartInputContainerLive for form submission
    maybe_send_update(
      Bonfire.UI.Common.SmartInputContainerLive,
      :smart_input,
      %{
        to_circles: e(assigns(updated_socket), :to_circles, []),
        exclude_circles: e(assigns(updated_socket), :exclude_circles, [])
      }
    )

    # Keep the host LiveView's copies in sync too (see `replace_boundary`)
    send_self_global(
      to_circles: e(assigns(updated_socket), :to_circles, []),
      exclude_circles: e(assigns(updated_socket), :exclude_circles, [])
    )

    {:noreply, updated_socket}
  end

  def handle_event("select", %{"exclude_circles" => circles} = _params, socket) do
    updated_socket =
      socket
      |> Bonfire.Boundaries.Circles.LiveHandler.set_circles_tuples(:exclude_circles, circles, ...)

    # Sync the updated exclude_circles with SmartInputContainerLive for form submission
    maybe_send_update(
      Bonfire.UI.Common.SmartInputContainerLive,
      :smart_input,
      %{
        to_circles: e(assigns(updated_socket), :to_circles, []),
        exclude_circles: e(assigns(updated_socket), :exclude_circles, [])
      }
    )

    # Keep the host LiveView's copies in sync too (see `replace_boundary`)
    send_self_global(
      to_circles: e(assigns(updated_socket), :to_circles, []),
      exclude_circles: e(assigns(updated_socket), :exclude_circles, [])
    )

    {:noreply, updated_socket}
  end

  def handle_event("select", _params, socket) do
    {:noreply, socket}
  end

  def handle_event(action, %{"id" => deselected} = attrs, socket)
      when action in ["deselect", "remove_circle"] and is_binary(deselected) do
    field = e(attrs, "field", nil) |> Types.maybe_to_atom() || :to_circles

    updated_circles =
      Bonfire.Boundaries.Circles.LiveHandler.remove_from_circle_tuples(
        [deselected],
        e(assigns(socket), field, [])
      )

    maybe_send_update(
      Bonfire.UI.Boundaries.CustomizeBoundaryLive,
      "customize_boundary_live",
      %{field => updated_circles}
    )

    # Sync the removal with SmartInputContainerLive for form submission
    maybe_send_update(
      Bonfire.UI.Common.SmartInputContainerLive,
      :smart_input,
      %{field => updated_circles}
    )

    {:noreply, assign(socket, field, updated_circles)}
  end

  # TODO
  # def handle_event("circle_soft_delete", _, socket) do
  #   id = uid!(e(assigns(socket), :circle, nil))

  #   with {:ok, _circle} <-
  #          Circles.soft_delete(id, current_user_required!(socket)) |> debug() do
  #     {:noreply,
  #      socket
  #      |> assign_flash(:info, l("Archived"))
  #      |> redirect_to("/boundaries/circles")}
  #   end
  # end

  def handle_event("edit_acl", attrs, socket) do
    debug(attrs)

    with {:ok, acl} <-
           Acls.edit(e(assigns(socket), :acl, nil), current_user_required!(socket), attrs) do
      send_self(page_title: e(acl, :named, :name, nil))

      {:noreply,
       socket
       |> assign_flash(:info, l("Edited!"))
       |> assign(show: false)
       |> assign(acl: acl)}
    else
      other ->
        error(other)

        {:noreply, assign_flash(socket, :error, l("Could not edit boundary"))}
    end
  end

  def handle_event("acl_soft_delete", _, socket) do
    id = uid!(e(assigns(socket), :acl, nil))

    with {:ok, _} <-
           Acls.soft_delete(id, current_user_required!(socket)) |> debug() do
      {:noreply,
       socket
       |> assign_flash(:info, l("Archived"))
       |> redirect_to("/settings/boundaries/acls")}
    end
  end

  def handle_event("acl_delete", _, socket) do
    id = uid!(e(assigns(socket), :acl, nil))

    with {:ok, _} <-
           Acls.delete(id, current_user_required!(socket)) |> debug() do
      {:noreply,
       socket
       |> assign_flash(:info, l("Deleted"))
       |> redirect_to("/settings/boundaries/acls")}
    end
  end

  def handle_event("role_create", %{"name" => _name} = attrs, socket) do
    current_user = current_user_required!(socket)

    scope =
      case e(assigns(socket), :scope, nil) do
        nil -> nil
        scope -> scope
      end

    debug(scope, "scope")

    with {:ok, _} <-
           Roles.create(
             input_to_atoms(attrs),
             scope: scope,
             current_user: current_user
           ) do
      # Bonfire.UI.Common.OpenModalLive.close()

      {:noreply,
       socket
       |> assign_flash(:info, "Role created!")
       # TODO: assign the changed roles instead of reloading the page
       |> redirect_to(current_url(socket), reload: true)}
    end
  end

  def handle_event("role_edit_details", attrs, socket) do
    current_user = current_user_required!(socket)

    scope =
      case e(assigns(socket), :scope, nil) do
        nil -> nil
        scope -> scope
      end

    # Convert old_name to atom (for matching existing role key) or keep as string for user roles
    old_name =
      e(attrs, "old_name", nil) |> Bonfire.Common.Text.maybe_to_snake() |> Types.maybe_to_atom()

    # Keep new_name as snake_case string (safer for user-defined role names)
    new_name = e(attrs, "new_name", nil) |> Bonfire.Common.Text.maybe_to_snake()

    try do
      with {:ok, _} <-
             Roles.edit_details(
               old_name,
               new_name,
               e(attrs, "usage", nil),
               scope: scope,
               current_user: current_user
             ) do
        Bonfire.UI.Common.OpenModalLive.close()

        {:noreply,
         socket
         |> assign_flash(:info, l("Role edited!"))
         # TODO: assign the changed roles instead of reloading the page
         |> redirect_to(current_url(socket), reload: true)}
      else
        error ->
          error(error, l("Could not edit role"))

          {:noreply,
           socket
           |> assign_error(l("Could not edit role. Please check the role name and try again."))}
      end
    rescue
      e ->
        error(e, l("Could not edit role"))

        {:noreply,
         socket
         |> assign_error(l("Could not edit role due to a configuration issue."))}
    end
  end

  def handle_event("role_delete", attrs, socket) do
    current_user = current_user_required!(socket)

    scope =
      case e(assigns(socket), :scope, nil) do
        nil -> nil
        scope -> scope
      end

    # Convert name to atom (for matching existing role key) or keep as string for user roles
    name = e(attrs, "name", nil) |> Bonfire.Common.Text.maybe_to_snake() |> Types.maybe_to_atom()

    try do
      with {:ok, _} <-
             Roles.delete(
               name,
               scope: scope,
               current_user: current_user
             ) do
        Bonfire.UI.Common.OpenModalLive.close()

        {:noreply,
         socket
         |> assign_flash(:info, l("Role deleted."))
         # TODO: assign the changed roles instead of reloading the page
         |> redirect_to(current_url(socket), reload: true)}
      else
        error ->
          error(error, l("Could not delete role"))

          {:noreply,
           socket
           |> assign_error(l("Could not delete role."))}
      end
    rescue
      e ->
        error(e, l("Could not delete role"))

        {:noreply,
         socket
         |> assign_error(l("Could not delete role due to a configuration issue."))}
    end
  end

  def handle_event(
        "custom_from_preset_template",
        %{"boundary" => boundary, "name" => name} = _params,
        socket
      ) do
    {to_circles, exclude_circles} =
      Acls.grant_tuples_from_preset(current_user_required!(socket), boundary)
      |> Roles.split_tuples_can_cannot()
      |> debug("custom_from_preset_template")

    {:noreply,
     socket
     |> assign(
       to_circles: to_circles,
       exclude_circles: exclude_circles,
       to_boundaries: [{"custom", "#{name}*"}]
     )}
  end

  def handle_event(
        "remove_object_acl",
        %{"object_id" => object, "acl_id" => acl} = _params,
        socket
      ) do
    with {1, nil} <-
           Bonfire.Boundaries.Controlleds.remove_acls(
             object,
             acl,
             current_user: current_user_required!(socket)
           )
           |> debug("removed?") do
      Bonfire.UI.Common.OpenModalLive.close()

      {
        :noreply,
        socket
        |> assign_flash(:info, l("Boundary removed!"))
        #  |> assign(
        #  )
      }
    else
      {:error, :not_permitted} = refused ->
        refused

      e ->
        error(e)
    end
  end

  def handle_event("add_object_acl", %{"id" => acl, "object_id" => object}, socket) do
    with {:ok, _} <-
           Bonfire.Boundaries.Controlleds.add_acls(
             object,
             acl,
             current_user: current_user_required!(socket)
           ) do
      Bonfire.UI.Common.OpenModalLive.close()

      {
        :noreply,
        socket
        |> assign_flash(:info, l("Boundary added!"))
        #  |> assign(
        #  )
      }
    else
      {:error, :not_permitted} = refused ->
        refused

      e ->
        error(e)
    end
  end

  def preview(socket, id, username) do
    current_user = current_user(socket)

    boundaries =
      Enum.map(
        List.wrap(assigns(socket)[:boundary_preset] || assigns(socket)[:to_boundaries] || []),
        fn
          {slug, _} -> slug
          slug -> slug
        end
      )

    opts = [
      preview_for_id: id,
      boundary: e(boundaries, "mentions"),
      to_circles: e(assigns(socket), :to_circles, []),
      context_id: e(assigns(socket), :context_id, nil)
      # TODO: also calculate mentions from current draft text to take those into account in boundary calculation
      # mentions: [],
      # reply_to_id: e(assigns(socket), :reply_to_id, nil),
    ]

    with {:ok, verbs} <-
           Bonfire.Boundaries.Acls.preview(current_user, opts)
           |> debug("preview") do
      role_name =
        case Bonfire.Boundaries.Roles.preset_boundary_role_from_acl(verbs) do
          {_role_atom, role_name, _permissions} -> role_name
          _ -> nil
        end

      socket
      |> assign(
        role_name: role_name,
        preview_boundary_for_username: username,
        preview_boundary_for_id: id || :guests,
        preview_boundary_verbs: verbs
      )

      # |> push_event("change", "#smart_input")
    end
  end

  def unblock(id, block_type, scope, socket)
      when is_binary(id) do
    # current_user = current_user_required!(socket)

    can_instance_wide = Bonfire.Boundaries.can?(assigns(socket)[:__context__], :block, :instance)

    with {:ok, status} <-
           (if can_instance_wide do
              Bonfire.Boundaries.Blocks.unblock(
                id,
                block_type,
                case maybe_to_atom(scope) do
                  scope when scope in [:instance_wide, :instance] ->
                    [current_user: current_user(assigns(socket)), scope: :instance_wide]

                  _other ->
                    socket
                end
              )
            else
              debug("not admin, fallback to user-level block")

              Bonfire.Boundaries.Blocks.unblock(
                id,
                block_type,
                socket
              )
            end) do
      {:noreply, assign_flash(socket, :info, status)}
    end
  end

  def acl_create(attrs, socket) do
    current_user = current_user_required!(socket)
    scope = maybe_to_atom(e(attrs, :scope, nil)) || assigns(socket)[:scope]

    with {:ok, %{id: id} = acl} <-
           Acls.create(attrs,
             current_user: scope || current_user
           ) do
      # Bonfire.UI.Common.OpenModalLive.close()

      {:noreply,
       socket
       |> assign(
         acls: [acl] ++ e(assigns(socket), :acls, []),
         edit_acl_id: id,
         section: nil
       )
       |> assign_flash(:info, l("Boundary created!"))
       |> maybe_redirect_to(
         if(is_atom(scope) && not is_nil(scope),
           do: ~p"/settings/boundaries/scope/instance/acl/" <> id,
           else: ~p"/settings/boundaries/acl/" <> id
         ),
         attrs
       )}
    end
  end

  @doc """
  Loads the boundary of every listed object the viewer is shown, in one query (`Boundaries.boundaries_on_objects/2`), into each one's `object_boundary`, so a card can tell whether its body may be shown, its action buttons can ask `can?/3` in memory rather than optimistically, and its menu needs no query to open. Leaves alone any that already has one.

  Takes and returns `{assigns, socket}` pairs, as `maybe_check_boundaries/2` does.
  """
  def preload_boundaries(assigns_sockets, opts \\ []) do
    unloaded = fn assigns ->
      e(assigns, :object_boundary, nil) in [nil, :skip_boundary_preload]
    end

    object_ids =
      assigns_sockets
      |> Enum.filter(fn {assigns, _socket} -> unloaded.(assigns) end)
      |> Enum.map(fn {assigns, _socket} -> uid(the_object(assigns)) end)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    if object_ids == [] do
      assigns_sockets
    else
      {first_assigns, first_socket} = List.first(assigns_sockets)

      current_user =
        opts[:current_user] || current_user(first_assigns) || current_user(first_socket)

      # the objects whose type declares the membership dimension (`:object_types` in the config of the extension that owns the type) have it loaded with their boundary, in the same query
      membership_object_ids =
        assigns_sockets
        |> Enum.filter(fn {assigns, _socket} -> unloaded.(assigns) end)
        |> Enum.map(fn {assigns, _socket} -> the_object(assigns) end)
        |> Enum.filter(fn
          %{__struct__: type} ->
            :membership in Keyword.get(
              Bonfire.Boundaries.Presets.object_type_config(type),
              :dimensions,
              []
            )

          _ ->
            false
        end)
        |> Enum.map(&uid/1)
        |> Enum.reject(&is_nil/1)
        |> Enum.uniq()

      loaded =
        Boundaries.boundaries_on_objects(object_ids, current_user,
          membership_object_ids: membership_object_ids
        )

      Enum.map(assigns_sockets, fn {assigns, socket} ->
        case unloaded.(assigns) && Map.get(loaded, uid(the_object(assigns))) do
          %{} = boundary -> {Map.put(assigns, :object_boundary, boundary), socket}
          _ -> {assigns, socket}
        end
      end)
    end
  end

  # @decorate time()
  def maybe_check_boundaries(assigns_sockets, opts \\ []) do
    current_user =
      current_user(elem(List.first(assigns_sockets), 0)) ||
        current_user(elem(List.first(assigns_sockets), 1))

    # |> debug("current_user")

    default_verbs = e(opts, :verbs, [:read])

    # only check when explicitly asked, for the verbs each card asks for (`check_object_boundary` is `true`, meaning `default_verbs`, or a list of verbs), so cards asking for different verbs can share a batch
    ids_by_verbs =
      assigns_sockets
      |> Enum.flat_map(fn {assigns, _socket} ->
        case check_verbs(e(assigns, :check_object_boundary, nil), default_verbs) do
          nil -> []
          verbs -> [{verbs, Acls.acl_id(the_object(assigns))}]
        end
      end)
      |> Enum.reject(&is_nil(elem(&1, 1)))
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Map.new(fn {verbs, ids} -> {verbs, Enum.uniq(ids)} end)

    if ids_by_verbs != %{} do
      debug(ids_by_verbs, "ids to check, by verbs (check via #{opts[:caller_module]})")

      # one query per distinct list of verbs, so one in the usual case
      visible_by_verbs =
        Map.new(ids_by_verbs, fn {verbs, ids} ->
          {verbs,
           if(current_user,
             do:
               Bonfire.Boundaries.load_pointers(ids,
                 current_user: current_user,
                 verbs: verbs,
                 ids_only: true
               )
               |> Enums.ids(),
             else: []
           )}
        end)

      debug(visible_by_verbs, "my visible ids, by verbs")

      Enum.map(assigns_sockets, fn {assigns, socket} ->
        object_id = uid(the_object(assigns))

        # a card that asked for no check of its own follows the default verbs, so it's hidden along with a card for the same object, as before cards could ask for their own verbs
        verbs =
          check_verbs(e(assigns, :check_object_boundary, nil), default_verbs) || default_verbs

        {if object_id in Map.get(ids_by_verbs, verbs, []) and
              object_id not in Map.get(visible_by_verbs, verbs, []) do
           # not allowed
           assigns
           |> Map.put(
             :activity,
             nil
           )
           |> Map.put(
             :object,
             nil
           )
           |> Map.put(
             :object_boundary,
             :not_visible
           )
         else
           # allowed
           assigns
           |> Map.put(
             :boundary_can,
             true
           )
           # to avoid checking again
           |> Map.put(
             :check_object_boundary,
             false
           )
         end, socket}
      end)
    end || assigns_sockets
  end

  # the verbs a card's `check_object_boundary` asks for: `true` means the call's, a list its own, anything else no check
  defp check_verbs(true, default_verbs), do: default_verbs
  defp check_verbs([_ | _] = verbs, _default_verbs), do: verbs
  defp check_verbs(_, _default_verbs), do: nil

  # @decorate time()
  def update_many(assigns_sockets, opts \\ []) do
    {first_assigns, _socket} = List.first(assigns_sockets)

    update_many_async(
      assigns_sockets,
      update_many_opts(
        opts ++
          [
            id:
              e(first_assigns, :feed_name, nil) || e(first_assigns, :feed_id, nil) ||
                e(first_assigns, :thread_id, nil) || id(first_assigns)
          ]
      )
    )
  end

  def update_many_opts(opts \\ []) do
    opts ++
      [
        skip_if_set: :object_boundary,
        preload_status_key: :preloaded_async_boundaries,
        assigns_to_params_fn: &assigns_to_params/1,
        preload_fn: &do_preload_many/3
      ]
  end

  defp assigns_to_params(assigns) do
    object = the_object(assigns)

    %{
      component_id: assigns.id,
      object: object || e(assigns, :object_id, nil),
      object_id: e(assigns, :object_id, nil) || uid(object),
      previous_value: e(assigns, :object_boundary, nil)
    }
  end

  @decorate time()
  defp do_preload_many(list_of_components, list_of_ids, current_user) do
    my_states =
      if is_list(list_of_ids) and list_of_ids != [],
        do: Boundaries.boundaries_on_objects(list_of_ids, current_user),
        else: %{}

    debug(my_states, "boundaries_on_objects!")

    list_of_components
    |> Map.new(fn component ->
      {component.component_id,
       %{
         object_boundary:
           Map.get(my_states, component.object_id) || component.previous_value || false
       }}
    end)
  end

  def maybe_redirect_to(socket, _, %{"no_redirect" => r}) when r != "" do
    socket
  end

  def maybe_redirect_to(socket, path, _attrs) do
    redirect_to(
      socket,
      path
    )
  end

  def subject_name(subject) do
    e(subject, :named, :name, nil) ||
      e(subject, :stereotyped, :named, :name, nil) ||
      e(subject, :profile, :name, nil) || e(subject, :character, :username, nil) ||
      e(subject, :name, nil) || uid(subject)
  end

  def subject_icon(subject) do
    e(subject, :extra_info, :icon, nil) || e(subject, :stereotyped, :extra_info, :icon, nil) ||
      "ph:circle-duotone"
  end

  def scope_origin(assigns \\ nil, socket) do
    context = e(assigns, :__context__, nil) || assigns(socket)[:__context__]
    current_user = current_user_or_id(context)
    scope = e(assigns, :scope, nil) || e(assigns(socket), :scope, nil)

    if scope == :instance and
         Bonfire.Boundaries.can?(context, :assign, :instance),
       do: Bonfire.Boundaries.Scaffold.Instance.admin_circle(),
       else: current_user
  end

  def prepare_assigns({reply, socket}) do
    {reply, socket |> prepare_assigns()}
  end

  def prepare_assigns(socket) do
    current_user =
      current_user_or_id(socket)
      |> debug("uuu in prepare_assigns")

    cached_my_acls =
      e(assigns(socket), :my_acls, nil) || e(assigns(socket)[:__context__], :my_acls, nil)

    my_acls =
      if cached_my_acls do
        cached_my_acls
      else
        my_acls(id(current_user))
      end

    existing_to_boundaries =
      e(assigns(socket), :to_boundaries, nil) ||
        e(assigns(socket)[:__context__], :to_boundaries, nil)

    # |> debug("existing_to_boundaries from cache")

    to_boundaries =
      if filter_empty(existing_to_boundaries, nil) do
        existing_to_boundaries
      else
        Bonfire.Boundaries.Presets.boundaries_or_default(nil,
          current_user: current_user,
          my_acls: my_acls
        )
      end
      |> debug("final to_boundaries")

    # Only send to parent if values were freshly computed (not from cache)
    if !cached_my_acls or !filter_empty(existing_to_boundaries, nil) do
      send_self_global(socket, my_acls: my_acls, to_boundaries: to_boundaries)
    end

    socket
    |> assign_global(
      my_acls: my_acls,
      to_boundaries: to_boundaries
    )
    |> assign(
      my_acls: my_acls,
      to_boundaries: to_boundaries,
      boundary_preset: Bonfire.UI.Boundaries.SetBoundariesLive.boundaries_to_preset(to_boundaries)
    )
  end

  def my_acls(current_user_id, opts \\ nil) do
    Bonfire.Boundaries.Acls.list_my(
      current_user_id,
      opts || Bonfire.Boundaries.Acls.opts_for_list()
    )
    |> Enum.map(fn
      %Bonfire.Data.AccessControl.Acl{id: acl_id} = acl ->
        {acl_id, acl_meta(acl)}
    end)
    |> Enum.reject(fn
      {_, %{name: nil}} -> true
      _ -> false
    end)

    # |> debug("myacccl")
  end

  defp acl_meta(%{id: acl_id, stereotyped: %{stereotype_id: "1HANDP1CKEDZEPE0P1E1F0110W"}} = acl) do
    %{
      id: acl_id,
      field: :to_boundaries,
      description: e(acl, :stereotyped, :named, :name, nil),
      name: l("Follows"),
      icon: "ph:circle-duotone"
    }
  end

  defp acl_meta(%{id: acl_id} = acl) do
    %{
      id: acl_id,
      field: :to_boundaries,
      description: e(acl, :extra_info, :summary, nil),
      name: e(acl, :named, :name, nil) || e(acl, :stereotyped, :named, :name, nil)
    }
  end
end
