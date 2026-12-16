defmodule Bonfire.UI.Boundaries.CirclePeopleLive do
  @moduledoc """
  The people on a circle's page: a first row to add someone, then one quiet row each. A follow button only for whoever the viewer didn't follow when the row was loaded, and × to remove, which leaves Undo in the row.

  Rendered by `Bonfire.UI.Boundaries.CircleMembersLive` (its `inline` prop), which holds the members and handles the events. The other lists it shows (blocks, allowlist, admins) keep their own rows.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.Boundaries.Circles.LiveHandler

  prop members, :map, default: %{}
  prop removed_id, :string, default: nil
  prop restored_id, :string, default: nil
  prop follow_states, :map, default: %{}
  prop may_add, :boolean, default: false
  prop may_remove, :boolean, default: false
  prop page_info, :any, default: nil
  prop event_target, :any, required: true
  prop parent_id, :string, default: nil
end
