defmodule Bonfire.UI.Boundaries.PostInPictureLive do
  @moduledoc "A group's picture in the composer's \"Post in\" button and menu, chosen as in the sidebar (see `Bonfire.UI.Boundaries.AudiencePickerLive.avatar_as_tile?/1`)."
  use Bonfire.UI.Common.Web, :stateless_component

  prop group, :any, required: true
end
