defmodule Bonfire.UI.Boundaries.LimitOrBlockLive do
  @moduledoc """
  The one dialog to silence, ghost or block someone (or their instance): what each does is said next to the choice, the ones already applied are marked and can be undone, and what a moderator can do for a group or the whole instance is folded under the person's own choice.

  Each type has its own form, and CSS shows the one for the selected radio. So the button pressed is always the one for the choice shown, which a form filled in by the server after each choice couldn't promise on a slow connection.

  Rendered in a modal's slot, so the block statuses are looked up only once it opens.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  import Bonfire.Boundaries.Integration, only: [is_local?: 2]

  alias Bonfire.UI.Boundaries.BlockButtonLive
  alias Bonfire.UI.Boundaries.BlockOwnLive

  @types [:silence, :ghost, :block]

  prop object, :any, required: true
  prop label, :string, default: nil
  @doc "`nil` when not known, then looked up here"
  prop is_local_user, :any, default: nil

  prop is_instance, :boolean, default: false

  @doc "The group to act in, see `BlockButtonLive`"
  prop scope, :any, default: nil

  def render(assigns) do
    context = assigns[:__context__]
    object = assigns[:object]
    # looked up once here, rather than for each status below
    listed = on_lists_as(object, assigns[:is_instance])

    own = statuses(listed, current_user(context))
    may_instance_wide? = Bonfire.Boundaries.can?(context, :block, :instance_wide) == true
    instance_wide = if may_instance_wide?, do: statuses(listed, :instance_wide), else: %{}

    group_types =
      Enum.filter(@types, &BlockButtonLive.group_block_offered?(assigns[:scope], context, &1))

    in_group = if group_types != [], do: statuses(listed, assigns[:scope]), else: %{}

    assigns
    |> assign(
      types: @types,
      own: own,
      selected: selected(own),
      is_local_user: local_user?(assigns[:is_local_user], object),
      may_instance_wide?: may_instance_wide?,
      instance_wide: instance_wide,
      group_types: group_types,
      # a group's block is lifted if either half was there
      in_group: Map.put(in_group, :block, in_group[:silence] || in_group[:ghost] || false)
    )
    |> render_sface()
  end

  # taking someone from here for remote would offer to tell an instance that isn't there
  defp local_user?(nil, object), do: is_local?(object, preload_if_needed: true) == true
  defp local_user?(is_local_user, _object), do: is_local_user == true

  # the menu has only the instance's id
  defp on_lists_as(id, true) when is_binary(id) do
    case maybe_apply(Bonfire.Federate.ActivityPub.Instances, :get, [id]) do
      {:ok, peer} -> BlockButtonLive.on_lists_as(peer)
      _ -> id
    end
  end

  defp on_lists_as(object, _is_instance), do: BlockButtonLive.on_lists_as(object)

  defp statuses(object, blocker) do
    silence = BlockButtonLive.active?(object, :silence, blocker)
    ghost = BlockButtonLive.active?(object, :ghost, blocker)

    %{silence: silence, ghost: ghost, block: silence and ghost}
  end

  @doc """
  The type to start on: the one already applied, else a block.

  ## Examples

      iex> selected(%{silence: true, ghost: false, block: false})
      :silence

      iex> selected(%{silence: true, ghost: true, block: true})
      :block

      iex> selected(%{silence: false, ghost: false, block: false})
      :block
  """
  def selected(%{block: false, silence: true}), do: :silence
  def selected(%{block: false, ghost: true}), do: :ghost
  def selected(_), do: :block

  @doc "The classes showing a type's part only while its radio is selected. Written out in full, as Tailwind only generates the classes it can read in the source."
  def shown_if_selected(:silence),
    do: "hidden group-has-[input[value=silence]:checked]/limit:block"

  def shown_if_selected(:ghost), do: "hidden group-has-[input[value=ghost]:checked]/limit:block"
  def shown_if_selected(:block), do: "hidden group-has-[input[value=block]:checked]/limit:block"
end
