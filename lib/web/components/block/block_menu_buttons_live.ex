defmodule Bonfire.UI.Boundaries.BlockMenuButtonsLive do
  use Bonfire.UI.Common.Web, :stateless_component
  import Bonfire.Boundaries.Integration

  prop object, :any, default: nil
  prop hide_object, :any, default: nil
  prop parent_id, :string, default: nil
  prop peered, :any, default: nil
  prop permalink, :string, default: nil
  prop with_icon, :boolean, default: false
  prop open_btn_label, :string, default: nil

  # Label for the item about the person only (`open_btn_label` also applies to `hide_object`'s); nil keeps the default label
  prop block_btn_label, :string, default: nil
  prop extra_object_label, :string, default: nil
  prop scope, :any, default: nil

  def peered(object, peered) do
    (peered || e(object, :peered, nil) || e(object, :character, :peered, nil))
    |> debug()
  end

  @doc "Whether they have their account here, or `nil` when that isn't known without a query, for the dialog to look up once it opens. A bare id says nothing about it, while `is_local?/2` takes one for local."
  def known_local?(object, nil) when is_binary(object), do: nil
  def known_local?(object, peered), do: is_local?(peered || object, preload_if_needed: false)
end
