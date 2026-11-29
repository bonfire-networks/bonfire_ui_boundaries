defmodule Bonfire.UI.Boundaries.CircleSettingsModuleTest do
  @moduledoc "An extension adds a section to a circle's settings (the circle's Manage view) by adopting `Bonfire.UI.Boundaries.CircleSettingsModule`; with no such module enabled, nothing is added."
  use Bonfire.UI.Boundaries.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.Boundaries.Circles
  alias Bonfire.UI.Boundaries.CircleSettingsModule
  alias Bonfire.UI.Boundaries.FakeCircleSettingsLive

  @name "circle with a fake section"

  setup do
    account = fake_account!()
    me = fake_user!(account)
    {:ok, circle} = Circles.create(me, %{named: %{name: @name}})
    %{me: me, account: account, circle: circle}
  end

  defp open_settings(me, account, circle) do
    conn(user: me, account: account)
    |> visit("/circle/#{circle.id}")
    |> click_button("[data-role=edit_circle_name] button[data-role=open_modal]", "Manage")
    |> assert_has("[data-role=circles-manager][data-section=detail]")
  end

  # `Config` is global, so each module's own setting is put back afterwards
  defp disable_all_modules do
    for module <- CircleSettingsModule.modules() do
      app = Application.get_application(module)
      previous = Bonfire.Common.Config.get([module], nil, app)

      on_exit(fn -> Bonfire.Common.Config.put([module], previous, app) end)
      Bonfire.Common.Config.put([module, :modularity], :disabled, app)
    end
  end

  test "a module that adopts it is found, and its section is shown in the circle's settings", %{
    me: me,
    account: account,
    circle: circle
  } do
    assert FakeCircleSettingsLive in CircleSettingsModule.components()

    open_settings(me, account, circle)
    |> assert_has("[data-role=fake_circle_settings]", text: "A fake section")
  end

  test "the section decides for itself whether it applies: another circle's settings do not show it",
       %{me: me, account: account} do
    {:ok, other} = Circles.create(me, %{named: %{name: "an ordinary circle"}})

    open_settings(me, account, other)
    |> refute_has("[data-role=fake_circle_settings]")
  end

  test "with no module enabled there are no components and no extra section", %{
    me: me,
    account: account,
    circle: circle
  } do
    # the control: the same circle, user and steps show the section while the module is enabled
    assert_has(open_settings(me, account, circle), "[data-role=fake_circle_settings]")

    disable_all_modules()

    assert [] == CircleSettingsModule.components()

    open_settings(me, account, circle)
    |> refute_has("[data-role=fake_circle_settings]")
  end
end
