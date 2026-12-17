defmodule Bonfire.UI.Boundaries.BlocksLive do
  use Bonfire.UI.Common.Web, :stateful_component
  # alias Bonfire.Boundaries.Integration

  prop selected_tab, :any
  prop name, :string, default: nil
  prop title, :string, default: nil
  prop blocks, :list, default: []
  prop page_info, :any
  prop scope, :any, default: nil

  @doc "What being on the list means, shown above it."
  def description(:silence, :instance_wide),
    do:
      l(
        "Nobody on this instance sees posts, mentions or messages from the people and instances here."
      )

  def description(:ghost, :instance_wide),
    do:
      l(
        "The people and instances here can't follow anyone on this instance or see what is shared privately."
      )

  def description(:block, :instance_wide),
    do: l("The people and instances here are both silenced and ghosted for everyone here.")

  def description(:silence, _),
    do: l("You don't see posts, mentions or messages from the people and instances here.")

  def description(:ghost, _),
    do: l("The people and instances here can't follow you or see what you share privately.")

  def description(:block, _),
    do: l("The people and instances here are both silenced and ghosted.")

  def update(assigns, socket) do
    context = assigns[:__context__] || assigns(socket)[:__context__]
    current_user = current_user(context)
    tab = e(assigns, :selected_tab, nil)

    scope = e(assigns, :scope, nil)
    # |> debug("scope")

    read_only =
      (scope == :instance_wide and
         Bonfire.Boundaries.can?(context, :block, :instance) != true)
      |> debug("read_only?")

    block_type =
      cond do
        tab == "ghosted" -> :ghost
        tab == "blocked" -> :block
        true -> :silence
      end

    circles = block_circles(block_type, scope, current_user)

    {circle, blocked_circle_ids} =
      if tab == "blocked" do
        # For blocked tab: pass both circle IDs for server-side intersection query
        circle_ids =
          circles
          |> Enum.map(&id/1)
          |> Enum.reject(&is_nil/1)
          |> debug("blocked_circle_ids")

        {List.first(circles), circle_ids}
      else
        {List.first(circles), nil}
      end

    # |> debug("ccircle")

    # circle = Bonfire.Boundaries.Blocks.list(block_type, scope || current_user)

    # blocks = e(circle, :encircles, [])

    # |> debug

    # blocks = for block <- blocks, do: %{activity:
    #   block
    #   |> Map.put(:verb, %{verb: block_type})
    #   |> Map.put(:object, e(block, :subject, nil))
    #   |> Map.put(:subject, e(block, :caretaker, nil))
    # } #|> debug

    {:ok,
     socket
     |> assign(assigns)
     |> assign(
       # user or instance-wide?
       scope: scope,
       page: tab,
       selected_tab: tab,
       read_only: read_only,
       block_type: block_type,
       # Keep title so it can be passed to child components
       title: e(assigns, :title, nil),
       #  current_user: current_user,
       circle: if(is_map(circle), do: circle),
       circle_id: id(circle),
       # For blocked tab: pass circle IDs for server-side intersection query
       blocked_circle_ids: blocked_circle_ids,
       other_half_circle_ids: other_half_circle_ids(block_type, scope, current_user)
       #  circle: circle
       #  blocks: blocks

       # page_info: e(q, :page_info, [])
     )}
  end

  # without preloading encircles (lighter than `Blocks.list/2`)
  defp block_circles(block_type, :instance_wide, _current_user),
    do: Bonfire.Boundaries.Blocks.instance_wide_circles(block_type)

  defp block_circles(block_type, scope, current_user),
    do: Bonfire.Boundaries.Blocks.user_block_circles(scope || current_user, block_type)

  # a block is a silence and a ghost, so someone blocked is in both of those lists: the circles of the other half tell them apart there
  defp other_half_circle_ids(:silence, scope, current_user),
    do: :ghost |> block_circles(scope, current_user) |> uids()

  defp other_half_circle_ids(:ghost, scope, current_user),
    do: :silence |> block_circles(scope, current_user) |> uids()

  defp other_half_circle_ids(_, _, _), do: []
end
