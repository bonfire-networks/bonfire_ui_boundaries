defmodule Bonfire.UI.Boundaries.BuiltInAclEventsTest do
  @moduledoc "A built-in boundary preset is shared by every object that uses it, so an ordinary user may open it to read it but not change or delete it. The page puts the opened preset in the socket, and the edit and delete events act on that preset, so each must check who is sending it."
  use Bonfire.UI.Boundaries.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  @moduletag :ui

  import Ecto.Query

  alias Bonfire.Boundaries.{Acls, Verbs}
  alias Bonfire.Data.AccessControl.{Acl, Grant}

  setup do
    account = fake_account!()
    me = fake_user!(account)
    acl_id = Acls.get_id!(:guests_may_see_read)

    {:ok, view, _html} =
      live(conn(user: me, account: account), "/settings/boundaries/acl/#{acl_id}")

    render_async(view)

    {:ok, me: me, acl_id: acl_id, view: view}
  end

  defp repo, do: Bonfire.Common.Config.repo()

  defp name_of(acl_id) do
    case repo().get(Acl, acl_id) |> repo().maybe_preload(:named) do
      %{named: %{name: name}} -> name
      _ -> nil
    end
  end

  defp granted?(acl_id, subject_id, verb) do
    repo().exists?(
      from g in Grant,
        where:
          g.acl_id == ^acl_id and g.subject_id == ^subject_id and
            g.verb_id == ^Verbs.get!(verb)[:id]
    )
  end

  defp grants_of(acl_id) do
    repo().all(
      from g in Grant, where: g.acl_id == ^acl_id, select: {g.subject_id, g.verb_id, g.value}
    )
    |> Enum.sort()
  end

  test "I cannot grant myself a verb on a built-in preset", %{me: me, acl_id: acl_id, view: view} do
    refute granted?(acl_id, me.id, :edit), "control: I have no grant on it to begin with"

    view
    |> with_target("#boundaries_acl_acl")
    |> render_click("edit_verb_value", %{
      "subject" => %{me.id => %{Verbs.get!(:edit)[:id] => "1"}}
    })

    refute granted?(acl_id, me.id, :edit)
  end

  test "I cannot rename a built-in preset", %{acl_id: acl_id, view: view} do
    refute name_of(acl_id) == "Hijacked", "control: it is not called that to begin with"

    render_hook(view, "Bonfire.Boundaries:edit_acl", %{"named" => %{"name" => "Hijacked"}})

    refute name_of(acl_id) == "Hijacked"
  end

  test "I cannot delete a built-in preset", %{acl_id: acl_id, view: view} do
    assert repo().get(Acl, acl_id), "control: it exists to begin with"

    render_hook(view, "Bonfire.Boundaries:acl_delete", %{})

    assert repo().get(Acl, acl_id)
  end

  # An instance admin may change a preset, but not from one post's boundary details, where it is shown read-only: that would change every object using it. The presets lose their name here because only unnamed ones get an editor in the details.
  test "an admin cannot change a built-in preset from a post's boundary details" do
    account = fake_account!()
    admin = fake_admin!(account)

    {:ok, post} =
      Bonfire.Posts.publish(
        current_user: admin,
        post_attrs: %{post_content: %{html_body: "test post"}},
        boundary: "public"
      )

    acl_id = Acls.get_id!(:everyone_may_see_read)
    guest = Bonfire.Boundaries.Circles.get_id!(:guest)
    repo().delete_all(from n in Bonfire.Data.Identity.Named, where: n.id == ^acl_id)
    grants_before = grants_of(acl_id)

    assert Acls.may_edit?(acl_id, current_user: admin), "control: they may change the preset"
    assert granted?(acl_id, guest, :read), "control: guests are in it to begin with"

    conn(user: admin, account: account)
    |> visit("/post/#{post.id}")
    |> open_more_menu()
    |> click_button("[data-id=boundary_details] [data-role=open_modal]", "Boundary details")
    |> PhoenixTest.unwrap(fn view ->
      editor = "#customize_boundary_set_acl_#{acl_id}_#{acl_id}"
      assert has_element?(view, "#{editor} [data-role=action_toggle_quote][disabled]")

      for {event, params} <- [
            {"toggle_action_allowed", %{"action" => "quote", "allowed" => true}},
            {"toggle_action_exception", %{"action" => "quote", "circle_id" => guest}},
            {"edit_verb_value", %{"role" => guest, "verb" => "edit", "status" => "1"}},
            {"remove_from_acl", %{"subject_id" => guest}}
          ] do
        view |> with_target(editor) |> render_click(event, params)
        assert grants_of(acl_id) == grants_before, "#{event} changed the preset"
      end

      render(view)
    end)
  end
end
