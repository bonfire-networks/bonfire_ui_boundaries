defmodule Bonfire.UI.Boundaries.BlockButtonLive do
  use Bonfire.UI.Common.Web, :stateless_component
  import Bonfire.Boundaries.Integration

  # TODO: make stateful and preload block status?

  prop object, :any
  prop is_local_user, :any, default: nil

  # the group to act in, as a struct loaded with its `character: [:peered]` (`:with_parent` does), for the "In the group" section
  prop scope, :any, default: nil
  prop type, :atom, default: :block
  prop my_block, :any, default: nil

  prop only_admin, :boolean, default: false
  prop only_user, :boolean, default: false

  # visual
  prop parent_id, :any, default: nil
  prop with_icon, :boolean, default: false
  prop icon_class, :css_class, default: nil
  prop hide_text, :boolean, default: false
  prop class, :css_class
  prop label, :string, default: nil
  prop open_btn_label, :string, default: nil
  prop title, :string, default: nil

  @doc """
  Whether to offer the group's own ghost, silence or block ("In the group") of this `type`: to someone who may moderate the group. A silence or block by a moderator here of a group hosted elsewhere is a request to its instance, which reads it as a ban, so it is offered. A ghost is not, for now: that instance would read it as a silence too (the group federation plan, "Group bans and removals", ⑦). The moderator's own ghost, silence and block are unaffected.
  """
  def group_block_offered?(%{id: _} = scope, context, type) do
    Bonfire.Boundaries.can?(context, :mediate, scope) == true and
      not (type == :ghost and is_local?(scope) != true)
  end

  def group_block_offered?(_scope, _context, _type), do: false

  @doc "Whether `blocker` (a person, a group, or `:instance_wide`) has `type` on the object, so whether they can undo it. A block is both halves. Not `Blocks.is_blocked?/3` for a person or a group, as that also says yes to an instance-wide one, which isn't theirs to undo."
  def active?(object, :block, blocker),
    do: active?(object, :silence, blocker) and active?(object, :ghost, blocker)

  def active?(object, type, :instance_wide),
    do: Bonfire.Boundaries.Blocks.is_blocked?(on_lists_as(object), type, :instance_wide) == true

  def active?(_object, _type, nil), do: false

  def active?(object, type, blocker),
    do:
      Bonfire.Boundaries.Circles.is_encircled_by?(
        on_lists_as(object),
        Bonfire.Boundaries.Blocks.user_block_circles(blocker, type)
      ) == true

  @doc "What stands for the object on block lists: for an instance its circle, as `Blocks.block/3` puts that there rather than the `Peer`."
  # not matched as `%Peer{}`, since this extension doesn't depend on the one defining it
  def on_lists_as(%{__struct__: schema, display_hostname: host} = peer)
      when schema == Bonfire.Data.ActivityPub.Peer do
    case maybe_apply(Bonfire.Federate.ActivityPub.Instances, :get_instance_circle, [host]) do
      {:ok, circle} -> circle
      # without a circle it was never blocked
      _ -> peer
    end
  end

  def on_lists_as(object), do: object

  @doc "Whether the group has `type` on the object. For a block either half is enough, as lifting it lifts whichever is there."
  def group_active?(object, :block, group),
    do: group_active?(object, :silence, group) or group_active?(object, :ghost, group)

  def group_active?(object, type, group), do: active?(object, type, group)

  @doc "Whether the object is a whole instance rather than a person."
  def instance?(object), do: Types.object_type(object) == Bonfire.Data.ActivityPub.Peer

  def render(assigns) do
    assigns
    # Whether to offer `also_unfollow_and_notify`. Only for a remote PERSON, matching the same two conditions `Blocks.maybe_federate_block/3` applies, so the checkbox never promises something the context will decline to do:
    #
    # not local, because both halves exist to reach the case our own boundaries cannot, which is their server's shared inbox still delivering a post it received for someone else on that host. For a local person the boundary already stops it and there is nobody to notify.
    #
    # not an instance, because a follow is between people and a `Block` names an actor. Blocking a host is local policy with nothing to sever and nobody to tell.
    |> assign_new(:offer_unfollow_and_notify?, fn ->
      remote? =
        if is_nil(assigns[:is_local_user]),
          do: is_local?(assigns[:object]) != true,
          else: assigns[:is_local_user] != true

      remote? and not instance?(assigns[:object])
    end)
    |> assign_new(:type_display, fn ->
      case assigns[:type] do
        :block -> l("Block")
        :silence -> l("Silence")
        :ghost -> l("Ghost")
        :hide -> l("Hide")
        :lock -> l("Lock or unlock")
        type -> type
      end
    end)
    |> assign_new(:action_label, fn ->
      # Use a full-phrase msgid per action type (verb baked in) so translators can
      # reorder verb and name — e.g. German "%{user_or_instance_name} ghosten".
      # Composing a separately-translated verb into "%{type} %{name}" can't be reordered.
      name = assigns[:label]

      case assigns[:type] do
        :block -> l("Block %{user_or_instance_name}", user_or_instance_name: name)
        :silence -> l("Silence %{user_or_instance_name}", user_or_instance_name: name)
        :ghost -> l("Ghost %{user_or_instance_name}", user_or_instance_name: name)
        :hide -> l("Hide %{user_or_instance_name}", user_or_instance_name: name)
        :lock -> l("Lock or unlock discussion")
        _ -> name
      end
    end)
    |> assign(
      :can_instance_wide?,
      # TODO: optimise so it doesn't make a query every time
      Bonfire.Boundaries.can?(assigns[:__context__], :block, :instance_wide)
    )
    |> render_sface()
  end
end
