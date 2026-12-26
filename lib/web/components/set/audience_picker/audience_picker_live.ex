defmodule Bonfire.UI.Boundaries.AudiencePickerLive do
  @moduledoc """
  The composer's "Post in" (`:destination`: the profile, or a joined group with its topics under it) and "Visible to" (`:visibility`, searchable once the list is long) menus. Like the user menu's profile switcher, nothing is queried on render: the trigger pushes `load` when the menu is opened. The audiences are kept after that, the groups are asked for again.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  @group_limit 20
  # up to this many choices are read faster than searched
  @search_above 8

  slot default
  prop to_circles, :list, default: []

  # `:destination` picks where to post (profile or a joined group), `:visibility` who can see a personal post
  prop mode, :atom, required: true, values: [:destination, :visibility]
  prop to_boundaries, :any, default: []
  prop exclude_circles, :list, default: []
  prop verb_permissions, :map, default: %{}
  prop context_group, :any, default: nil
  prop event_target, :any, default: "#smart_input"

  # nil until the menu is first opened
  data audiences, :list, default: nil
  data my_circles, :list, default: nil
  # on everything on offer when the menu was opened, before any search
  data searchable?, :boolean, default: false
  data search_term, :string, default: ""
  data options, :list, default: []
  data circles, :list, default: []
  data groups, :list, default: []
  # `%{group_id => topics}`, without the groups that have none
  data topics, :map, default: %{}
  data groups_page, :any, default: nil

  # at every opening: the composer outlives page changes, so groups can be joined, created or left in the meantime
  def handle_event("load", _params, %{assigns: %{mode: :destination}} = socket),
    do: {:noreply, socket |> assign(audiences: [], groups: [], topics: %{}) |> load_groups(nil)}

  def handle_event("load", _params, %{assigns: %{audiences: nil}} = socket) do
    presets =
      for slug <- Bonfire.Boundaries.Presets.preset_order(),
          do: {slug, Bonfire.Boundaries.Presets.for_preset(slug)}

    current_user_id = current_user_id(socket)
    audiences = presets ++ Bonfire.Boundaries.LiveHandler.my_acls(current_user_id)

    my_circles =
      if current_user_id,
        do:
          Bonfire.Boundaries.Circles.list_my_for_sidebar(current_user(socket),
            exclude_stereotypes: true
          ),
        else: []

    {:noreply,
     socket
     |> assign(
       audiences: audiences,
       my_circles: my_circles,
       searchable?: length(audiences) + length(my_circles) > @search_above
     )
     |> search("")}
  end

  def handle_event("load", _params, socket), do: {:noreply, socket}

  # from `LoadMoreLive`, at the end of the groups
  def handle_event("load_more", %{"after" => cursor}, socket),
    do: {:noreply, load_groups(socket, cursor)}

  def handle_event("search", %{"search" => term}, socket), do: {:noreply, search(socket, term)}

  @doc "The name an audience is listed, and searched, by."
  def audience_name(meta), do: e(meta, :label, nil) || e(meta, :name, "")

  @doc "Whether a circle is among the composer's `to_circles` (entries may be `{circle, role}` or bare circles)."
  def circle_selected?(to_circles, circle_id) do
    Enum.any?(to_circles || [], fn
      {selected, _role} -> id(selected) == circle_id
      selected -> id(selected) == circle_id
    end)
  end

  @doc "Whether the composer's group context is narrowed to one of the group's topics."
  def topic_selected?(%{id: id, group_id: group_id}) when is_binary(group_id), do: id != group_id
  def topic_selected?(_), do: false

  @doc "The groups to list: the one being posted in comes first when it isn't among the loaded ones (it is further down, or not joined), so that the menu always shows the current choice."
  def listed_groups(groups, context_group) do
    case e(context_group, :group, nil) do
      nil -> groups
      group -> if Enum.any?(groups, &(id(&1) == id(group))), do: groups, else: [group | groups]
    end
  end

  @doc "A group's topics; those of the group being posted in come with it, when it isn't among the loaded ones."
  def group_topics(group, topics, context_group) do
    cond do
      loaded = topics[id(group)] -> loaded
      e(context_group, :group_id, nil) == id(group) -> e(context_group, :topics, [])
      true -> []
    end
  end

  @doc "Whether a group shows its tile rather than its uploaded image, as in the sidebar: when it picked an icon, or is marked sensitive (too small here to blur and reveal)."
  def avatar_as_tile?(group) do
    maybe_apply(Bonfire.Classify.Categories, :sensitive?, [group], fallback_return: false) or
      not is_nil(Bonfire.UI.Common.NavTileLive.picked_icon(group))
  end

  def category_name(category) do
    maybe_apply(Bonfire.Classify.Web.Preview.CategoryLive, :name, [category, l("Group")],
      fallback_return: l("Group")
    )
  end

  # the next page of the joined groups the user may post in, with their topics in one more query
  defp load_groups(socket, cursor) do
    current_user = current_user(socket)
    categories = maybe_module(Bonfire.Classify.Categories, socket)

    if current_user && categories do
      page =
        categories.list_joined_groups(current_user,
          verbs: [:create],
          pagination: %{limit: @group_limit, after: cursor}
        )

      groups = e(page, :edges, [])

      topics =
        groups
        |> categories.list_topics_for_groups(current_user: current_user, verbs: [:create])
        # newest first, as the groups
        |> Map.new(fn {group_id, topics} -> {group_id, Enum.sort_by(topics, &id/1, :desc)} end)

      assign(socket,
        groups: socket.assigns.groups ++ groups,
        topics: Map.merge(socket.assigns.topics, topics),
        groups_page: e(page, :page_info, nil)
      )
    else
      socket
    end
  end

  # filters the loaded audiences and circles by name
  defp search(socket, term) do
    term = String.trim(term)
    needle = String.downcase(term)
    matches? = &(&1 |> String.downcase() |> String.contains?(needle))

    assign(socket,
      search_term: term,
      options:
        Enum.filter(socket.assigns.audiences || [], fn {_id, meta} ->
          matches?.(audience_name(meta))
        end),
      circles: Enum.filter(socket.assigns.my_circles || [], &matches?.(e(&1, :named, :name, "")))
    )
  end
end
