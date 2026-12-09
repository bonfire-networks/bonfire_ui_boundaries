defmodule Bonfire.UI.Boundaries.AllowlistAccessTest do
  @moduledoc "Who may change the instance allowlist is who its tab declares (`declare_instance_tab(:remote_allow_list, access: [edit: :block, read: :mediate])`), on the page and in `Bonfire.Boundaries.Allowlist`. See `team-docs/plans/settings-bug-batch-1.md` (A5)."
  use Bonfire.UI.Boundaries.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.Boundaries.Allowlist

  # the manual add form, shown only when the list isn't read-only
  @add_form "#add_members_by_uri"

  setup do
    account = fake_account!()
    blocker = Bonfire.Me.Fake.instance_role!(fake_user!(account), :block)
    {:ok, account: account, blocker: blocker, target: fake_user!(fake_account!())}
  end

  test "someone holding :block adds to and removes from the instance allowlist", %{
    blocker: blocker,
    target: target
  } do
    assert {:ok, _} = Allowlist.allow(target, scope: :instance_wide, current_user: blocker)
    assert {:ok, _} = Allowlist.unallow(target, scope: :instance_wide, current_user: blocker)
  end

  test "someone holding :block gets the instance allowlist tab editable", %{
    account: account,
    blocker: blocker
  } do
    conn(user: blocker, account: account)
    |> visit("/settings/instance/remote_allow_list")
    |> assert_path("/settings/instance/remote_allow_list")
    |> assert_has(@add_form)
  end

  # the tab's `read:` verb: looking, not changing
  test "a mediator sees the instance allowlist tab read-only" do
    account = fake_account!()
    mediator = Bonfire.Me.Fake.instance_role!(fake_user!(account), :mediate)

    conn(user: mediator, account: account)
    |> visit("/settings/instance/remote_allow_list")
    |> assert_path("/settings/instance/remote_allow_list")
    # the list itself renders, so the missing form means read-only, not a page that failed
    |> assert_has("#circle_members")
    |> refute_has(@add_form)
  end

  # the write asks `:block` now, not `:configure` (decision 4)
  test "a role holding only :configure can't change the instance allowlist", %{target: target} do
    configurer = Bonfire.Me.Fake.instance_role!(fake_user!(fake_account!()), :configure)

    assert {:error, _} = Allowlist.allow(target, scope: :instance_wide, current_user: configurer)
    refute Allowlist.is_allowlisted?(target, :instance_wide)
  end
end
