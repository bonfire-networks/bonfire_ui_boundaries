defmodule Bonfire.UI.Boundaries.CircleMembersLive do
  use Bonfire.UI.Common.Web, :stateful_component
  alias Bonfire.Boundaries.Circles
  alias Bonfire.Boundaries.Blocks
  alias Bonfire.Boundaries.Circles.LiveHandler

  prop parent_id, :string, default: nil
  prop circle_id, :any, default: nil
  prop circle, :any, default: nil
  prop circle_type, :atom, default: nil
  prop blocked_circle_ids, :list, default: nil

  @doc "On the silenced or the ghosted list, the circle(s) of the other one: whoever is in both is blocked, and marked so."
  prop other_half_circle_ids, :list, default: []

  prop name, :string, default: nil
  prop title, :string, default: nil
  prop description, :string, default: nil
  prop parent_back, :any, default: nil
  prop setting_boundaries, :atom, default: nil
  prop scope, :any, default: nil
  prop showing_within, :atom, default: nil
  prop feedback_title, :string, default: nil
  prop feedback_message, :string, default: nil
  prop read_only, :boolean, default: false
  prop show_add, :any, default: nil
  prop show_remove, :boolean, default: nil
  prop local_only, :boolean, default: false
  prop preview_members, :list, default: []

  @doc "The circle page's list: the first row adds someone, rows are quiet, and a removed person's row offers Undo until the next removal."
  prop inline, :boolean, default: false

  @doc "With `other_half_circle_ids`, the listed members who are in those too."
  data blocked_ids, :any, default: MapSet.new()

  @doc "With `inline`, the member just removed, whose row offers Undo."
  data removed_id, :string, default: nil

  @doc "With `inline`, the member Undo just put back, whose × takes the focus Undo had."
  data restored_id, :string, default: nil

  @doc "With `inline`, `%{member_id => %{followed?: _, asked?: _, follows_me?: _}}`, as it was when each member was loaded, so a button stays in place once pressed. Follow all only marks them `asked?`."
  data follow_states, :map, default: %{}

  slot default, required: false

  def render(%{inline: true} = assigns) do
    ~F"""
    <div id="circle_members">
      <Bonfire.UI.Boundaries.CirclePeopleLive
        members={@members}
        removed_id={@removed_id}
        restored_id={@restored_id}
        follow_states={@follow_states}
        may_add={!@read_only and @show_add == true}
        may_remove={!@read_only}
        page_info={@page_info}
        event_target={@myself}
        parent_id={@id}
      />
    </div>
    """
  end

  def render(assigns), do: render_sface(assigns)

  # the search offers only users (`do_results_for_multiselect/2`)
  def search_label(true = _is_admin_circle),
    do: l("Search for someone on this instance to make an admin")

  def search_label(_), do: l("Search for users to add")

  @block_types [:silence, :ghost, :block]

  @doc "What each row shows about following: nothing beside someone the list is there to keep away (on a phone it also leaves no room for the name)."
  def show_controls(circle_type) when circle_type in @block_types, do: []
  def show_controls(_), do: [:follows_me, :follow]

  @doc "The button that takes someone off the list, named after what that undoes."
  def remove_label(:silence), do: l("Unsilence")
  def remove_label(:ghost), do: l("Unghost")
  def remove_label(:block), do: l("Unblock")
  def remove_label(_), do: l("Remove")

  # someone was added or removed outside this component (e.g. made or revoked an admin from the confirmation), so the list shows it without a reload
  def update(%{added_member: subject}, %{assigns: %{loaded: true}} = socket) do
    {:ok, LiveHandler.put_member(socket, uid(subject), subject)}
  end

  def update(%{removed_member: subject}, %{assigns: %{loaded: true}} = socket) do
    {:ok, update(socket, :members, &Map.drop(&1, [uid(subject)]))}
  end

  def update(assigns, %{assigns: %{loaded: true} = socket_assigns} = socket) do
    # When already loaded, we still update the page_title: the title given, else the one already set, else the circle's name
    title_from_assigns = e(assigns, :title, nil)
    circle = e(socket_assigns, :circle, nil)

    final_title =
      title_from_assigns ||
        e(socket_assigns, :title, nil) ||
        e(circle, :named, :name, nil) ||
        e(circle, :stereotyped, :named, :name, nil) ||
        l("Circle")

    if socket_connected?(socket),
      do: send_self(page_title: final_title)

    {
      :ok,
      socket
      |> assign(Enums.filter_empty(assigns, []))
    }
  end

  def update(assigns, socket) do
    current_user = current_user(assigns) || current_user(socket)

    params =
      e(assigns, :__context__, :current_params, %{})
      |> debug("current_params")

    id =
      (e(assigns, :circle_id, nil) || e(params, "id", nil))
      |> debug("circle_id")

    socket =
      socket
      |> assign(assigns)
      |> assign(
        # page_title: l("Circle"),
        # section: e(params, "section", "members"),
        settings_section_description: l("Create and manage your circle.")
      )

    with %{id: id} = circle <-
           (e(assigns, :circle, nil) ||
              Circles.get_for_caretaker(id, current_user, scope: e(assigns(socket), :scope, nil)))
           |> repo().maybe_preload(:extra_info)
           |> from_ok() do
      # Load members with cursor-based pagination
      blocked_circle_ids = e(assigns, :blocked_circle_ids, nil)

      preview_members = assigns(socket)[:preview_members]

      {members, page_info} =
        if is_list(preview_members) and preview_members != [] and
             length(preview_members) < Bonfire.UI.Boundaries.CircleLive.preview_members_limit() do
          {preview_members, nil}
        else
          if match?([_, _ | _], blocked_circle_ids) do
            # For blocked tab: server-side intersection query across both circles
            %{edges: members, page_info: page_info} =
              Circles.list_members_in_all_circles(blocked_circle_ids, current_user: current_user)
              |> debug("blocked_intersection_members")

            {members, page_info}
          else
            # a guest's "Next page" link carries the cursor in the namespaced `?Bonfire.Boundaries.Circles[after]=…` param, which is read here as that guest has no LiveView socket to send the load_more event (the request params are in the socket's context, not in `assigns`)
            pagination =
              e(assigns(socket), :__context__, :current_params, %{})
              |> Bonfire.UI.Common.LiveHandlers.unwrap_namespaced_params(
                "Bonfire.Boundaries.Circles"
              )
              |> Map.take([:after, :before, :limit, :multiply_limit])

            # Circles.list_members(id, current_user: current_user)
            %{edges: members, page_info: page_info} =
              Circles.list_members(id, current_user: current_user, pagination: pagination)
              |> debug("paginated_members")

            {members, page_info}
          end
        end

      # Get the total count for display purposes
      total_members_count =
        if match?([_, _ | _], blocked_circle_ids) do
          Circles.count_members_in_all_circles(blocked_circle_ids)
        else
          Circles.count_members(id)
        end

      # TODO: handle pagination
      # followed =
      #   Bonfire.Social.Graph.Follows.list_my_followed(current_user,
      #     paginate: false,
      #     exclude_ids: member_ids
      #   )

      # already_seen_ids = member_ids ++ Enum.map(followed, & &1.edge.object_id)

      # # |> debug
      # followers =
      #   Bonfire.Social.Graph.Follows.list_my_followers(current_user,
      #     paginate: false,
      #     exclude_ids: already_seen_ids
      #   )

      # # |> debug

      # suggestions =
      #   Enum.map(followers ++ followed ++ [current_user], fn follow ->
      #     u = f(follow)
      #     {uid(u), u}
      #   end)
      #   |> Map.new()
      #   |> debug

      stereotype_id = e(circle, :stereotyped, :stereotype_id, nil)

      follow_stereotypes = Circles.stereotypes(:follow)

      is_admin_circle =
        uid(circle) == Bonfire.Boundaries.Scaffold.Instance.admin_circle()

      read_only = e(assigns, :read_only, nil) || e(assigns(socket), :read_only, nil)

      read_only =
        if is_nil(read_only) do
          # a built-in's members are changed by whoever its config's `encircle_requires` allows, the same check as `Circles.add_to_circles/3`
          is_admin_circle ||
            (Circles.is_built_in?(circle) and
               not Circles.may_encircle_built_ins?(circle, current_user)) ||
            stereotype_id in follow_stereotypes
        else
          read_only || is_admin_circle
        end

      if socket_connected?(socket),
        do:
          send_self(
            read_only: read_only,
            page_title:
              e(assigns, :title, nil) || e(assigns(socket), :title, nil) ||
                e(circle, :named, :name, nil) || e(assigns(socket), :name, nil) ||
                e(circle, :stereotyped, :named, :name, nil) || l("Circle"),
            back: true
            # circle: circle
            # page_header_aside: [
            #   {Bonfire.UI.Boundaries.HeaderCircleLive,
            #    [
            #      circle: circle,
            #      stereotype_id: stereotype_id,
            #      #  suggestions: suggestions,
            #      read_only: read_only
            #    ]}
            # ]
          )

      {:ok,
       assign(
         socket,
         loaded: true,
         circle_id: id,
         # |> Map.drop([:encircles]),
         circle: circle,
         members:
           Enum.map(members, &{&1.subject_id, &1})
           |> Map.new(),
         #  page_title: l("Circle"),
         #  suggestions: suggestions,
         #  stereotype_id: stereotype_id,
         read_only: read_only,
         is_admin_circle: is_admin_circle,
         #  settings_section_title: "Manage " <> e(circle, :named, :name, "") <> " circle",
         page_info: page_info,
         total_count: total_members_count,
         blocked_circle_ids: blocked_circle_ids
       )
       |> LiveHandler.members_changed()}

      # else other ->
      #   error(other)
      #   {:ok, socket
      #     |> assign_flash(:error, l "Could not find circle")
      #     |> assign(
      #       circle: nil,
      #       members: [],
      #       suggestions: [],
      #       read_only: true
      #     )
      #     # |> redirect_to("/boundaries/circles")
      #   }
    end
  end

  # Handle LiveSelect member selection - single mode (expects JSON string)
  def handle_event(
        "change",
        %{"_target" => ["multi_select", field_name], "multi_select" => multi_select_data} =
          params,
        socket
      )
      when is_map_key(multi_select_data, field_name) and
             is_binary(:erlang.map_get(field_name, multi_select_data)) and
             :erlang.map_get(field_name, multi_select_data) != "" do
    debug(params, "LiveSelect member selection")
    json_string = multi_select_data[field_name]
    selected_member = decode_selected_member(json_string)

    if selected_member do
      # empties the field for the next person: `current_text` too, as `LiveSelectIntegrationLive` keeps the typed text otherwise
      if e(assigns(socket), :inline, false),
        do:
          maybe_send_update(
            LiveSelect.Component,
            "multi_select_#{field_name}_live_select_component",
            value: nil,
            current_text: "",
            options: []
          )

      LiveHandler.add_member(selected_member, socket)
    else
      {:noreply, socket}
    end
  end

  # Handle LiveSelect clear selection - dynamic field names (like SelectRecipientsLive)
  def handle_event(
        "change",
        %{"_target" => ["multi_select", field_name], "multi_select" => multi_select_data} =
          params,
        socket
      )
      when is_map_key(multi_select_data, field_name) do
    case {String.ends_with?(field_name, "_empty_selection"), multi_select_data[field_name]} do
      {true, ""} ->
        debug(params, "LiveSelect clearing selection")
        # Clear operation - no action needed for member selection
        {:noreply, socket}

      _ ->
        # Non-empty selection, should be handled by first handler
        {:noreply, socket}
    end
  end

  # Catch-all handler for other change event patterns
  def handle_event("change", _params, socket) do
    {:noreply, socket}
  end

  #  special case needed for tests that don't go through live_select
  def handle_event("multi_select", %{"data" => data, "text" => _text}, socket) do
    debug(data, "multi_select_circle_live")
    LiveHandler.add_member(input_to_atoms(data), socket)
  end

  def handle_event(
        "multi_select",
        %{
          "Elixir.Bonfire.UI.Boundaries.CircleMembersLive_text_input" => "",
          "Elixir.Bonfire.UI.Boundaries.CircleMembersLive" => ""
        },
        socket
      ) do
    {:noreply, socket}
  end

  def handle_event(
        "multi_select",
        %{"_target" => _target, "add_to_circles" => multi_select_data},
        socket
      ) do
    debug(multi_select_data, "multi_select_data")
    {:noreply, socket}
  end

  # Catch-all for other multi_select events
  def handle_event("multi_select", params, socket) do
    debug(params, "unhandled_multi_select")
    {:noreply, socket}
  end

  def handle_event("live_select_change", %{"id" => live_select_id, "text" => search}, socket)
      when is_binary(search) do
    debug(search, "LiveSelect autocomplete search")
    handle_member_search(search, live_select_id, socket)
  end

  def handle_event(
        "remove",
        %{"subject" => id} = _attrs,
        %{assigns: %{scope: scope, circle_type: circle_type}} = socket
      )
      when is_binary(id) and circle_type in [:silence, :ghost, :block] do
    with :ok <- LiveHandler.check_may_block_in_scope(scope, socket),
         {:ok, _} <-
           Blocks.unblock(id, circle_type, LiveHandler.block_scope(scope, socket)) do
      {:noreply,
       socket
       |> update(:members, &Map.drop(&1, [id]))
       |> assign_flash(:info, l("Unblocked!"))}
    else
      other ->
        error(other)

        {:noreply, assign_flash(socket, :error, l("Could not unblock"))}
    end
  end

  def handle_event("remove", %{"subject" => id} = _attrs, socket) when is_binary(id) do
    with {:ok, _} <- remove_member(id, socket) do
      {:noreply,
       socket
       |> LiveHandler.drop_member(id)
       |> assign_flash(:info, l("Removed from circle!"))}
    else
      other ->
        error(other)

        {:noreply, assign_flash(socket, :error, l("Could not remove from circle"))}
    end
  end

  def handle_event(event, params, socket) do
    Bonfire.Boundaries.Circles.LiveHandler.handle_event(event, params, socket)
  end

  # an allowlist is a stereotype circle, which is changed through `Allowlist`
  defp remove_member(id, %{assigns: %{circle_type: :allow_them} = socket_assigns} = socket) do
    Bonfire.Boundaries.Allowlist.unallow(
      id,
      LiveHandler.allowlist_opts(current_user_required!(socket), socket_assigns)
    )
  end

  defp remove_member(id, socket) do
    case Circles.remove_from_circles(id, e(assigns(socket), :circle, nil),
           current_user: current_user_required!(socket)
         ) do
      {1, _} = removed -> {:ok, removed}
      other -> other
    end
  end

  # Handle member search for autocomplete - use provided live_select_id
  defp handle_member_search(search, live_select_id, socket) when byte_size(search) >= 2 do
    # avoid suggesting blocking oneself when searching in a silence/ghost/block circle
    exclude_id =
      if e(assigns(socket), :circle_type, nil) in [:silence, :ghost, :block],
        do: current_user_id(socket)

    search_results =
      do_results_for_multiselect(search, local_only: e(assigns(socket), :local_only, false))
      |> Enum.reject(fn {_name, %{id: id}} -> !is_nil(exclude_id) and id == exclude_id end)

    maybe_send_update(LiveSelect.Component, live_select_id, options: search_results)
    {:noreply, socket}
  end

  defp handle_member_search(_search, _live_select_id, socket) do
    {:noreply, socket}
  end

  # Decode selected member from LiveSelect JSON string (single mode)
  defp decode_selected_member(json_string) when is_binary(json_string) do
    decode_single_member(json_string)
  end

  defp decode_selected_member(_), do: nil

  defp decode_single_member(json_string) when is_binary(json_string) do
    case Jason.decode(json_string) do
      {:ok, data} -> format_decoded_member(data)
      {:error, _} -> nil
    end
  end

  defp decode_single_member(data) when is_map(data) do
    format_decoded_member(data)
  end

  defp decode_single_member(_), do: nil

  defp format_decoded_member(data) do
    %{
      id: data["id"] || data[:id],
      username: data["username"] || data[:username],
      name: data["name"] || data[:name] || "Unnamed",
      icon: data["icon"] || data[:icon],
      type: data["type"] || data[:type] || "user",
      field: data["field"] || data[:field]
    }
  end

  def do_results_for_multiselect(search, opts \\ []) do
    Bonfire.Common.Utils.maybe_apply(
      Bonfire.Me.Users,
      :search,
      [search, opts]
    )
    |> Enum.map(fn
      %Needle.Pointer{activity: %{object: user}} -> user
      other -> other
    end)
    |> Bonfire.UI.Boundaries.SetBoundariesLive.results_for_multiselect()
    |> debug("results_for_multiselect")
  end

  # def f(%{edge: %{object: %{profile: _} = user}}), do: user
  # def f(%{edge: %{subject: %{profile: _} = user}}), do: user
  # def f(user), do: user
end
