defmodule Bonfire.UI.Boundaries.AclSubjectsPreviewLive do
  @moduledoc """
  Compact inline preview of a boundary preset's grant subjects: a count plus a
  small avatar group (people show their avatar, circles/named subjects show a
  fallback icon). Shared by the custom and system preset rows in `MyAclsLive`.
  """
  use Bonfire.UI.Common.Web, :stateless_component
  alias Bonfire.Common.Media
  alias Bonfire.Boundaries.Grants

  prop grants, :any, default: []
  # what the subjects are counted as, `:items` or `:audiences`
  prop counted_as, :atom, default: :items
  # tailwind colour class for the fallback (circle/named) subject icon
  prop accent_class, :string, default: "text-primary"

  @doc """
  The count of a preset's subjects, in words.

      iex> count_text(:audiences, 1)
      "1 audience"
      iex> count_text(:items, 3)
      "3 items"
  """
  def count_text(:audiences, count),
    do: lp("%{count} audience", "%{count} audiences", count, count: count)

  def count_text(_, count), do: lp("%{count} item", "%{count} items", count, count: count)
end
