defmodule Bonfire.UI.Boundaries.AclLive do
  use Bonfire.UI.Common.Web, :stateful_component

  Bonfire.Common.Settings.declare_settings_category(:privacy_instance_permissions,
    name: l("Instance permissions"),
    parent: :boundaries_section,
    link: "/settings/instance/boundaries/acl",
    scopes: [:instance],
    order: 12,
    access: [edit: :grant]
  )

  alias Bonfire.Boundaries.Acls
  alias Bonfire.Boundaries.Controlleds
  alias Bonfire.Boundaries.Grants
  alias Bonfire.Boundaries.LiveHandler
  alias Bonfire.UI.Boundaries.PerActionDefaultsLive
  alias Bonfire.UI.Boundaries.SetBoundariesLive
  # alias Bonfire.Boundaries.Integration

  Settings.declare_instance_tab(:acl, access: [edit: :grant])

  prop acl_id, :string, default: nil
  prop edit_circle_id, :string, default: nil
  prop parent_back, :any, default: nil
  prop columns, :integer, default: 1
  prop selected_tab, :any, default: nil
  prop section, :any, default: nil
  prop setting_boundaries, :atom, default: nil
  prop scope, :any, default: nil
  prop usage, :any, default: :all
  prop type, :atom, default: nil
  prop title, :string, default: nil
  prop description, :string, default: nil
  prop show_general_boundary, :boolean, default: false
  prop object_id, :string, default: nil
  prop to_boundaries, :any, default: nil
  prop to_circles, :list, default: []
  prop exclude_circles, :list, default: []

  def update(assigns, %{assigns: %{loaded: true}} = socket) do
    params = e(assigns, :__context__, :current_params, %{})

    {:ok,
     socket
     |> assign(keep_changed_audience(assigns))
     |> assign(section: e(params, "section", "permissions"))}
  end

  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)

    current_user = current_user(assigns(socket))
    params = e(assigns(socket), :__context__, :current_params, %{})

    # when editing an object's boundary, the page's `id` param is the object's, not a boundary's
    acl_id =
      e(assigns(socket), :acl_id, nil) ||
        if(is_nil(e(assigns(socket), :object_id, nil)), do: e(params, "id", nil))

    scope = e(assigns(socket), :scope, nil)

    scope_type = Types.object_type(scope) || scope

    # note: Verbs only needed if doing custom permissions rather than using roles
    # verbs = Bonfire.Boundaries.Verbs.list(:db, :id)
    # verbs =
    #   if scope != :instance do
    #     # filter out instance-related roles (to show only content related ones)
    #
    #     instance_verbs =
    #       Bonfire.Boundaries.Verbs.list(:instance, :id)
    #       |> debug

    #     verbs
    #     |> Enum.reject(&(elem(&1, 0) in instance_verbs))
    #     |> debug
    #   else
    #     verbs
    #   end

    # global_circles = Bonfire.Boundaries.Scaffold.Instance.global_circles()

    {:ok,
     socket
     |> assign(
       scope_type: scope_type,
       section: e(params, "section", "permissions"),
       acl_id: acl_id,
       my_circles:
         assigns(socket)[:my_circles] ||
           (warn("my_circles should be preloaded at top level") &&
              Bonfire.UI.Boundaries.CustomizeBoundaryLive.fetch_my_circles_with_global(
                current_user
              )),
       settings_section_title: "View boundary preset",
       settings_section_description: l("Create and manage your boundary preset."),
       selected_tab: "acls"
     )
     |> assign_updated()}
  end

  # once an object's editor is open, the audience picked in it is the current one, not what the parent was rendered with
  defp keep_changed_audience(%{object_id: object_id} = assigns) when is_binary(object_id),
    do: Map.delete(assigns, :to_boundaries)

  defp keep_changed_audience(assigns), do: assigns

  def assign_updated(socket, force? \\ false) do
    acl_id = e(assigns(socket), :acl_id, nil)
    object_id = e(assigns(socket), :object_id, nil)

    cond do
      not is_nil(acl_id) or is_nil(object_id) ->
        assign_loaded_acl(socket, acl_id, force?)

      # only after a change, which may have created it: on opening, the parent already looked
      acl = force? && object_acl(object_id) ->
        socket
        |> assign(acl_id: id(acl), acl: acl)
        |> assign_loaded_acl(id(acl), force?)

      true ->
        assign_object_without_acl(socket, object_id)
    end
  end

  defp object_acl(object_id) do
    case Acls.get_object_custom_acl(object_id) do
      {:ok, acl} -> acl
      _ -> nil
    end
  end

  # nothing to load: `Acls.acl_to_grant_on/3` creates the object's own ACL when a grant is first changed
  defp assign_object_without_acl(socket, object_id) do
    assign_acl_data(socket, nil, %{}, !may_edit_object?(socket, object_id))
  end

  # Only for the presets with a general audience: under others (eg. "mentions"), allowing an action gives it to everyone.
  defp may_edit_object?(socket, object_id) do
    SetBoundariesLive.boundaries_to_preset_name(e(assigns(socket), :to_boundaries, nil)) in [
      "public",
      "local"
    ] and Controlleds.may_configure?(current_user(socket), object_id)
  end

  defp assign_loaded_acl(socket, acl_id, force?) do
    current_user = current_user(socket)

    case load_acl(socket, acl_id, current_user, force?) do
      {:ok, acl} ->
        read_only = should_be_read_only?(acl, socket)
        maybe_send_page_updates(socket, acl, acl_id, read_only)

        acl_subject_verb_grants = Grants.subject_verb_grants(e(acl, :grants, []))
        debug(acl_subject_verb_grants, "Processed acl_subject_verb_grants")

        assign_acl_data(socket, acl, acl_subject_verb_grants, read_only)

      {:error, reason} ->
        error(reason, "Failed to load ACL")

        socket
        |> assign(
          acl: nil,
          acl_subject_verb_grants: [],
          read_only: true
        )
        |> assign_error(l("Could not load boundary"))
    end
  end

  # Load ACL with caching and preloading
  defp load_acl(socket, acl_id, current_user, force?) do
    cached_acl = e(assigns(socket), :acl, nil)

    # Use cached ACL if it matches the requested ID, otherwise fetch fresh
    acl_result =
      if id(cached_acl) == acl_id do
        {:ok, cached_acl}
      else
        Acls.get_for_caretaker(acl_id, current_user)
      end

    case acl_result do
      {:ok, acl} ->
        preloaded_acl =
          acl
          |> repo().maybe_preload(
            [
              grants: [
                :verb,
                subject: [:named, :profile, :character, stereotyped: [:named]]
              ]
            ],
            force: force?
          )

        {:ok, preloaded_acl}

      error ->
        error
    end
  end

  # Determine if ACL should be read-only
  defp should_be_read_only?(acl, socket) do
    can_grant_instance? =
      Bonfire.Boundaries.can?(assigns(socket)[:__context__], :grant, :instance)

    is_stereotyped? = Acls.is_stereotyped?(acl)

    #  (!Acls.is_object_custom?(acl) and
    cond do
      can_grant_instance? and id(acl) == Bonfire.Boundaries.Scaffold.Instance.instance_acl() ->
        false

      Acls.is_built_in?(acl) ->
        true

      # an object's own ACL has a stereotype too, but isn't shared: before the admin clause, as admins follow the same rule here
      Acls.is_object_custom?(acl) and not is_nil(e(assigns(socket), :object_id, nil)) ->
        !may_edit_object?(socket, e(assigns(socket), :object_id, nil))

      can_grant_instance? and is_stereotyped? ->
        false

      is_stereotyped? ->
        true

      # Bonfire.Boundaries.can?(assigns(socket)[:__context__], :grant, acl) -> false
      # TODO: should not default to editable
      true ->
        false
        # true -> true
    end
  end

  # Send page updates if conditions are met
  defp maybe_send_page_updates(socket, acl, acl_id, read_only) do
    if !e(assigns(socket), :setting_boundaries, nil) and
         e(assigns(socket), :scope_type, nil) not in [:group, Bonfire.Classify.Category] do
      send_self(
        back: true,
        page_title:
          e(assigns(socket), :title, nil) || e(acl, :named, :name, nil) ||
            e(acl, :stereotyped, :named, :name, nil),
        acl: acl,
        page_header_aside: page_header_aside(socket, acl, acl_id, read_only)
      )
    end
  end

  defp page_header_aside(socket, acl, acl_id, read_only) do
    if e(assigns(socket), :usage, nil) == :ops do
      []
    else
      [
        {Bonfire.UI.Boundaries.EditAclButtonLive,
         [
           acl: acl,
           read_only: read_only,
           acl_id: acl_id
         ]}
      ]
    end
  end

  # Assign ACL data to socket
  defp assign_acl_data(socket, acl, acl_subject_verb_grants, read_only) do
    socket
    |> assign(
      loaded: true,
      settings_section_title: "View " <> e(acl, :named, :name, "") <> " boundary",
      acl: acl,
      acl_subject_verb_grants: acl_subject_verb_grants,
      read_only: read_only
    )
  end

  def handle_event("live_select_change", %{"id" => live_select_id, "text" => search}, socket)
      when is_binary(search) and byte_size(search) >= 2 do
    search_results =
      Utils.maybe_apply(Bonfire.Me.Users, :search, [search])
      |> Enum.map(fn result ->
        user =
          case result do
            %Needle.Pointer{activity: %{object: user}} -> user
            other -> other
          end

        name = e(user, :profile, :name, nil) || e(user, :character, :username, l("Unnamed"))
        username = e(user, :character, :username, nil)
        display = if username, do: "#{name} (@#{username})", else: name
        {display, %{id: id(user), name: name}}
      end)

    maybe_send_update(LiveSelect.Component, live_select_id, options: search_results)
    {:noreply, socket}
  end

  def handle_event("live_select_change", _params, socket), do: {:noreply, socket}

  def handle_event(
        "change",
        %{
          "_target" => ["multi_select", "group_acl"],
          "multi_select" => %{"group_acl" => selected}
        },
        socket
      )
      when is_binary(selected) and selected != "" do
    case Jason.decode(selected) do
      {:ok, %{"id" => id, "name" => name}} ->
        add_to_acl(%{id: id, name: name}, socket)

      {:ok, %{"id" => id}} ->
        add_to_acl(id, socket)

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("change", _params, socket), do: {:noreply, socket}

  def handle_event("add_to_acl", %{"id" => id, "name" => name} = _attrs, socket) do
    subject = %{
      id: id,
      name: name
    }

    add_to_acl(subject, socket)
  end

  def handle_event("add_to_acl", %{"id" => id} = _attrs, socket) do
    add_to_acl(id, socket)
  end

  # the component's `read_only` is a server-side rule too, not only a hidden control
  def handle_event("edit_verb_value", _attrs, %{assigns: %{read_only: true}}),
    do: {:error, :not_permitted}

  def handle_event("edit_verb_value", %{"subject" => subjects} = _attrs, socket) do
    # debug(attrs)
    current_user = current_user_required!(socket)
    # acl = e(assigns(socket), :acl, nil)
    acl =
      Acls.acl_to_grant_on(
        e(assigns(socket), :acl, nil),
        e(assigns(socket), :object_id, nil),
        current_user
      )

    # verb_value = List.first(Map.values(subjects))
    grant =
      Enum.flat_map(subjects, fn {subject_id, verb_value} ->
        Enum.flat_map(verb_value, fn {verb, value} ->
          debug(acl, "#{subject_id} -- #{verb} = #{value}")

          [
            Grants.grant(subject_id, acl, verb, value, current_user: current_user)
          ]
        end)
      end)

    # |> debug("done")
    # Check results - handle multiple grants with mixed success/failure
    {successes, failures} =
      Enum.split_with(grant, fn
        {:ok, _} -> true
        _ -> false
      end)

    case {successes, failures} do
      {[], _} ->
        # All failed
        error(failures, "All permission updates failed")

        if Enum.any?(failures, &(&1 == {:error, :not_permitted})),
          do: {:error, :not_permitted},
          else: {:noreply, assign_error(socket, l("Could not edit permission"))}

      {_, []} ->
        # All succeeded
        debug(successes, "All permission updates succeeded")

        {
          :noreply,
          socket
          |> assign_flash(:info, l("Permission edited!"))
          |> assign_updated(true)
        }

      {_, _} ->
        # Mixed results
        debug({successes, failures}, "Mixed permission update results")

        {
          :noreply,
          socket
          |> assign_flash(:info, l("Some permissions edited successfully"))
          |> assign_updated(true)
        }
    end
  end

  def handle_event("edit_circle", %{"id" => id}, socket) do
    debug(id, "circle_edit")

    {:noreply, assign(socket, :edit_circle_id, id)}
  end

  # TODO
  def handle_event("back", _, socket) do
    {:noreply,
     assign(
       socket,
       edit_circle_id: nil,
       section: nil
     )}
  end

  def handle_event("change_acl_preset", %{"id" => preset_id} = params, socket) do
    debug(preset_id, "preset_id to apply")
    object_id = e(assigns(socket), :object_id, nil)
    current_user = current_user_required!(socket)

    if is_binary(object_id) do
      new_acl_ids =
        Bonfire.Boundaries.Presets.acls_from_preset_boundary_names(preset_id)
        |> Enum.map(&Acls.get_id!/1)

      # a refusal at either step is the answer, not a "Boundary updated!"
      with :ok <- remove_circle_exceptions(object_id, preset_id, socket),
           :ok <- remove_preset_acls(object_id, current_user),
           :ok <- add_acls_or_nothing(object_id, new_acl_ids, current_user) do
        {:noreply,
         socket
         |> assign(to_boundaries: [{preset_id, e(params, "name", preset_id)}])
         |> assign_flash(:info, l("Boundary updated!"))
         |> assign_updated(true)}
      else
        {:error, :not_permitted} = refused ->
          refused

        other ->
          error(other, "Could not update the boundary")
          {:noreply, assign_error(socket, l("Could not update boundary"))}
      end
    else
      {:noreply,
       socket
       |> assign_error(l("Could not update boundary: object not found"))}
    end
  end

  # circles let in under the previous audience (eg. with "Allow for some people") would keep their access under a narrower one, where the editor doesn't show them. Individual people keep theirs.
  defp remove_circle_exceptions(object_id, preset_id, socket) do
    if SetBoundariesLive.boundaries_to_preset_name(e(assigns(socket), :to_boundaries, nil)) ==
         preset_id do
      # the audience it already has: nothing is narrowed
      :ok
    else
      circle_ids = PerActionDefaultsLive.grantable_circle_ids(e(assigns(socket), :my_circles, []))

      Acls.list_object_custom_acls(object_id)
      |> Enum.find_value(:ok, fn acl ->
        case Grants.remove_allowed(circle_ids, acl, PerActionDefaultsLive.verbs(),
               current_user: current_user(socket)
             ) do
          {:error, _} = refused -> refused
          _ -> nil
        end
      end)
    end
  end

  # nothing to remove is fine, a refusal is not
  defp remove_preset_acls(object_id, current_user) do
    case Bonfire.Boundaries.Controlleds.list_preset_acl_ids_on_object(object_id)
         |> MapSet.to_list() do
      [] ->
        :ok

      acl_ids ->
        case Bonfire.Boundaries.Controlleds.remove_acls(object_id, acl_ids,
               current_user: current_user
             ) do
          {:error, _} = refused -> refused
          _ -> :ok
        end
    end
  end

  defp add_acls_or_nothing(_object_id, [], _current_user), do: :ok

  defp add_acls_or_nothing(object_id, acl_ids, current_user) do
    case Bonfire.Boundaries.Controlleds.add_acls(object_id, acl_ids, current_user: current_user) do
      {:error, _} = refused -> refused
      _ -> :ok
    end
  end

  def add_to_acl(id, socket) when is_binary(id) do
    add_to_acl(%{id: id}, socket)
  end

  def add_to_acl(subject, socket) do
    {:noreply, do_add_to_acl(subject, socket)}
  end

  defp do_add_to_acl(subject, socket) do
    id = uid(subject)
    subject_map = %{id => %{subject: subject, grants: nil}}

    socket
    |> assign(
      acl_subject_verb_grants:
        e(assigns(socket), :acl_subject_verb_grants, %{}) |> Map.merge(subject_map)
    )
    |> assign_flash(
      :info,
      l("Select a role (or custom permissions) to finish adding it to the boundary.")
    )
  end

  def remove_from_acl(subject, socket) do
    acl_id = uid!(e(assigns(socket), :acl, nil))

    with :ok <- check_may_edit(acl_id, socket) do
      do_remove_from_acl(subject, acl_id, socket)
    end
  end

  defp check_may_edit(acl, socket) do
    if e(assigns(socket), :read_only, nil) == true,
      do: {:error, :not_permitted},
      else: Acls.check_edit(acl, current_user: current_user_required!(socket))
  end

  defp do_remove_from_acl(subject, acl_id, socket) do
    # may_edit was checked by `remove_from_acl/2`
    case Grants.do_remove_subject_from_acl(subject, [acl_id]) do
      {del, _} when is_integer(del) and del > 0 ->
        Bonfire.UI.Common.OpenModalLive.close()

        {:noreply,
         socket
         |> assign_flash(:info, l("Removed from boundary"))
         |> assign_updated(true)}

      {0, _} ->
        {:noreply, assign_flash(socket, :info, l("No permissions removed from boundary"))}

      {:error, reason} ->
        error(reason, "Failed to remove subject from ACL")
        {:noreply, assign_error(socket, l("Could not remove from boundary"))}
    end
  end

  def can(grants) do
    grants
    |> Enum.filter(fn {_, grant} -> e(grant, :value, nil) == true end)
    |> Enum.map(fn {_, grant} ->
      e(grant, :verb, :verb, nil) || e(grant, :verb, nil)
    end)

    # |> maybe_join(l "Can")
  end

  def cannot(grants) do
    grants
    # |> debug
    |> Enum.filter(fn {_, grant} ->
      is_map(grant) and Map.get(grant, :value, nil) == false
    end)
    |> Enum.map(fn {_, grant} ->
      e(grant, :verb, :verb, nil) || e(grant, :verb, nil)
    end)

    # |> maybe_join(l "Cannot")
  end

  def maybe_join(list, prefix) when is_list(list) and length(list) > 0 do
    prefix <> ": " <> Enum.join(list, ", ")
  end

  def maybe_join(_, _) do
    nil
  end

  def predefined_subjects(subjects) do
    Enum.map(subjects, fn s ->
      %{"value" => uid(s), "text" => LiveHandler.subject_name(s) || uid(s)}
    end)
    # |> Enum.join(", ")
    |> Jason.encode!()

    # |> debug()
    # [{"value":"good", "text":"The Good, the Bad and the Ugly"}, {"value":"matrix", "text":"The Matrix"}]
  end

  def circle_member_count(subject) do
    if Types.object_type(subject) == Bonfire.Data.AccessControl.Circle do
      Bonfire.Boundaries.Circles.count_members(id(subject))
    end
  end
end
