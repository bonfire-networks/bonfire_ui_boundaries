defmodule Bonfire.UI.Boundaries.CirclePeopleTest do
  @moduledoc "The People tab of a circle's page: adding, removing with Undo, following, and the count in the tab."
  use Bonfire.UI.Boundaries.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  @moduletag :ui

  alias Bonfire.Boundaries.Circles
  alias Bonfire.Social.Graph.Follows
  alias Bonfire.Social.Requests

  setup do
    account = fake_account!()
    me = fake_user!(account)
    alice = fake_user!("alice")
    bob = fake_user!("bob")

    {:ok, circle} = Circles.create(me, %{named: %{name: "besties"}})

    {:ok,
     conn: conn(user: me, account: account),
     me: me,
     alice: alice,
     bob: bob,
     circle: circle,
     path: "/circle/#{circle.id}/members"}
  end

  defp add(circle, people) do
    for person <- people,
        do: {:ok, _} = Circles.add_to_circles(person, circle, skip_boundary_check: true)
  end

  defp pick(view, person) do
    view
    |> with_target("#circle_members")
    |> render_hook("multi_select", %{
      "data" => %{
        "id" => person.id,
        "name" => person.profile.name,
        "username" => person.character.username
      },
      "text" => ""
    })

    render(view)
  end

  test "an empty circle says what it is for, and adding someone lists and counts them", %{
    conn: conn,
    alice: alice,
    circle: circle,
    path: path
  } do
    {:ok, view, _} = live(conn, path)
    assert has_element?(view, "#no-members", "No one here yet")
    assert has_element?(view, "[data-role=people_count]", "0")

    pick(view, alice)

    assert has_element?(view, "#member-#{alice.id}", alice.profile.name)
    assert has_element?(view, "[data-role=people_count]", "1")
    refute has_element?(view, "#no-members")
    assert Circles.is_encircled_by?(alice, circle)
  end

  test "what I type stays while results show, and empties once I pick someone", %{
    conn: conn,
    alice: alice,
    path: path
  } do
    {:ok, view, _} = live(conn, path)
    field = "#multi_select_circle_members_live_select_component"
    name = alice.profile.name
    # the field's first render sets it to empty, which is not what this is about
    assert_push_event(view, "select", %{current_text: ""})

    view |> element(field) |> render_hook("change", %{"text" => name})

    view
    |> with_target("#circle_members")
    |> render_hook("live_select_change", %{
      "id" => "multi_select_circle_members_live_select_component",
      "field" => "multi_select_circle_members",
      "text" => name
    })

    assert has_element?(view, "#{field} [data-idx='0']", name)
    refute_push_event(view, "select", %{current_text: ""})

    view
    |> element("#add_members")
    |> render_change(%{
      "_target" => ["multi_select", "circle_members"],
      "multi_select" => %{
        "circle_members" =>
          Jason.encode!(%{
            "id" => alice.id,
            "name" => name,
            "username" => alice.character.username
          })
      }
    })

    assert_push_event(view, "select", %{current_text: ""})
    assert has_element?(view, "#member-#{alice.id}", name)
  end

  test "removing someone offers Undo in their row, which puts them back", %{
    conn: conn,
    alice: alice,
    bob: bob,
    circle: circle,
    path: path
  } do
    add(circle, [alice, bob])
    {:ok, view, _} = live(conn, path)

    view |> element("#member-#{alice.id} [data-role=remove_user]") |> render_click()

    assert has_element?(view, "#member-#{alice.id} [role=status]", "removed")
    assert has_element?(view, "[data-role=people_count]", "1")
    refute Circles.is_encircled_by?(alice, circle)

    view |> element("#member-#{alice.id} [data-role=undo_remove]") |> render_click()

    refute has_element?(view, "[data-role=undo_remove]")
    # the focus Undo had goes to the × of the same person, and to no one else's
    assert has_element?(view, "#member-#{alice.id} [data-role=remove_user][phx-mounted*=focus]")
    refute has_element?(view, "#member-#{bob.id} [data-role=remove_user][phx-mounted]")
    assert has_element?(view, "[data-role=people_count]", "2")
    assert Circles.is_encircled_by?(alice, circle)
  end

  test "only the last person removed can be put back", %{
    conn: conn,
    alice: alice,
    bob: bob,
    circle: circle,
    path: path
  } do
    add(circle, [alice, bob])
    {:ok, view, _} = live(conn, path)

    for person <- [alice, bob],
        do: view |> element("#member-#{person.id} [data-role=remove_user]") |> render_click()

    refute has_element?(view, "#member-#{alice.id}")
    assert has_element?(view, "#member-#{bob.id} [data-role=undo_remove]")
  end

  test "a follow button only for people I don't follow, saying Follow back to my followers", %{
    conn: conn,
    me: me,
    alice: alice,
    bob: bob,
    circle: circle,
    path: path
  } do
    carl = fake_user!("carl")
    add(circle, [alice, bob, carl])
    {:ok, _} = Follows.follow(me, alice)
    {:ok, _} = Follows.follow(bob, me)

    {:ok, view, _} = live(conn, path)
    render_async(view)

    refute has_element?(view, "#member-#{alice.id} button[data-id]")
    assert has_element?(view, "#member-#{bob.id} button[data-id=follow]", "Follow back")
    assert has_element?(view, "#member-#{carl.id} button[data-id=follow]", "Follow")
    refute has_element?(view, "#member-#{carl.id} button[data-id=follow]", "Follow back")
  end

  test "Follow all follows everyone listed that I don't follow yet, and says so in their rows", %{
    conn: conn,
    me: me,
    alice: alice,
    bob: bob,
    circle: circle,
    path: path
  } do
    add(circle, [alice, bob])
    {:ok, view, _} = live(conn, path)
    render_async(view)

    view |> element("[data-role=follow_all]") |> render_click()
    render(view)

    assert Follows.following?(me, alice)
    assert Follows.following?(me, bob)
    assert has_element?(view, "#member-#{alice.id} button[data-id=unfollow]", "Following")
    refute has_element?(view, "[data-role=follow_all]")
  end

  test "Follow all leaves out the person just removed, whose row still offers Undo", %{
    conn: conn,
    me: me,
    alice: alice,
    bob: bob,
    circle: circle,
    path: path
  } do
    carl = fake_user!("carl")
    add(circle, [alice, bob, carl])
    {:ok, view, _} = live(conn, path)
    render_async(view)

    view |> element("#member-#{carl.id} [data-role=remove_user]") |> render_click()
    view |> element("[data-role=follow_all]") |> render_click()
    render(view)

    assert Follows.following?(me, alice)
    assert Follows.following?(me, bob)
    refute Follows.following?(me, carl)
  end

  test "Follow all doesn't ask again someone I already asked, even if they ignored it", %{
    conn: conn,
    me: me,
    alice: alice,
    bob: bob,
    circle: circle,
    path: path
  } do
    locked = fake_user!("locked", %{}, request_before_follow: true)
    {:ok, asked} = Follows.follow(me, locked)
    {:ok, _} = Follows.ignore(asked, current_user: locked)

    add(circle, [alice, locked])
    {:ok, view, _} = live(conn, path)
    # alice is the only one left to follow
    refute has_element?(view, "[data-role=follow_all]")

    add(circle, [bob])
    {:ok, view, _} = live(conn, path)
    render_async(view)

    view |> element("[data-role=follow_all]") |> render_click()
    render(view)

    assert Follows.following?(me, alice)
    assert Follows.following?(me, bob)

    # still the request they ignored, not a new one
    assert {:ok, %{id: id, ignored_at: %DateTime{}}} =
             Requests.get(me, Bonfire.Data.Social.Follow, locked, skip_boundary_check: true)

    assert id == asked.id
  end

  test "Follow all is not offered for a single person", %{
    conn: conn,
    alice: alice,
    circle: circle,
    path: path
  } do
    add(circle, [alice])
    {:ok, view, _} = live(conn, path)

    refute has_element?(view, "[data-role=follow_all]")
  end

  test "someone who can only read the circle can't add or remove people", %{
    alice: alice,
    bob: bob,
    me: me,
    circle: circle,
    path: path
  } do
    add(circle, [alice])
    Bonfire.Social.Objects.publish(me, :boost, circle, to_boundaries: "local")

    {:ok, view, _} = live(conn(user: bob), path)

    assert has_element?(view, "#member-#{alice.id}")
    refute has_element?(view, "#add_members")
    refute has_element?(view, "[data-role=remove_user]")
  end

  test "a path with a word instead of a circle id is a not found page, not a crash", %{conn: conn} do
    assert {:error, :not_found} = Circles.get("members", current_user: nil)

    assert_error_sent(404, fn -> get(conn, "/circle/members") end)
    assert_error_sent(404, fn -> get(conn(), "/circle/members") end)
  end
end
