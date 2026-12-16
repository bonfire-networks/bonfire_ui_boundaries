defmodule Bonfire.UI.Boundaries.LimitOrBlockButtonLive do
  @moduledoc "The menu item that opens `LimitOrBlockLive` in a modal."
  use Bonfire.UI.Common.Web, :stateless_component

  prop object, :any, required: true
  prop label, :string, required: true
  prop open_btn_label, :string, default: nil
  @doc "`nil` when not known, then looked up once the dialog opens"
  prop is_local_user, :any, default: nil

  prop is_instance, :boolean, default: false
  prop scope, :any, default: nil
  prop parent_id, :any, default: nil
  prop with_icon, :boolean, default: false
  prop class, :css_class, default: "flex items-center w-full gap-3 text-sm text-error"
end
