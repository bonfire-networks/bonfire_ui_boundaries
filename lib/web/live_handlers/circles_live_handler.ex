defmodule Bonfire.Boundaries.Circles.LiveHandler do
  use Bonfire.UI.Common.Web, :live_handler
  alias Bonfire.Boundaries.{Circles, Blocks}
  alias Bonfire.UI.Boundaries.WidgetCirclesLive
  alias Bonfire.UI.Common.OpenModalLive

  def handle_params(%{"after" => _cursor} = params, _uri, socket) do
    load_more_members(params, socket)
  end

  # Add handler for the load_more event
  def handle_event("load_more", %{} = params, socket) do
    load_more_members(params, socket)
  end

  def handle_event("multi_select", %{"data" => data, "text" => _text}, socket) do
    debug(data, "multi_select_circle_live")
    add_member(input_to_atoms(data), socket)
  end

  def handle_event("multi_select", %{"id" => id, "name" => _name}, socket) do
    debug(id, "multi_select_circle_live")
    add_member(input_to_atoms(e(assigns(socket), :suggestions, %{})[id]) || id, socket)
  end

  def handle_event(
        "multi_select",
        %{"_target" => ["multi_select", _module_name], "multi_select" => _multi_select_data} =
          _params,
        socket
      ) do
    {:noreply, socket}
  end

  def handle_event(
        "live_select_change",
        %{"field" => _field, "id" => live_select_id, "text" => search},
        socket
      ) do
    current_user = current_user(socket)

    results =
      maybe_apply(
        Bonfire.Me.Users,
        :search,
        [search, [current_user: current_user, paginate: false]],
        fallback_return: []
      )
      |> prepare_results_for_multiselect()
      |> maybe_filter_current_user(socket)

    maybe_send_update(LiveSelect.Component, live_select_id, options: results)

    {:noreply, socket}
  end

  def handle_event("add_to_circle_by_uri", %{"uri" => uri, "circle_id" => circle_id}, socket) do
    current_user = current_user_required!(socket)

    circle =
      e(assigns(socket), :circle, nil) ||
        from_ok(Bonfire.Boundaries.Circles.get(circle_id, current_user: current_user),
          on_error: nil
        )

    with circle when not is_nil(circle) <- circle,
         {:ok, subject} <-
           maybe_apply(
             Bonfire.Federate.ActivityPub.AdapterUtils,
             :resolve_uri,
             [uri, current_user, [circle: circle]],
             fallback_return: {:error, :not_found}
           ) do
      add_member(subject, socket)
    else
      nil ->
        {:noreply, assign_flash(socket, :error, l("Circle not found"))}

      {:error, :not_found} ->
        {:noreply, assign_flash(socket, :error, l("Actor or instance not found"))}

      other ->
        error(other)
        {:noreply, assign_flash(socket, :error, l("Could not add"))}
    end
  end

  # puts back the person just removed from the circle page's list, as their row offers
  def handle_event("undo_remove", %{"subject" => id}, socket) do
    case e(assigns(socket), :members, %{})[id] do
      %{subject: %{} = subject} -> add_member(subject, assign(socket, restored_id: id))
      _ -> {:noreply, socket}
    end
  end

  # everyone loaded in the circle page's list and neither followed nor asked yet, looked up again here as some may have been followed one by one since
  def handle_event("follow_all", _params, socket) do
    current_user = current_user_required!(socket)
    # not the person just removed, whose row is only there to offer Undo
    ids = people_ids(socket) -- [e(assigns(socket), :removed_id, nil)]

    to_follow =
      ids -- [id(current_user) | followed_ids(current_user, ids) ++ asked_ids(current_user, ids)]

    if to_follow != [],
      do:
        maybe_apply(
          Bonfire.Social.Graph.Follows.LiveHandler,
          :handle_event,
          ["follow", %{"id" => Enum.join(to_follow, ",")}, socket],
          fallback_return: {:noreply, socket}
        )

    {:noreply,
     socket
     # so Follow all isn't offered for them again; `followed?` stays, as it would take their button away
     |> update(:follow_states, fn states ->
       Map.new(states, fn {id, state} ->
         {id, if(id in ids, do: %{state | asked?: true}, else: state)}
       end)
     end)
     |> members_changed()}
  end

  def handle_event("remove_from_circle", %{"subject_id" => subject}, socket) do
    current_user = current_user_required!(socket)
    id = uid!(e(assigns(socket), :circle, nil))

    with {n, _} when n > 0 <-
           Circles.remove_from_circles(subject, id, current_user: current_user) do
      {:noreply,
       socket
       |> assign_flash(:info, l("Member was removed"))
       |> redirect_to("/settings/boundaries/circles")}
    else
      other ->
        error(other)

        {:noreply, assign_flash(socket, :error, l("Could not remove from circle"))}
    end
  end

  def handle_event("manager_show_overview", _params, socket) do
    {:noreply, load_manager(socket)}
  end

  def handle_event("manager_show_create", _params, socket) do
    {:noreply, show_manager_create(socket)}
  end

  def handle_event("manager_show_detail", %{"circle_id" => circle_id}, socket) do
    {:noreply, assign_manager_detail(socket, circle_id)}
  end

  def handle_event("manager_show_delete", _params, socket) do
    {:noreply, assign(socket, section: :delete, notice: nil, error: nil)}
  end

  def handle_event("manager_validate", %{"circle" => params}, socket) do
    {:noreply,
     assign(socket,
       form: manager_details_form(params, :validate),
       notice: nil,
       error: nil
     )}
  end

  def handle_event("manager_create", %{"circle" => params}, socket) do
    case manager_detail_settings(params) do
      {:ok, settings} ->
        create_from_manager(settings, socket)

      {:error, form} ->
        {:noreply, assign(socket, form: form, notice: nil, error: nil)}
    end
  end

  def handle_event("manager_save", %{"circle" => params}, socket) do
    case manager_detail_settings(params) do
      {:ok, settings} ->
        save_from_manager(settings, socket)

      {:error, form} ->
        {:noreply, assign(socket, form: form, notice: nil, error: nil)}
    end
  end

  def handle_event("manager_set_discoverability", %{"id" => visibility}, socket)
      when visibility in ["private", "local", "public"] do
    current_user = current_user_required!(socket)
    circle = e(assigns(socket), :selected_circle, nil)
    previous_preset = e(assigns(socket), :boundary_preset, nil)

    case set_circle_visibility(current_user, circle, previous_preset, visibility) do
      {:ok, _} ->
        socket =
          socket
          |> assign_circle_discoverability(circle)
          |> assign(notice: l("Circle visibility updated."), error: nil)

        if e(assigns(socket), :host_circle, nil) do
          send_self(
            boundary_preset: e(assigns(socket), :boundary_preset, nil),
            to_boundaries: e(assigns(socket), :to_boundaries, [])
          )
        end

        {:noreply, socket}

      other ->
        error(other)

        {:noreply,
         assign(socket, notice: nil, error: l("Could not update who can see this circle."))}
    end
  end

  def handle_event("manager_delete", _params, %{assigns: %{section: :delete}} = socket) do
    current_user = current_user_required!(socket)
    circle = e(assigns(socket), :selected_circle, nil)

    with true <- is_binary(uid(circle)),
         {:ok, _circle} <- Circles.delete(circle, current_user: current_user) do
      deleted_name = Circles.circle_name(circle)

      socket =
        if direct_circle?(socket) do
          socket
          |> sync_manager_widget()
          |> redirect_to("/settings/boundaries/circles")
        else
          OpenModalLive.close()

          socket
          |> sync_manager_widget()
          |> load_manager()
          |> assign(notice: l("Deleted %{name}.", name: deleted_name))
        end

      {:noreply, socket}
    else
      other ->
        error(other)

        {:noreply,
         assign(socket,
           notice: nil,
           error: l("Could not delete this circle.")
         )}
    end
  end

  def handle_event("manager_delete", _params, socket) do
    {:noreply,
     assign(socket,
       notice: nil,
       error: l("Confirm deletion before deleting this circle.")
     )}
  end

  def handle_event("create", %{"name" => name} = attrs, socket) do
    circle_create(Map.merge(attrs, %{named: %{name: name}}), socket)
  end

  def handle_event("create", attrs, socket) do
    circle_create(attrs, socket)
  end

  def handle_event("validate_for_create", _attrs, socket) do
    {:noreply, socket}
  end

  def handle_event("circle_edit", %{"circle" => circle_params}, socket) do
    # params = input_to_atoms(params)
    id = uid!(e(assigns(socket), :circle, nil))

    with {:ok, _circle} <-
           Circles.edit(id, current_user_required!(socket), %{
             encircles: e(circle_params, "encircle", [])
           }) do
      {:noreply, assign_flash(socket, :info, "OK")}
    else
      other ->
        error(other)
        {:noreply, assign_flash(socket, :error, l("Could not edit this circle."))}
    end
  end

  def handle_event("circle_delete", _, socket) do
    id = uid!(e(assigns(socket), :circle, nil))

    with {:ok, _circle} <-
           Circles.delete(id, current_user_required!(socket)) |> debug() do
      {:noreply,
       socket
       |> assign_flash(:info, l("Deleted"))
       |> redirect_to("/settings/boundaries/circles")}
    end
  end

  def handle_event("load_more", attrs, socket) do
    scope = Bonfire.Boundaries.LiveHandler.scope_origin(socket)

    %{page_info: page_info, edges: edges} =
      my_circles_paginated(scope, input_to_atoms(attrs))

    {:noreply,
     socket
     |> assign(
       loaded: true,
       circles: e(assigns(socket), :circles, []) ++ edges,
       page_info: page_info
     )}
  end

  @doc "Shows the circle creation form from any manager entry point."
  def show_manager_create(socket) do
    assign(socket,
      section: :create,
      selected_circle: nil,
      notice: nil,
      error: nil,
      form: manager_details_form(%{})
    )
  end

  @doc "Loads the circles manager, optionally opening a specific editable circle."
  def load_manager(socket, circle_id \\ nil)

  def load_manager(socket, circle_id) when is_binary(circle_id) and circle_id != "" do
    current_user = current_user_required!(socket)

    case Circles.get_for_manager(circle_id, current_user,
           current_account: current_account_or_id(socket)
         ) do
      {:ok, circle} ->
        circle = Map.put(circle, :encircles_count, Circles.count_members(circle_id))

        socket
        |> assign(
          loaded: true,
          circles: [],
          member_previews: Circles.list_member_previews([circle_id], limit: 3),
          total_people: 0,
          selected_circle: nil,
          boundary_preset: {"private", l("Private")},
          to_boundaries: [],
          notice: nil,
          error: nil,
          form: manager_details_form(%{})
        )
        |> assign_manager_detail(circle)

      other ->
        error(other)

        socket
        # clear the requested circle so later events don't behave as if a direct editor is open
        |> assign(circle_id: nil)
        |> load_manager()
        |> assign(error: l("Could not find this circle."))
    end
  end

  def load_manager(socket, _circle_id) do
    scope = e(assigns(socket), :scope, nil) || current_user_required!(socket)

    circles =
      Circles.list_my_for_manager(scope,
        exclude_stereotypes: true,
        exclude_built_ins: true
      )

    member_previews = Circles.list_member_previews(Enum.map(circles, &uid/1), limit: 3)

    socket =
      assign(socket,
        loaded: true,
        section: :overview,
        circles: circles,
        member_previews: member_previews,
        total_people:
          Enum.reduce(circles, 0, fn circle, total ->
            total + (e(circle, :encircles_count, 0) || 0)
          end),
        selected_circle: nil,
        boundary_preset: {"private", l("Private")},
        to_boundaries: [],
        notice: nil,
        error: nil,
        form: manager_details_form(%{})
      )

    socket
  end

  defp load_more_members(params, socket) do
    current_user = current_user(socket)
    circle_id = e(assigns(socket), :circle_id, nil) || Enums.id(e(assigns(socket), :circle, nil))
    blocked_circle_ids = e(assigns(socket), :blocked_circle_ids, nil)

    result =
      cond do
        match?([_, _ | _], blocked_circle_ids) ->
          Circles.list_members_in_all_circles(blocked_circle_ids,
            current_user: current_user,
            pagination: input_to_atoms(params)
          )

        circle_id ->
          Circles.list_members(circle_id,
            current_user: current_user,
            pagination: input_to_atoms(params)
          )

        true ->
          nil
      end

    case result do
      %{edges: members, page_info: page_info} ->
        {:noreply,
         socket
         |> assign(
           members:
             Map.merge(
               e(assigns(socket), :members, %{}),
               Enum.map(members, &{&1.subject_id, &1}) |> Map.new()
             ),
           page_info: page_info
         )
         |> members_changed()}

      _ ->
        debug(assigns(socket), "Dunno what circle to paginate for")
        {:noreply, socket}
    end
  end

  def my_circles_paginated(scope, attrs \\ nil) do
    Bonfire.Boundaries.Circles.list_my_with_counts(scope,
      exclude_stereotypes: true,
      exclude_built_ins: true,
      paginate: attrs
    )
  end

  def circle_create(attrs, socket) do
    current_user = current_user_required!(socket)
    scope = maybe_to_atom(e(attrs, "scope", nil))

    with {:ok, %{id: id} = circle} <-
           Circles.create(
             scope || current_user,
             attrs
           ) do
      Bonfire.UI.Common.OpenModalLive.close()

      socket
      |> assign_flash(:info, "Circle created!")
      |> assign(
        circles: [circle] ++ e(assigns(socket), :circles, []),
        section: nil
      )
      |> maybe_redirect_to(
        ~p"/circle/#{id}",
        attrs
      )
      |> maybe_add_to_acl(circle)
    end
  end

  defp create_from_manager(settings, socket) do
    current_user = current_user_required!(socket)

    with {:ok, _circle} <-
           Circles.create(current_user, %{
             named: %{name: settings.name},
             extra_info: %{summary: settings.description}
           }) do
      # new circles always start private; sharing is a separate step in the detail editor
      socket =
        socket
        |> sync_manager_widget()
        |> load_manager()
        |> assign(notice: l("Created %{name}.", name: settings.name), error: nil)

      {:noreply, socket}
    else
      other ->
        error(other)
        {:noreply, assign(socket, error: l("Could not create this circle."))}
    end
  end

  defp save_from_manager(settings, socket) do
    current_user = current_user_required!(socket)

    # `Circles.edit/3` checks that the user may edit this circle
    selected_circle = e(assigns(socket), :selected_circle, nil)

    with circle_id when is_binary(circle_id) <- uid(selected_circle),
         {:ok, circle} <-
           Circles.edit(selected_circle, current_user, %{
             named: %{name: settings.name},
             extra_info: %{summary: settings.description}
           }) do
      notice = l("Changes saved.")
      circle = Map.put(circle, :encircles_count, e(selected_circle, :encircles_count, nil) || 0)

      maybe_sync_host_circle(socket, circle)

      socket = sync_manager_widget(socket)

      socket =
        if direct_circle?(socket) do
          assign_manager_detail(socket, circle, notice)
        else
          socket
          |> load_manager()
          |> assign_manager_detail(circle, notice)
        end

      {:noreply, socket}
    else
      other ->
        error(other)

        {:noreply,
         assign(socket,
           notice: nil,
           error: l("Could not save changes to this circle.")
         )}
    end
  end

  defp direct_circle?(socket) do
    circle_id = e(assigns(socket), :circle_id, nil)
    is_binary(circle_id) and circle_id != ""
  end

  defp maybe_sync_host_circle(socket, circle) do
    with %{} = host_circle <- e(assigns(socket), :host_circle, nil) do
      # merge only the edited mixins so the host page keeps its own enriched circle (creator info, etc.)
      send_self(
        circle: Map.merge(host_circle, Map.take(circle, [:named, :extra_info])),
        page_title: Circles.circle_name(circle)
      )
    end
  end

  defp assign_manager_detail(socket, circle_or_id, notice \\ nil, error_message \\ nil)

  defp assign_manager_detail(socket, circle_id, notice, error_message)
       when is_binary(circle_id) do
    selected_circle = e(assigns(socket), :selected_circle, nil)

    # fall back to the already-loaded selected circle: in direct-editor mode the overview list is empty
    case Enum.find(e(assigns(socket), :circles, []), &(uid(&1) == circle_id)) ||
           (uid(selected_circle) == circle_id && selected_circle) do
      %{} = circle ->
        assign_manager_detail(socket, circle, notice, error_message)

      _ ->
        assign(socket, notice: nil, error: l("Could not find this circle."))
    end
  end

  defp assign_manager_detail(socket, %{} = circle, notice, error_message) do
    circle = repo().maybe_preload(circle, :extra_info)

    socket
    |> assign(
      section: :detail,
      selected_circle: circle,
      notice: notice,
      error: error_message,
      form:
        manager_details_form(%{
          "name" => Circles.circle_name(circle),
          "description" => e(circle, :extra_info, :summary, "") || ""
        })
    )
    |> assign_circle_discoverability(circle)
  end

  defp manager_detail_settings(params) do
    changeset = Circles.details_changeset(params)

    apply_manager_settings(changeset)
  end

  defp apply_manager_settings(changeset) do
    if changeset.valid? do
      {:ok, Ecto.Changeset.apply_changes(changeset)}
    else
      {:error, Phoenix.Component.to_form(%{changeset | action: :validate}, as: :circle)}
    end
  end

  defp manager_details_form(params, action \\ nil) do
    changeset = Circles.details_changeset(params)
    changeset = if action, do: %{changeset | action: action}, else: changeset
    Phoenix.Component.to_form(changeset, as: :circle)
  end

  defp assign_circle_discoverability(socket, circle) do
    object_acls = Bonfire.Boundaries.list_object_boundaries(circle)

    boundary_preset =
      if object_acls == [] do
        {"private", l("Private")}
      else
        Bonfire.Boundaries.Presets.preset_boundary_tuple_from_acl(
          object_acls,
          Bonfire.Data.AccessControl.Circle
        )
      end

    assign(socket,
      boundary_preset: boundary_preset,
      to_boundaries: object_acls
    )
  end

  defp set_circle_visibility(_current_user, _circle, previous_visibility, visibility)
       when previous_visibility == visibility,
       do: {:ok, :unchanged}

  defp set_circle_visibility(_current_user, _circle, {visibility, _label}, visibility),
    do: {:ok, :unchanged}

  defp set_circle_visibility(_current_user, _circle, nil, "private"),
    do: {:ok, :private}

  defp set_circle_visibility(current_user, circle, {"mentions", _label}, visibility) do
    # a "mentions" preset means unrecognised custom/legacy ACLs, which reset_preset_boundary would silently skip removing — clear them all so the old grants can't survive alongside the new preset
    Bonfire.Boundaries.Controlleds.remove_all_acls(circle)

    set_circle_visibility(current_user, circle, nil, visibility)
  end

  defp set_circle_visibility(current_user, circle, previous_visibility, visibility) do
    maybe_apply(
      Bonfire.Social.Objects,
      :reset_preset_boundary,
      [
        current_user,
        circle,
        previous_visibility,
        [to_boundaries: visibility]
      ],
      fallback_return: {:error, :boundaries_unavailable}
    )
  end

  defp sync_manager_widget(socket) do
    widget_id = e(assigns(socket), :widget_id, nil)

    if is_binary(widget_id) and widget_id != "" do
      circles =
        Circles.list_my_for_sidebar(current_user_required!(socket),
          exclude_stereotypes: true,
          exclude_built_ins: true
        )

      maybe_send_update(WidgetCirclesLive, widget_id, circles: circles)
    end

    socket
  end

  defp maybe_add_to_acl(socket, subject) do
    _current_user = current_user_required!(socket)

    if e(assigns(socket), :acl, nil) do
      Bonfire.UI.Boundaries.AclLive.add_to_acl(subject, socket)
    else
      {:noreply, socket}
    end
  end

  defp maybe_filter_current_user(results, %{assigns: %{circle_type: circle_type}} = socket)
       when circle_type in [:silence, :ghost, :block] do
    current_user_id = current_user_id(socket)
    Enum.reject(results, fn {_name, id} -> id == current_user_id end)
  end

  defp maybe_filter_current_user(results, _), do: results

  defp prepare_results_for_multiselect({:ok, results}),
    do: prepare_results_for_multiselect(results)

  defp prepare_results_for_multiselect(results) when is_list(results) do
    results
    |> Enum.map(fn user ->
      name = e(user, :profile, :name, nil) || e(user, :character, :username, nil)
      {name, uid(user)}
    end)
  end

  defp prepare_results_for_multiselect(_), do: []

  def add_member(subject, %{assigns: %{scope: scope, circle_type: circle_type}} = socket)
      when circle_type in [:silence, :ghost, :block] do
    with id when is_binary(id) <- uid(subject),
         current_user_id when not is_nil(current_user_id) <- current_user_id(socket),
         false <- id == current_user_id,
         :ok <- check_may_block_in_scope(scope, socket),
         # the subject itself when it's already loaded (eg. the instance circle a domain resolved to), so blocking needs no lookup of what it was just handed
         # {:ok, _} <- Blocks.block(id, circle_type, scope || current_user(socket)) do
         {:ok, _} <-
           Blocks.block(
             if(is_struct(subject), do: subject, else: id),
             circle_type,
             block_scope(scope, socket)
           ) do
      {:noreply,
       socket
       |> assign_flash(:info, l("Blocked!"))
       |> put_member(id, subject)}
    else
      true ->
        {:noreply, assign_flash(socket, :error, l("Cannot block yourself."))}

      other ->
        error(other)

        {:noreply, assign_flash(socket, :error, l("Could not block"))}
    end
  end

  # making someone an admin also sets their account's flag and checks the shared-profile and last-admin rules, so a pick on the admin circle opens that confirmation rather than adding them to the circle
  def add_member(subject, %{assigns: %{is_admin_circle: true}} = socket) do
    case maybe_apply(Bonfire.UI.Me.AdminRoleLive, :open_make_admin, [subject],
           fallback_return: :error
         ) do
      :ok ->
        {:noreply, socket}

      other ->
        error(other, "Could not open the confirmation to make them an admin")
        {:noreply, assign_flash(socket, :error, l("Could not find that user."))}
    end
  end

  def add_member(subject, socket) do
    with id when is_binary(id) <- uid(subject),
         current_user when not is_nil(current_user) <- current_user(socket),
         {:ok, _} <- add_to_assigned_circle(id, current_user, socket) do
      {:noreply,
       socket
       |> assign_flash(:info, l("Added to circle!"))
       |> put_member(id, subject)}
    else
      other ->
        error(other)

        {:noreply, assign_flash(socket, :error, l("Could not add to circle"))}
    end
  end

  @doc "The scope to block or unblock in: the instance's list, as the signed-in user who acts, or their own. Never a scope taken from the page."
  def block_scope(scope, socket) do
    current_user = current_user(socket)

    if scope == :instance_wide,
      do: [current_user: current_user, scope: :instance_wide],
      else: current_user
  end

  @doc "Changing an instance-wide block list takes `:block` on the instance, whatever the page shows. Any other scope is the person's own."
  def check_may_block_in_scope(scope, socket) do
    instance_wide? =
      scope == :instance_wide or (Keyword.keyword?(scope) and scope[:scope] == :instance_wide)

    if not instance_wide? or Bonfire.Boundaries.can?(current_user(socket), :block, :instance),
      do: :ok,
      else: {:error, :not_permitted}
  end

  # an allowlist is a stereotype circle, which is changed through `Allowlist`: the user's own, or the instance's with `:block` on the instance
  defp add_to_assigned_circle(id, current_user, %{assigns: %{circle_type: :allow_them} = assigns}),
       do: Bonfire.Boundaries.Allowlist.allow(id, allowlist_opts(current_user, assigns))

  defp add_to_assigned_circle(id, current_user, socket),
    do: Circles.add_to_circles(id, e(assigns(socket), :circle, nil), current_user: current_user)

  @doc "The `Bonfire.Boundaries.Allowlist` options for the allowlist page the socket is on."
  def allowlist_opts(current_user, assigns) do
    if e(assigns, :scope, nil) == :instance_wide,
      do: [current_user: current_user, scope: :instance_wide],
      else: [current_user: current_user]
  end

  @doc "Shows `subject` in a circle members list (`CircleMembersLive`) that has just gained them, without reloading the list."
  def put_member(socket, id, subject) do
    removed_id = e(assigns(socket), :removed_id, nil)

    socket
    |> assign(
      members:
        Map.merge(
          %{id => %{subject_id: id, subject: load_member_subject(id, subject, socket)}},
          e(assigns(socket), :members, %{})
        ),
      # their row no longer offers Undo, if it did
      removed_id: if(removed_id != id, do: removed_id)
    )
    |> members_changed()
  end

  @doc "Takes someone who was removed out of a circle members list. The circle page's `inline` list keeps their row, to offer Undo in it, until the next removal."
  def drop_member(%{assigns: %{inline: true}} = socket, id) do
    socket
    |> update(:members, &Map.drop(&1, [e(assigns(socket), :removed_id, nil)]))
    |> assign(removed_id: id, restored_id: nil)
    |> members_changed()
  end

  def drop_member(socket, id), do: update(socket, :members, &Map.drop(&1, [id]))

  @doc """
  After a members list loaded, gained or lost someone. On the circle page's `inline` list, loads how the viewer and the new members follow each other (three queries for all of them), and tells the page its count and whether Follow all has anyone left to follow. On the silenced or the ghosted list, loads which members are in both, so are blocked (one query for all of them). Any other list is returned as is.
  """
  def members_changed(%{assigns: %{inline: true} = assigns} = socket) do
    current_user = current_user(socket)
    follow_states = load_follow_states(socket, current_user)

    left_to_follow =
      for {id, %{followed?: false, asked?: false}} <- follow_states,
          id not in [assigns.removed_id, id(current_user)],
          is_map_key(assigns.members, id),
          do: id

    if socket_connected?(socket),
      do:
        send_self(
          member_count: Circles.count_members(assigns.circle_id),
          # one person is followed from their own row
          show_follow_all: length(left_to_follow) > 1
        )

    assign(socket, follow_states: follow_states)
  end

  def members_changed(%{assigns: %{other_half_circle_ids: [_ | _] = circle_ids}} = socket) do
    assign(
      socket,
      :blocked_ids,
      socket
      |> assigns()
      |> e(:members, %{})
      |> Map.keys()
      |> Circles.encircled_subset(circle_ids)
    )
  end

  def members_changed(socket), do: socket

  @doc "Members in the order `Circles.list_members/2` gives them, newest first. Someone just added has no entry id yet, so comes before the rest."
  def newest_members_first(members) do
    members
    |> Map.values()
    |> Enum.sort_by(&{is_nil(e(&1, :id, nil)), e(&1, :id, nil)}, :desc)
  end

  defp load_follow_states(socket, current_user) do
    known = e(assigns(socket), :follow_states, %{})

    case people_ids(socket) -- Map.keys(known) do
      new_ids when new_ids != [] and not is_nil(current_user) ->
        followed = followed_ids(current_user, new_ids)
        asked = asked_ids(current_user, new_ids)

        followers =
          maybe_apply(Bonfire.Social.Graph.Follows, :follower_ids, [current_user, new_ids],
            fallback_return: []
          )

        new_ids
        |> Map.new(
          &{&1,
           %{followed?: &1 in followed, asked?: &1 in asked, follows_me?: &1 in followers}}
        )
        |> Map.merge(known)

      _ ->
        known
    end
  end

  defp followed_ids(current_user, ids),
    do:
      maybe_apply(Bonfire.Social.Graph.Follows, :followed_ids, [current_user, ids],
        fallback_return: []
      )

  defp asked_ids(current_user, ids),
    do:
      maybe_apply(Bonfire.Social.Graph.Follows, :requested_ids, [current_user, ids],
        fallback_return: []
      )

  # the members who are people: an instance can be in a circle but has no profile, and is not followed
  defp people_ids(socket) do
    for {id, %{subject: %{profile: %{id: _}}}} <- e(assigns(socket), :members, %{}), do: id
  end

  # Ensure the optimistically-added member renders with its name/avatar instead of
  # "Unknown" until refresh. An already-loaded record (URI-resolved user / instance /
  # remote actor) is used as-is; a flat autocomplete pick (id/name/username/icon,
  # always a user) is converted to the display shape without bypassing boundaries to reload it.
  defp load_member_subject(_id, %{profile: %{id: _}} = subject, _socket), do: subject
  defp load_member_subject(_id, %{__struct__: _} = subject, _socket), do: subject

  defp load_member_subject(id, subject, _socket) do
    %{
      id: id,
      profile: %{
        id: id,
        name: e(subject, :name, nil) || e(subject, :username, nil),
        icon: e(subject, :icon, nil)
      },
      character: %{id: id, username: e(subject, :username, nil)}
    }
  end

  # def set_circles(selected_circles, previous_circles, add_to_previous \\ false) do
  #   # debug(previous_circles: previous_circles)
  #   # selected_circles = Enum.uniq(selected_circles)
  #   # debug(selected_circles: selected_circles)

  #   previous_ids =
  #     Enum.map(previous_circles, fn
  #       {_name, id} -> id
  #       _ -> nil
  #     end)

  #   # debug(previous_ids: previous_ids)

  #   public = Bonfire.Boundaries.Circles.circles()[:guest]

  #   # public/guests defaults to also being visible to local users and federating
  #   selected_circles =
  #     if public in selected_circles and public not in previous_ids do
  #       selected_circles ++
  #         [
  #           Bonfire.Boundaries.Circles.circles()[:local],
  #           Bonfire.Boundaries.Circles.circles()[:admin],
  #           Bonfire.Boundaries.Circles.circles()[:activity_pub]
  #         ]
  #     else
  #       selected_circles
  #     end

  #   # debug(new_selected_circles: selected_circles)

  #   existing =
  #     if add_to_previous,
  #       do: previous_circles,
  #       else: known_circle_tuples(selected_circles, previous_circles)

  #   # fix this ugly thing
  #   (existing ++
  #      Enum.map(selected_circles, &Bonfire.Boundaries.Circles.get_tuple/1))
  #   |> Enums.filter_empty([])
  #   |> Enum.uniq()

  #   # |> debug()
  # end

  # def known_circle_tuples(selected_circles, previous_circles) do
  #   Enum.filter(previous_circles, fn
  #     {%{id: id} = circle, _old_role} -> id in selected_circles
  #     {id, _role} -> id in selected_circles
  #     _ -> nil
  #   end)
  # end

  # def set_circles_tuples(field, circles, socket) do
  #   debug(circles, "set roles for #{field}")
  #   debug(e(socket, :assigns, nil), "set roles for #{field}")

  #   previous_value =
  #     e(assigns(socket), field, [])
  #     |> debug("previous_value")

  #   known_circles =
  #     previous_value
  #     |> Enum.map(fn
  #       {%{id: id} = circle, _old_role} ->
  #         {id, circle}

  #       {%{"id" => id} = circle, _old_role} ->
  #         {id, circle}

  #       _ ->
  #         nil
  #     end)
  #     |> debug("known_circles")

  #   circles =
  #     (circles || [])
  #     |> Enum.map(fn
  #       {circle, roles} ->
  #         Enum.map(roles, &{ed(known_circles, id(circle), nil) || circle, &1})
  #     end)
  #     |> List.flatten()
  #     |> debug("computed")

  #   if previous_value != circles do
  #     # WIP: Here on or boundary_items_live.ex we need to fetch the user or circle id to return a map containing the name and optional image to render on the boundary_items_live.sface
  #     maybe_send_update(
  #       Bonfire.UI.Boundaries.CustomizeBoundaryLive,
  #       "customize_boundary_live",
  #       %{field => circles}
  #     )

  #     socket
  #     |> assign(field, circles)

  #     # |> assign_global(
  #     #   _already_live_selected_:
  #     #     Enum.uniq(e(assigns(socket), :__context, :_already_live_selected_, []) ++ [field])
  #     # )
  #   else
  #     socket
  #   end
  # end

  # def set_circles_tuples(field, circles, socket) do
  #   debug(circles, "set roles for #{field}")

  #   previous_value =
  #     e(assigns(socket), field, [])
  #     |> debug("previous_value")

  #   # Create a lookup map of existing circles by ID
  #   known_circles =
  #     previous_value
  #     |> Enum.map(fn
  #       {%{id: id} = circle, _old_role} -> {id, circle}
  #       {%{"id" => id} = circle, _old_role} -> {id, circle}
  #       {circle, _} when is_binary(circle) -> {circle, circle}
  #       circle when is_binary(circle) -> {circle, circle}
  #       _ -> nil
  #     end)
  #     |> Enum.reject(&is_nil/1)
  #     |> Map.new()
  #     |> debug("known_circles")

  #   # Process incoming circle roles (might be partial)
  #   updated_circle_tuples =
  #     (circles || [])
  #     |> Enum.flat_map(fn
  #       {circle_id, roles} when is_list(roles) ->
  #         Enum.map(roles, fn role ->
  #           circle_data = Map.get(known_circles, id(circle_id)) || circle_id
  #           {circle_data, role}
  #         end)

  #       {circle_id, role} ->
  #         circle_data = Map.get(known_circles, id(circle_id)) || circle_id
  #         [{circle_data, role}]
  #     end)
  #     |> debug("updated_circle_tuples")

  #   # Create map of circle_id -> updated role
  #   updated_roles_by_id =
  #     updated_circle_tuples
  #     |> Enum.map(fn {circle, role} -> {id(circle), role} end)
  #     |> Map.new()
  #     |> debug("updated_roles_by_id")

  #   # Update existing circles with new roles where applicable
  #   updated_circles =
  #     previous_value
  #     |> Enum.map(fn {circle, old_role} ->
  #       circle_id = id(circle)

  #       case Map.get(updated_roles_by_id, circle_id) do
  #         # Keep existing role if not in update
  #         nil -> {circle, old_role}
  #         # Update with new role
  #         new_role -> {circle, new_role}
  #       end
  #     end)
  #     |> debug("updated_existing_circles")

  #   # Add any completely new circles not in previous list
  #   existing_ids = Enum.map(updated_circles, fn {circle, _} -> id(circle) end)

  #   new_circles =
  #     updated_circle_tuples
  #     |> Enum.reject(fn {circle, _} -> id(circle) in existing_ids end)
  #     |> debug("completely_new_circles")

  #   # Final merged list preserves all circles
  #   merged_circles =
  #     (updated_circles ++ new_circles)
  #     |> debug("merged_circles")

  #   # Only update if there's a change
  #   if merged_circles != previous_value do
  #     maybe_send_update(
  #       Bonfire.UI.Boundaries.CustomizeBoundaryLive,
  #       "customize_boundary_live",
  #       %{field => merged_circles}
  #     )

  #     socket
  #     |> assign(field, merged_circles)
  #   else
  #     socket
  #   end
  # end

  def set_circles_tuples(field, circles, socket) do
    debug(circles, "set roles for #{field}")

    previous_value =
      e(assigns(socket), field, [])
      |> debug("previous_value")

    # Create a lookup map of existing circles by ID
    known_circles =
      previous_value
      |> Enum.map(fn
        {%{id: id} = circle, _old_role} -> {id, circle}
        {%{"id" => id} = circle, _old_role} -> {id, circle}
        {circle, _} when is_binary(circle) -> {circle, circle}
        circle when is_binary(circle) -> {circle, circle}
        _ -> nil
      end)
      |> Enum.reject(&is_nil/1)
      |> Map.new()
      |> debug("known_circles")

    # Process incoming circle roles
    updated_circle_tuples =
      if is_map(circles) do
        # Handle map format from form submission (circle_id => [role])
        Enum.flat_map(circles, fn
          {circle_id, roles_array} when is_list(roles_array) ->
            # Skip _unused_ entries
            if String.starts_with?(circle_id, "_unused_") do
              []
            else
              # Extract role from array - usually just the first element
              role = List.first(roles_array)
              circle_data = Map.get(known_circles, circle_id) || circle_id
              [{circle_data, role}]
            end

          {circle_id, role} ->
            if String.starts_with?(circle_id, "_unused_") do
              []
            else
              circle_data = Map.get(known_circles, circle_id) || circle_id
              [{circle_data, role}]
            end
        end)
      else
        # Handle the case where circles is a list of tuples (legacy format)
        (circles || [])
        |> Enum.flat_map(fn
          {circle_id, roles} when is_list(roles) ->
            Enum.map(roles, fn role ->
              circle_data = Map.get(known_circles, id(circle_id)) || circle_id
              {circle_data, role}
            end)

          {circle_id, role} ->
            circle_data = Map.get(known_circles, id(circle_id)) || circle_id
            [{circle_data, role}]
        end)
      end
      |> debug("updated_circle_tuples")

    # Create map of circle_id -> updated role
    updated_roles_by_id =
      updated_circle_tuples
      |> Enum.map(fn {circle, role} -> {id(circle), role} end)
      |> Map.new()
      |> debug("updated_roles_by_id")

    # Update existing circles with new roles where applicable
    updated_circles =
      previous_value
      |> Enum.map(fn {circle, old_role} ->
        circle_id = id(circle)

        case Map.get(updated_roles_by_id, circle_id) do
          # Keep existing role if not in update
          nil -> {circle, old_role}
          # Update with new role
          new_role -> {circle, new_role}
        end
      end)
      |> debug("updated_existing_circles")

    # Add any completely new circles not in previous list
    existing_ids = Enum.map(updated_circles, fn {circle, _} -> id(circle) end)

    new_circles =
      updated_circle_tuples
      |> Enum.reject(fn {circle, _} -> id(circle) in existing_ids end)
      |> debug("completely_new_circles")

    # Final merged list preserves all circles
    merged_circles =
      (updated_circles ++ new_circles)
      |> debug("merged_circles")

    # Only update if there's a change
    if merged_circles != previous_value do
      maybe_send_update(
        Bonfire.UI.Boundaries.CustomizeBoundaryLive,
        "customize_boundary_live",
        %{field => merged_circles}
      )

      socket
      |> assign(field, merged_circles)
    else
      socket
    end
  end

  # File: /extensions/bonfire_ui_boundaries/lib/web/live_handlers/circles_live_handler.ex

  def remove_from_circle_tuples(ids, previous_circles) do
    # Make sure we have a list and convert all IDs to strings for comparison
    deselected_ids =
      ids
      |> List.wrap()
      |> Enum.map(fn
        %{id: id} -> to_string(id)
        %{"id" => id} -> to_string(id)
        id when is_binary(id) -> to_string(id)
        other -> to_string(other)
      end)
      |> debug("deselected_ids")

    # Only remove circles with matching IDs
    previous_circles
    |> debug("before_removal: #{inspect(deselected_ids)}")
    |> Enum.reject(fn
      {circle, _role} ->
        to_string(id(circle)) in deselected_ids

      circle when is_map(circle) ->
        to_string(id(circle)) in deselected_ids

      circle when is_binary(circle) ->
        to_string(circle) in deselected_ids

      _ ->
        # Don't remove anything we can't identify
        false
    end)
    |> debug("after_removal")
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
end
