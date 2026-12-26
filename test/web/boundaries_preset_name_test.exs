# SPDX-License-Identifier: AGPL-3.0-only
defmodule Bonfire.UI.Boundaries.BoundariesPresetNameTest do
  use Bonfire.UI.Boundaries.ConnCase, async: true
  @moduletag :ui

  alias Bonfire.UI.Boundaries.BoundariesPresetNameLive

  test "Follows has the same icon in every language" do
    for {locale, name} <- [{"en", "Follows"}, {"fr", "Suivis"}] do
      Bonfire.Common.Localise.put_locale(locale)

      html =
        render_component(&BoundariesPresetNameLive.render/1, %{
          to_boundaries: [{Faker.UUID.v4(), name}],
          __context__: %{}
        })

      assert html =~ name
      assert html =~ "ph:eye-duotone", "no eye for #{name} in #{locale}"
    end
  end
end
