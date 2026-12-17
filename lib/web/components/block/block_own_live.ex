defmodule Bonfire.UI.Boundaries.BlockOwnLive do
  @moduledoc """
  What silencing, ghosting or blocking someone does for the person choosing it, and the button that does or undoes it. Shown in `LimitOrBlockLive` (one per type) and in `BlockButtonLive` (one type).
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop object, :any, required: true
  prop type, :atom, required: true, values: [:silence, :ghost, :block]
  prop label, :string, default: nil

  @doc "Whether this type is already applied, so the button undoes it"
  prop active, :boolean, default: false

  @doc "Whether the object is a whole instance rather than a person"
  prop is_instance, :boolean, default: false

  @doc "Whether to say in one sentence what the type does. Not needed where the choice itself says it"
  prop with_summary, :boolean, default: true

  prop offer_unfollow_and_notify, :boolean, default: false

  @doc "The modal this is shown in, if it should offer to Cancel, which closes it."
  prop modal_id, :string, default: nil

  @doc "What the type does, in one sentence."
  def summary(type, is_instance \\ false)

  def summary(:silence, true),
    do: l("You won't see posts, mentions or messages from anyone there.")

  def summary(:ghost, true), do: l("Nobody there can follow you or see what you share privately.")
  def summary(:silence, _), do: l("You won't see their posts, mentions or messages.")
  def summary(:ghost, _), do: l("They can't follow you or see what you share privately.")
  def summary(:block, _), do: l("Both silence and ghost.")

  @doc "What is good to know before choosing the type: its limits, and whether it can be undone."
  def details(type, is_instance \\ false)

  def details(:silence, true) do
    [
      l("You will still be able to view profiles there or read posts using direct links."),
      l("You won't be able to follow anyone there."),
      l(
        "You will be able to undo this later but may not be able to see any activities you missed."
      )
    ]
  end

  def details(:ghost, true) do
    [
      l("People there may still be able to see things you post publicly."),
      l("You won't be able to @ mention or message anyone there."),
      l(
        "You will be able to undo this later but they may not be able to see any activities they missed."
      )
    ]
  end

  def details(:block, true) do
    [
      l("You and the people there won't be able to follow or message each other."),
      l("People there may still be able to see things you post publicly."),
      l("You will be able to undo this later, but you may both miss what was posted in between.")
    ]
  end

  def details(:silence, _) do
    [
      l("You will still be able to view their profile or read their posts using direct links."),
      l("You won't be able to follow them."),
      l(
        "You will be able to undo this later but may not be able to see any activities you missed."
      )
    ]
  end

  def details(:ghost, _) do
    [
      l("They may still be able to see things you post publicly."),
      l("You won't be able to @ mention or message them."),
      l(
        "You will be able to undo this later but they may not be able to see any activities they missed."
      )
    ]
  end

  def details(:block, _) do
    [
      l("You won't be able to follow or message each other."),
      l("They may still be able to see things you post publicly."),
      l("You will be able to undo this later, but you may both miss what was posted in between.")
    ]
  end

  @doc "What undoing the type does, in one sentence."
  def undo_description(:silence, name),
    do:
      l("By unsilencing %{user_or_instance_name}, you will see things they publish again.",
        user_or_instance_name: name
      )

  def undo_description(:ghost, name),
    do:
      l("By unghosting %{user_or_instance_name}, they will see things you publish again.",
        user_or_instance_name: name
      )

  def undo_description(:block, name),
    do:
      l(
        "By unblocking %{user_or_instance_name}, you will be able to interact together with them.",
        user_or_instance_name: name
      )

  @doc "The button that applies the type."
  def action(:silence), do: l("Silence")
  def action(:ghost), do: l("Ghost")
  def action(:block), do: l("Block")

  @doc "The button that undoes the type."
  def undo_action(:silence), do: l("Unsilence")
  def undo_action(:ghost), do: l("Unghost")
  def undo_action(:block), do: l("Unblock")
end
