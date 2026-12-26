defmodule Bonfire.UI.Boundaries.PostInGroupLive do
  @moduledoc "A group in the composer's \"Post in\" menu. Its row, and each of its topics', is a choice; the arrow beside it only shows or hides the topics, which are open from the start for the group being posted in."
  use Bonfire.UI.Common.Web, :stateless_component

  prop id, :string, required: true
  prop group, :any, required: true
  prop name, :string, required: true
  prop topics, :list, default: []
  prop context_group, :any, default: nil
  prop event_target, :any, default: nil
end
