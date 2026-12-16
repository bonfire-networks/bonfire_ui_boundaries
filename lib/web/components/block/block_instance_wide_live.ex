defmodule Bonfire.UI.Boundaries.BlockInstanceWideLive do
  @moduledoc """
  The same silence, ghost or block for everyone on this instance, for those who may (the caller checks `can?(_, :block, :instance_wide)`). Shown in `LimitOrBlockLive` and `BlockButtonLive`.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop object, :any, required: true
  prop type, :atom, required: true, values: [:silence, :ghost, :block]
  prop label, :string, default: nil

  @doc "Whether this type is already applied instance-wide, so the button undoes it"
  prop active, :boolean, default: false

  @doc "Whether they have their account here: a block then also keeps them from signing in, so it reads as disabling them"
  prop is_local_user, :boolean, default: false

  @doc "What the button does, given whether the type is applied already, and whether they have their account here."
  def description(:silence, false, _, name),
    do:
      l("All local users will stop seeing %{user_or_instance_name} or their content.",
        user_or_instance_name: name
      )

  def description(:ghost, false, _, name),
    do:
      l(
        "You can enforce the ghost for all users of your instance. Prevent %{user_or_instance_name} from seeing or interacting with all local users",
        user_or_instance_name: name
      )

  def description(:block, false, true, name),
    do:
      l(
        "You can block %{user_or_instance_name} from signing in to the instance. If they have an account with several profiles this will prevent them from using any of them.",
        user_or_instance_name: name
      )

  def description(:block, false, _, name),
    do:
      l(
        "You can enforce the block for all users of your instance. All local users will stop interact with %{user_or_instance_name} or their content",
        user_or_instance_name: name
      )

  def description(:silence, true, _, name),
    do:
      l("Do you want to unsilence %{user_or_instance_name} instance-wide?",
        user_or_instance_name: name
      )

  def description(:ghost, true, _, name),
    do:
      l("Do you want to unghost %{user_or_instance_name} instance-wide?",
        user_or_instance_name: name
      )

  def description(:block, true, true, name),
    do:
      l(
        "Do you want to unblock and re-enable %{user_or_instance_name} so they can use the instance?",
        user_or_instance_name: name
      )

  def description(:block, true, _, name),
    do:
      l("Do you want to unblock %{user_or_instance_name} instance-wide?",
        user_or_instance_name: name
      )

  @doc "The button that applies the type, or undoes it if applied already."
  def action(:silence, false, _), do: l("Silence instance-wide")
  def action(:ghost, false, _), do: l("Ghost instance-wide")
  def action(:block, false, true), do: l("Disable this user")
  def action(:block, false, _), do: l("Block instance-wide")
  def action(:silence, true, _), do: l("Unsilence instance-wide")
  def action(:ghost, true, _), do: l("Unghost instance-wide")
  def action(:block, true, true), do: l("Re-enable user")
  def action(:block, true, _), do: l("Unblock instance-wide")
end
