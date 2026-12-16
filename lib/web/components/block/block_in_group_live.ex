defmodule Bonfire.UI.Boundaries.BlockInGroupLive do
  @moduledoc """
  The same silence, ghost or block on behalf of a group, for those who may moderate it: `Blocks.block/3` with `on_behalf_of:`, which checks the same. The caller checks `BlockButtonLive.group_block_offered?/3`. Shown in `LimitOrBlockLive` and `BlockButtonLive`.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop object, :any, required: true
  prop type, :atom, required: true, values: [:silence, :ghost, :block]
  prop label, :string, default: nil

  @doc "The group, as a struct loaded with its `character: [:peered]` (`:with_parent` does)"
  prop scope, :any, required: true

  @doc "Whether the group already has this type of block on them (for a block: either half), so the button lifts it"
  prop active, :boolean, default: false

  @doc "What the type means in the group."
  def description(:silence, name),
    do:
      l(
        "As a moderator, you can silence %{user_or_instance_name} in the group: they won't be able to post, reply or react in it, but can still read it.",
        user_or_instance_name: name
      )

  def description(:ghost, name),
    do:
      l(
        "As a moderator, you can ghost %{user_or_instance_name} from the group: they won't be able to see it, or take part in it.",
        user_or_instance_name: name
      )

  def description(:block, name),
    do:
      l(
        "As a moderator, you can block %{user_or_instance_name} from the group: they won't be able to see it, or take part in it.",
        user_or_instance_name: name
      )

  @doc "The button that applies the type in the group."
  def action(:silence), do: l("Silence in the group")
  def action(:ghost), do: l("Ghost from the group")
  def action(:block), do: l("Block from the group")

  @doc "The button that lifts the type in the group."
  def undo_action(:silence), do: l("Unsilence in the group")
  def undo_action(:ghost), do: l("Unghost from the group")
  def undo_action(:block), do: l("Unblock from the group")

  @doc "Which wording `BlockUnfollowNotifyLive` uses. A group's ghost alone sends nothing to other instances (they can't act on it), so its box is only the follower removal and says so."
  def unfollow_notify_type(:ghost), do: :group_ghost
  def unfollow_notify_type(:silence), do: :group_silence
  def unfollow_notify_type(:block), do: :group
end
