defmodule Bonfire.UI.Boundaries.BlockTest do
  use Bonfire.UI.Boundaries.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  use Surface.LiveViewTest
  @moduletag :ui

  alias Bonfire.Posts

  doctest Bonfire.UI.Boundaries.LimitOrBlockLive, import: true

  setup do
    account = fake_account!()
    me = fake_user!(account)
    alice = fake_user!(account)
    bob = fake_user!(account)
    carl = fake_user!(account)
    conn = conn(user: me, account: account)

    {:ok, conn: conn, account: account, me: me, alice: alice, bob: bob, carl: carl}
  end

  test "a logged-out visitor to /@username/interact/block gets the remote-interaction form for blocking",
       %{alice: alice} do
    # The block menu links guests here (mirroring the follow deeplink), instead of building the
    # target's `canonical_url` in the template: the actor is resolved server-side on the profile
    # and the `interact` section renders `RemoteInteractionFormLive` with the type from `:extra`.
    conn()
    |> visit("/@#{alice.character.username}/interact/block")
    # the remote-interaction form, with the interaction type plumbed from `/interact/:type`
    |> assert_has("form[action='/pub/remote_interaction']")
    |> assert_has("input[value=block]")
  end

  test "Ghost a user works (PhoenixTest)", %{conn: conn, alice: alice} do
    conn
    |> visit("/@#{alice.character.username}")
    |> within(
      "[data-id='hero_more_actions-profile_hero'] [data-role='block_modal']",
      fn session ->
        click_button(session, "Limit or block")
      end
    )
    |> click_button("[data-role=ghost]", "Ghost")
    |> assert_has("[role=alert]", text: "ghosted")
  end

  test "Silence a user works (PhoenixTest)", %{conn: conn, alice: alice} do
    conn
    |> visit("/@#{alice.character.username}")
    |> within(
      "[data-id='hero_more_actions-profile_hero'] [data-role='block_modal']",
      fn session ->
        click_button(session, "Limit or block")
      end
    )
    |> click_button("[data-role=silence]", "Silence")
    |> assert_has("[role=alert]", text: "silenced")
  end

  test "I can see a list of ghosted users", %{
    conn: conn,
    me: me,
    alice: alice,
    bob: bob,
    carl: carl
  } do
    assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(alice, :ghost, current_user: me)
    assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(bob, :ghost, current_user: me)
    assert {:ok, _silenced} = Bonfire.Boundaries.Blocks.block(carl, :silence, current_user: me)

    conn
    |> visit("/ghosted")
    |> assert_has("#circle_members", text: alice.profile.name)
    |> assert_has("#circle_members", text: bob.profile.name)
    |> refute_has("#circle_members", text: carl.profile.name)
  end

  test "I can see a list of silenced users", %{
    conn: conn,
    me: me,
    alice: alice,
    bob: bob,
    carl: carl
  } do
    assert {:ok, _silenced} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)
    assert {:ok, _silenced} = Bonfire.Boundaries.Blocks.block(bob, :silence, current_user: me)
    assert {:ok, _ghosted} = Bonfire.Boundaries.Blocks.block(carl, :ghost, current_user: me)

    conn
    |> visit("/silenced")
    |> assert_has("#circle_members", text: alice.profile.name)
    |> assert_has("#circle_members", text: bob.profile.name)
    |> refute_has("#circle_members", text: carl.profile.name)
  end

  test "I can unghost a previously ghosted user", %{conn: conn, me: me, alice: alice} do
    assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(alice, :ghost, current_user: me)

    conn
    |> visit("/ghosted")
    |> assert_has("#circle_members", text: alice.profile.name)
    |> click_button("[data-role=remove_user]", "Unghost")
    |> assert_has("[role=alert]", text: "Unblocked!")
    |> refute_has("#circle_members", text: alice.profile.name)
  end

  test "I can unsilence a previously silenced user", %{conn: conn, me: me, alice: alice} do
    assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)

    conn
    |> visit("/silenced")
    |> assert_has("#circle_members", text: alice.profile.name)
    |> click_button("[data-role=remove_user]", "Unsilence")
    |> assert_has("[role=alert]", text: "Unblocked!")
    |> refute_has("#circle_members", text: alice.profile.name)
  end

  # the modal asked whether its author was silenced rather than whether the post was hidden, so Unhide never showed
  test "I can unhide a post I hid, from its menu", %{conn: conn, me: me, alice: alice} do
    {:ok, post} =
      Posts.publish(
        current_user: alice,
        post_attrs: %{post_content: %{html_body: "a post I'd rather not see"}},
        boundary: "public"
      )

    {:ok, _} = Bonfire.Boundaries.Blocks.block(post, :hide, current_user: me)

    conn
    |> visit("/post/#{post.id}")
    |> open_more_menu()
    |> click_button("[data-role=hide_modal] [data-role=open_modal]", "Hide")
    |> click_button("[data-role=unsilence]", "Unhide")

    refute Bonfire.Boundaries.Blocks.is_blocked?(post, :hide, current_user: me)
  end

  test "I can see a list of blocked users", %{
    conn: conn,
    me: me,
    alice: alice,
    bob: bob,
    carl: carl
  } do
    assert {:ok, _blocked} = Bonfire.Boundaries.Blocks.block(alice, :block, current_user: me)
    assert {:ok, _blocked} = Bonfire.Boundaries.Blocks.block(bob, :block, current_user: me)
    assert {:ok, _silenced} = Bonfire.Boundaries.Blocks.block(carl, :silence, current_user: me)

    conn
    |> visit("/blocked")
    |> assert_has("#circle_members", text: alice.profile.name)
    |> assert_has("#circle_members", text: bob.profile.name)
    # carl was only silenced, not blocked (which requires both silence AND ghost)
    |> refute_has("#circle_members", text: carl.profile.name)
  end

  test "I can unblock a previously blocked user", %{conn: conn, me: me, alice: alice} do
    assert {:ok, _blocked} = Bonfire.Boundaries.Blocks.block(alice, :block, current_user: me)

    conn
    |> visit("/blocked")
    |> assert_has("#circle_members", text: alice.profile.name)
    |> click_button("[data-role=remove_user]", "Unblock")
    |> assert_has("[role=alert]", text: "Unblocked!")
    |> refute_has("#circle_members", text: alice.profile.name)
  end

  test "I can see if I silenced a user from their profile page", %{
    conn: conn,
    me: me,
    alice: alice
  } do
    assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)

    conn
    |> visit("/@#{alice.character.username}")
    |> assert_has("[data-id=hero_background]", text: "silenced")
  end

  test "I can see if I ghosted a user from their profile page", %{
    conn: conn,
    me: me,
    alice: alice
  } do
    assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(alice, :ghost, current_user: me)

    conn
    |> visit("/@#{alice.character.username}")
    |> assert_has("[data-id=hero_background]", text: "ghosted")
  end

  test "unsilencing a user from their profile page removes the indicator without a reload", %{
    conn: conn,
    me: me,
    alice: alice
  } do
    assert {:ok, _} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)

    conn
    |> visit("/@#{alice.character.username}")
    |> assert_has("[data-id=hero_background]", text: "silenced")
    |> within(
      "[data-id='hero_more_actions-profile_hero'] [data-role='block_modal']",
      fn session ->
        click_button(session, "Limit or block")
      end
    )
    |> click_button("[data-role=unsilence]", "Unsilence")
    |> assert_has("[role=alert]", text: "unsilenced")
    |> refute_has("[data-id=hero_background]", text: "silenced")
  end

  test "unghosting a user from their profile page removes the indicator without a reload", %{
    conn: conn,
    me: me,
    alice: alice
  } do
    assert {:ok, _} = Bonfire.Boundaries.Blocks.block(alice, :ghost, current_user: me)

    conn
    |> visit("/@#{alice.character.username}")
    |> assert_has("[data-id=hero_background]", text: "ghosted")
    |> within(
      "[data-id='hero_more_actions-profile_hero'] [data-role='block_modal']",
      fn session ->
        click_button(session, "Limit or block")
      end
    )
    |> click_button("[data-role=unghost]", "Unghost")
    |> assert_has("[role=alert]", text: "unghosted")
    |> refute_has("[data-id=hero_background]", text: "ghosted")
  end

  test "silencing a user from their profile page shows the indicator without a reload", %{
    conn: conn,
    alice: alice
  } do
    conn
    |> visit("/@#{alice.character.username}")
    |> refute_has("[data-id=hero_background]", text: "silenced")
    |> within(
      "[data-id='hero_more_actions-profile_hero'] [data-role='block_modal']",
      fn session ->
        click_button(session, "Limit or block")
      end
    )
    |> click_button("[data-role=silence]", "Silence")
    |> assert_has("[data-id=hero_background]", text: "silenced")
  end

  # blocking is silencing and ghosting, so someone blocked is in both of those lists too
  test "someone I blocked is marked so on the silenced list, where nobody is offered to be followed",
       %{conn: conn, me: me, alice: alice, bob: bob} do
    {:ok, _} = Bonfire.Boundaries.Blocks.block(alice, :block, current_user: me)
    {:ok, _} = Bonfire.Boundaries.Blocks.block(bob, :silence, current_user: me)

    conn
    |> visit("/silenced")
    |> assert_has("#member-#{alice.id} [data-role=also_blocked]", text: "Blocked")
    |> assert_has("#member-#{bob.id}", text: bob.profile.name)
    |> refute_has("#member-#{bob.id} [data-role=also_blocked]")
    |> refute_has("#circle_members button", text: "Follow")
  end

  describe "the dialog to limit or block someone" do
    defp open_limit_dialog(conn, user) do
      conn
      |> visit("/@#{user.character.username}")
      |> within(
        "[data-id='hero_more_actions-profile_hero'] [data-role='block_modal']",
        &click_button(&1, "Limit or block")
      )
    end

    test "says what each choice does, and blocks", %{conn: conn, me: me, alice: alice} do
      conn
      |> open_limit_dialog(alice)
      |> assert_has("[data-role=limit_or_block] label", text: "You won't see their posts")
      |> assert_has("[data-role=limit_or_block] label", text: "They can't follow you")
      |> assert_has("[data-role=limit_or_block] label", text: "Both silence and ghost")
      |> refute_has("[data-role=limit_active]")
      |> refute_has("[data-role=moderator_actions]")
      |> click_button("[data-role=block]", "Block")
      |> assert_has("[role=alert]", text: "blocked")

      assert Bonfire.Boundaries.Blocks.is_blocked?(alice, :silence, current_user: me)
      assert Bonfire.Boundaries.Blocks.is_blocked?(alice, :ghost, current_user: me)
    end

    test "closes on Cancel, with nothing applied", %{conn: conn, me: me, alice: alice} do
      conn
      |> open_limit_dialog(alice)
      |> assert_has("#modal.modal-open")
      |> click_button("[data-limit=block] [data-role=cancel_limit]", "Cancel")
      # its content stays while it fades out
      |> assert_has("#modal.modal-closed")

      refute Bonfire.Boundaries.Blocks.is_blocked?(alice, :silence, current_user: me)
      refute Bonfire.Boundaries.Blocks.is_blocked?(alice, :ghost, current_user: me)
    end

    test "marks what is already applied and starts on it, with the other half still on offer", %{
      conn: conn,
      me: me,
      alice: alice
    } do
      {:ok, _} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)

      conn
      |> open_limit_dialog(alice)
      |> assert_has("[data-role=limit_active]", count: 1)
      |> assert_has("[data-role=limit_or_block] input[value=silence][checked]")
      |> assert_has("[data-limit=silence] [data-role=unsilence]", text: "Unsilence")
      |> assert_has("[data-limit=ghost] [data-role=ghost]", text: "Ghost")
      |> assert_has("[data-limit=block] [data-role=block]", text: "Block")
    end

    test "unblocks someone who was blocked", %{conn: conn, me: me, alice: alice} do
      {:ok, _} = Bonfire.Boundaries.Blocks.block(alice, :block, current_user: me)

      conn
      |> open_limit_dialog(alice)
      |> assert_has("[data-role=limit_active]", count: 3)
      |> click_button("[data-limit=block] [data-role=unblock]", "Unblock")
      |> assert_has("[role=alert]", text: "unblocked")

      refute Bonfire.Boundaries.Blocks.is_blocked?(alice, :silence, current_user: me)
      refute Bonfire.Boundaries.Blocks.is_blocked?(alice, :ghost, current_user: me)
    end

    test "an instance-wide block isn't shown as my own, which I can still add", %{
      conn: conn,
      me: me,
      alice: alice
    } do
      {:ok, _} =
        Bonfire.Boundaries.Blocks.block(alice, :silence,
          scope: :instance_wide,
          skip_boundary_check: true
        )

      conn
      |> open_limit_dialog(alice)
      |> refute_has("[data-role=limit_active]")
      |> refute_has("[data-role=unsilence]")
      |> click_button("[data-limit=silence] [data-role=silence]", "Silence")
      |> assert_has("[role=alert]", text: "silenced")

      # mine, so it stays when the instance lifts theirs
      {:ok, _} =
        Bonfire.Boundaries.Blocks.unblock(alice, :silence,
          scope: :instance_wide,
          skip_boundary_check: true
        )

      assert Bonfire.Boundaries.Blocks.is_blocked?(alice, :silence, current_user: me)
    end

    test "someone from here isn't taken for remote when their origin isn't loaded", %{
      me: me,
      alice: alice
    } do
      not_loaded = %Ecto.Association.NotLoaded{
        __field__: :peered,
        __owner__: alice.character.__struct__,
        __cardinality__: :one
      }

      alice = %{alice | character: %{alice.character | peered: not_loaded}}

      assigns = %{object: alice, __context__: %{current_user: me}}

      html =
        render_surface do
          ~F"""
          <Bonfire.UI.Boundaries.LimitOrBlockLive
            __context__={@__context__}
            object={@object}
            label="Alice"
          />
          """
        end

      assert html =~ "limit_or_block"
      refute html =~ "also_unfollow_and_notify"
    end

    test "someone known only by their id isn't taken for local", %{alice: alice} do
      alias Bonfire.UI.Boundaries.BlockMenuButtonsLive

      # not known, so the dialog looks it up
      assert BlockMenuButtonsLive.known_local?(alice.id, nil) == nil
      assert BlockMenuButtonsLive.known_local?(alice, nil) == true
    end

    test "keeps what applies to the whole instance apart, for those who may", %{
      me: me,
      account: account,
      alice: alice
    } do
      Bonfire.Me.Users.make_admin(me, skip_boundary_check: true)

      conn(user: me, account: account)
      |> open_limit_dialog(alice)
      |> assert_has("[data-role=moderator_actions]", text: "Moderator actions")
      |> click_button(
        "[data-limit-moderator=silence] [data-role=instance_wide_block] button",
        "Silence instance-wide"
      )
      |> assert_has("[role=alert]", text: "silenced instance-wide")

      assert Bonfire.Boundaries.Blocks.is_blocked?(alice, :silence, :instance_wide)
      refute Bonfire.Boundaries.Blocks.is_blocked?(alice, :ghost, :instance_wide)
    end
  end

  describe "if I silenced a user i will not receive any update from it" do
    test "i'll not see anything they publish in feeds", %{conn: conn, alice: alice, me: me} do
      assert {:ok, _silenced} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)
      html_body = "epic html message"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, _post} =
        Posts.publish(
          current_user: alice,
          post_attrs: attrs,
          boundary: "local"
        )

      conn
      |> visit("/feed/local")
      |> refute_has("article", text: html_body)
    end

    test "i'll still be able to view their profile", %{conn: conn, alice: alice, me: me} do
      assert {:ok, _silenced} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)

      conn
      |> visit("/@#{alice.character.username}")
      |> assert_has("[data-id=hero_data]", text: alice.profile.name)
    end

    # silence denies :see (feeds, listings) but not :read, so a direct link still works, as the silence description in the UI promises
    test "I can still read their post via direct link", %{conn: conn, alice: alice, me: me} do
      assert {:ok, _silenced} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)
      html_body = "epic html message"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, post} =
        Posts.publish(
          current_user: alice,
          post_attrs: attrs,
          boundary: "local"
        )

      conn
      |> visit("/post/#{post.id}")
      |> assert_has("#thread_main_object", text: html_body)
    end

    test "i'll not see any @ mentions from them", %{conn: conn, me: me, alice: alice} do
      assert {:ok, _silenced} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)
      html_body = "@#{me.character.username} epic html message"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, _post} =
        Posts.publish(
          current_user: alice,
          post_attrs: attrs,
          boundary: "public"
        )

      conn
      |> visit("/notifications")
      |> refute_has("article", text: html_body)

      conn
      |> visit("/feed/local")
      |> refute_has("article", text: html_body)
    end

    test "i'll not see any DMs from them", %{conn: conn, me: me, alice: alice} do
      assert {:ok, _silenced} = Bonfire.Boundaries.Blocks.block(alice, :silence, current_user: me)
      html_body = "epic html message"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, _post} =
        Posts.publish(
          current_user: alice,
          post_attrs: attrs,
          boundary: "message",
          to_circles: [me.character.id]
        )

      conn
      |> visit("/messages")
      |> refute_has("article", text: html_body)
    end
  end

  describe "if I ghosted a user they will not be able to interact with me or with my content" do
    test "Nothing I post privately will be shown to them from now on", %{
      account: account,
      alice: alice,
      me: me
    } do
      assert {:ok, _ghosted} = Bonfire.Boundaries.Blocks.block(alice, :ghost, current_user: me)
      html_body = "epic html message"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, _post} =
        Posts.publish(
          current_user: me,
          post_attrs: attrs,
          boundary: "local"
        )

      # login as alice
      conn = conn(user: alice, account: account)

      conn
      |> visit("/feed/local")
      |> refute_has("article", text: html_body)
    end

    test "They cannot see things I post publicly when logged.", %{
      account: account,
      alice: alice,
      me: me
    } do
      assert {:ok, _ghosted} = Bonfire.Boundaries.Blocks.block(alice, :ghost, current_user: me)
      html_body = "epic html message"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, _post} =
        Posts.publish(
          current_user: me,
          post_attrs: attrs,
          boundary: "public"
        )

      # login as alice
      conn = conn(user: alice, account: account)

      conn
      |> visit("/feed/explore")
      |> refute_has("article", text: html_body)
    end

    test "I won't be able to @ mention them.", %{account: account, alice: alice, me: me} do
      assert {:ok, _ghosted} = Bonfire.Boundaries.Blocks.block(alice, :ghost, current_user: me)
      html_body = "@#{alice.character.username} epic html message"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, _post} =
        Posts.publish(
          current_user: me,
          post_attrs: attrs,
          boundary: "public"
        )

      # login as alice
      conn = conn(user: alice, account: account)

      conn
      |> visit("/notifications")
      |> refute_has("article", text: html_body)

      conn
      |> visit("/feed/local")
      |> refute_has("article", text: html_body)
    end

    test "I won't be able to DM them.", %{account: account, alice: alice, me: me} do
      assert {:ok, _ghosted} = Bonfire.Boundaries.Blocks.block(alice, :ghost, current_user: me)
      html_body = "epic html message"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, _post} =
        Posts.publish(
          current_user: me,
          post_attrs: attrs,
          boundary: "message",
          to_circles: [alice.character.id]
        )

      # login as alice
      conn = conn(user: alice, account: account)

      conn
      |> visit("/messages")
      |> refute_has("article", text: html_body)
    end
  end

  describe "Instance blocking" do
    test "A ghosted instance shows with Instance badge and remove button", %{
      conn: conn,
      me: me
    } do
      {:ok, peer} =
        Bonfire.Federate.ActivityPub.Instances.get_or_create(
          "https://testinstance.example.com/actor"
        )

      assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(peer, :ghost, current_user: me)

      conn
      |> visit("/ghosted")
      |> assert_has("#circle_members", text: "testinstance.example.com")
      |> assert_has("#circle_members", text: "Instance")
      |> assert_has("[data-role=remove_instance]", text: "Unghost")
    end

    test "I can unblock a ghosted instance", %{conn: conn, me: me} do
      {:ok, peer} =
        Bonfire.Federate.ActivityPub.Instances.get_or_create(
          "https://removableinstance.example.com/actor"
        )

      assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(peer, :ghost, current_user: me)

      conn
      |> visit("/ghosted")
      |> assert_has("#circle_members", text: "removableinstance.example.com")
      |> click_button("[data-role=remove_instance]", "Unghost")
      |> assert_has("[role=alert]", text: "Unblocked!")
      |> refute_has("#circle_members", text: "removableinstance.example.com")
    end
  end

  test "Ghosted list shows total entry count", %{
    conn: conn,
    me: me,
    alice: alice,
    bob: bob
  } do
    assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(alice, :ghost, current_user: me)
    assert {:ok, _ghost} = Bonfire.Boundaries.Blocks.block(bob, :ghost, current_user: me)

    conn
    |> visit("/ghosted")
    |> assert_has("#circle_members", text: alice.profile.name)
    |> assert_has("#circle_members", text: bob.profile.name)
    |> assert_has("#circle_members", text: "2 entries")
  end

  describe "Admin" do
    test "As an admin I can ghost a user instance-wide", %{
      me: me,
      alice: alice,
      bob: bob,
      account: account
    } do
      Bonfire.Me.Users.make_admin(me, skip_boundary_check: true)

      assert {:ok, _ghosted} =
               Bonfire.Boundaries.Blocks.block(alice.id, :ghost,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      html_body = "epic html message"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, _post} =
        Posts.publish(
          current_user: bob,
          post_attrs: attrs,
          boundary: "local"
        )

      # login as alice
      conn = conn(user: alice, account: account)

      conn
      |> visit("/feed/local")
      |> refute_has("article", text: html_body)
    end

    test "As an admin I can silence a user instance-wide", %{
      me: me,
      alice: alice,
      bob: bob,
      account: account
    } do
      Bonfire.Me.Users.make_admin(me, skip_boundary_check: true)

      assert {:ok, _silenced} =
               Bonfire.Boundaries.Blocks.block(alice.id, :silence,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      # silenced user publishes a post
      html_body = "silenced user post"
      attrs = %{post_content: %{html_body: html_body}}

      {:ok, _post} =
        Posts.publish(
          current_user: alice,
          post_attrs: attrs,
          boundary: "local"
        )

      # login as bob and verify silenced user's post is hidden
      conn = conn(user: bob, account: account)

      conn
      |> visit("/feed/local")
      |> refute_has("article", text: html_body)
    end

    test "As an admin I can see a list of instance-wide ghosted users", %{
      conn: conn,
      me: me,
      alice: alice,
      bob: bob,
      carl: carl
    } do
      Bonfire.Me.Users.make_admin(me, skip_boundary_check: true)

      assert {:ok, _ghost} =
               Bonfire.Boundaries.Blocks.block(alice, :ghost,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      assert {:ok, _ghost} =
               Bonfire.Boundaries.Blocks.block(bob, :ghost,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      assert {:ok, _silenced} =
               Bonfire.Boundaries.Blocks.block(carl, :silence,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      conn
      |> visit("/settings/instance/boundaries/ghosted")
      |> assert_has("#circle_members", text: alice.profile.name)
      |> assert_has("#circle_members", text: bob.profile.name)
      |> refute_has("#circle_members", text: carl.profile.name)
    end

    test "As an admin I can see a list of instance-wide silenced users", %{
      conn: conn,
      me: me,
      alice: alice,
      bob: bob,
      carl: carl
    } do
      Bonfire.Me.Users.make_admin(me, skip_boundary_check: true)

      assert {:ok, _ghost} =
               Bonfire.Boundaries.Blocks.block(alice, :ghost,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      assert {:ok, _ghost} =
               Bonfire.Boundaries.Blocks.block(bob, :ghost,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      assert {:ok, _silenced} =
               Bonfire.Boundaries.Blocks.block(carl, :silence,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      conn
      |> visit("/settings/instance/boundaries/silenced")
      |> refute_has("#circle_members", text: alice.profile.name)
      |> refute_has("#circle_members", text: bob.profile.name)
      |> assert_has("#circle_members", text: carl.profile.name)
    end

    test "As an admin I can unghost a previously ghosted user instance-wide", %{
      conn: conn,
      me: me,
      alice: alice
    } do
      Bonfire.Me.Users.make_admin(me, skip_boundary_check: true)

      assert {:ok, _ghost} =
               Bonfire.Boundaries.Blocks.block(alice, :ghost,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      conn
      |> visit("/settings/instance/boundaries/ghosted")
      |> assert_has("#circle_members", text: alice.profile.name)
      |> within("#member-#{alice.id}", fn session ->
        click_button(session, "[data-role=remove_user]", "Unghost")
      end)
      |> assert_has("[role=alert]", text: "Unblocked!")
      |> refute_has("#circle_members", text: alice.profile.name)
    end

    test "As an admin I can unsilence a previously silenced user instance-wide", %{
      conn: conn,
      me: me,
      alice: alice
    } do
      assert {:ok, _ghost} =
               Bonfire.Boundaries.Blocks.block(alice, :silence,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      Bonfire.Me.Users.make_admin(me, skip_boundary_check: true)

      conn
      |> visit("/settings/instance/boundaries/silenced")
      |> assert_has("#circle_members", text: alice.profile.name)
      |> within("#member-#{alice.id}", fn session ->
        click_button(session, "[data-role=remove_user]", "Unsilence")
      end)
      |> assert_has("[role=alert]", text: "Unblocked!")
      |> refute_has("#circle_members", text: alice.profile.name)
    end

    test "As an admin I can see a list of instance-wide blocked users", %{
      conn: conn,
      me: me,
      alice: alice,
      bob: bob,
      carl: carl
    } do
      Bonfire.Me.Users.make_admin(me, skip_boundary_check: true)

      assert {:ok, _blocked} =
               Bonfire.Boundaries.Blocks.block(alice, :block,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      assert {:ok, _blocked} =
               Bonfire.Boundaries.Blocks.block(bob, :block,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      assert {:ok, _silenced} =
               Bonfire.Boundaries.Blocks.block(carl, :silence,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      conn
      |> visit("/settings/instance/boundaries/blocked")
      |> assert_has("#circle_members", text: alice.profile.name)
      |> assert_has("#circle_members", text: bob.profile.name)
      # carl was only silenced, not blocked (which requires both silence AND ghost)
      |> refute_has("#circle_members", text: carl.profile.name)
    end

    test "As an admin I can unblock a previously blocked user instance-wide", %{
      conn: conn,
      me: me,
      alice: alice
    } do
      assert {:ok, _blocked} =
               Bonfire.Boundaries.Blocks.block(alice, :block,
                 scope: :instance_wide,
                 skip_boundary_check: true
               )

      Bonfire.Me.Users.make_admin(me, skip_boundary_check: true)

      conn
      |> visit("/settings/instance/boundaries/blocked")
      |> assert_has("#circle_members", text: alice.profile.name)
      |> within("#member-#{alice.id}", fn session ->
        click_button(session, "[data-role=remove_user]", "Unblock")
      end)
      |> assert_has("[role=alert]", text: "Unblocked!")
      |> refute_has("#circle_members", text: alice.profile.name)
    end
  end
end
