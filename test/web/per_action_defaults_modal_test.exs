defmodule Bonfire.UI.Boundaries.PerActionDefaultsModalTest do
  @moduledoc """
  End-to-end UI tests for the per-action defaults panel inside the
  "Define the activity boundary" modal. Verifies that the reply/quote/read
  toggles react to the post's general preset as intended.

  Most check `checked` vs not-checked, that's the preset-reactivity behaviour. The last ones change a toggle in the boundary details of an existing post (its "More actions" menu), which whoever may configure the post can do.
  """
  use Bonfire.UI.Boundaries.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  @moduletag :ui

  alias Bonfire.Boundaries.Acls
  alias Bonfire.Posts

  setup do
    account = fake_account!()
    me = fake_user!(account)

    Process.put([:bonfire, :feed_live_update_many_preload_mode], :inline)

    {:ok, account: account, me: me}
  end

  describe "per-action toggle state follows the post's general preset" do
    test "public post → read/reply render checked; quote unchecked (no preset grants :quote)",
         %{account: account, me: me} do
      post = publish_post(me, "public")

      session =
        conn(user: me, account: account)
        |> visit("/post/#{post.id}")
        |> open_boundary_details()

      session
      |> assert_has("[data-role=action_toggle_read][checked]")
      |> assert_has("[data-role=action_toggle_reply][checked]")
      # quote isn't granted by any preset ACL — toggle must reflect that
      |> refute_has("[data-role=action_toggle_quote][checked]")
    end

    # an action that is off offers its exceptions behind a row that reveals them, without toggling the action on and off first (quotes are off under public with nothing changed)
    test "public post → quote, off by default, offers its exceptions without toggling",
         %{account: account, me: me} do
      post = publish_post(me, "public")

      # the details panel of this post's boundary, so a second matching element elsewhere on the page isn't clicked
      # acl = Bonfire.Boundaries.Acls.get_id!(:locals_may_reply)
      # panel = "#customize_boundary_set_acl_#{acl}_#{acl}"
      panel = "#customize_boundary_set_acl_#{post.id}"

      conn(user: me, account: account)
      |> visit("/post/#{post.id}")
      |> open_boundary_details()
      |> refute_has("[data-role=action_toggle_quote][checked]")
      |> refute_has("[data-role=action_exceptions_quote]")
      |> click_button(
        "#{panel} [data-role=action_exceptions_toggle_quote]",
        "Allow for some people"
      )
      |> assert_has("#{panel} [data-role=action_exceptions_quote]")
      # the toggle itself is untouched
      |> refute_has("[data-role=action_toggle_quote][checked]")
    end

    test "mentions post → read/reply/quote toggles all render unchecked and disabled (locked)",
         %{account: account, me: me} do
      post = publish_post(me, "mentions")

      session =
        conn(user: me, account: account)
        |> visit("/post/#{post.id}")
        |> open_boundary_details()

      # Under mentions, preset_locks_action? → true (disabled) and preset grants
      # none of these verbs to the anyone/public audience (unchecked).
      for action <- ~w(read reply quote) do
        session
        |> assert_has("[data-role=action_toggle_#{action}][disabled]")
        |> refute_has("[data-role=action_toggle_#{action}][checked]")
      end
    end

    test "local post → reply toggle renders checked",
         %{account: account, me: me} do
      post = publish_post(me, "local")

      conn(user: me, account: account)
      |> visit("/post/#{post.id}")
      |> open_boundary_details()
      |> assert_has("[data-role=action_toggle_reply][checked]")
    end

    test "all three per-action toggles are rendered in the modal",
         %{account: account, me: me} do
      post = publish_post(me, "public")

      conn(user: me, account: account)
      |> visit("/post/#{post.id}")
      |> open_boundary_details()
      |> assert_has("[data-role=action_toggle_read]")
      |> assert_has("[data-role=action_toggle_reply]")
      |> assert_has("[data-role=action_toggle_quote]")
      |> PhoenixTest.unwrap(fn view ->
        html = render(view)

        ids =
          html
          |> Floki.parse_fragment!()
          |> Floki.find("[data-role=boundaries_acl]")
          |> Floki.attribute("id")

        # a public post has no custom ACL of its own now, so it renders one editor; what matters is that editor ids are unique
        # assert length(ids) > 1
        assert length(ids) >= 1
        assert length(ids) == length(Enum.uniq(ids))
        html
      end)
    end
  end

  # viewing must not write: a post gets its own custom ACL only when one of its grants is changed
  test "opening a post's boundary details adds no ACL to it", %{account: account, me: me} do
    post = publish_post(me, "public")

    acl_ids_before =
      Bonfire.Boundaries.Controlleds.list_on_object(post.id)
      |> Enum.map(& &1.acl_id)
      |> Enum.sort()

    conn(user: me, account: account)
    |> visit("/post/#{post.id}")
    |> open_boundary_details()
    |> assert_has("[data-role=action_toggle_reply]", [])

    assert Bonfire.Boundaries.Controlleds.list_on_object(post.id)
           |> Enum.map(& &1.acl_id)
           |> Enum.sort() ==
             acl_ids_before
  end

  # a public post starts with no ACL of its own: the first change creates it, and it must stay editable after that
  test "the author of a public post turns replies off, then on again after reopening", %{
    account: account,
    me: me
  } do
    post = publish_post(me, "public")
    reader = fake_user!(fake_account!())
    assert Bonfire.Boundaries.can?(reader, :reply, post), "control: replies are open"

    toggle(me, account, post, "#customize_boundary_set_acl_#{post.id}", "reply")

    refute Bonfire.Boundaries.can?(reader, :reply, post)
    assert Bonfire.Boundaries.can?(reader, :read, post), "reading is untouched"

    {:ok, acl} = Bonfire.Boundaries.Acls.get_object_custom_acl(post)

    toggle(me, account, post, "#customize_boundary_set_acl_#{acl.id}_#{acl.id}", "reply")

    assert Bonfire.Boundaries.can?(reader, :reply, post)
  end

  test "the author who turns reading off keeps their own access", %{account: account, me: me} do
    post = publish_post(me, "public")
    reader = fake_user!(fake_account!())
    assert Bonfire.Boundaries.can?(reader, :read, post), "control: reading is open"

    toggle(me, account, post, "#customize_boundary_set_acl_#{post.id}", "read")

    refute Bonfire.Boundaries.can?(reader, :read, post)
    assert Bonfire.Boundaries.can?(me, :read, post)
  end

  # these presets reach the editor as "custom", where allowing reading would give it to everyone
  for preset <- ["mentions", "follows", "private", "unlisted"] do
    test "a #{preset} post's boundary editor stays read-only for its author", %{
      account: account,
      me: me
    } do
      post = publish_post(me, unquote(preset))

      conn(user: me, account: account)
      |> visit("/post/#{post.id}")
      |> open_boundary_details()
      |> assert_has("[data-role=action_toggle_read][disabled]")
      |> refute_has("[data-role=action_toggle_read]:not([disabled])")
    end
  end

  test "someone else gets no boundary editor on a public post", %{me: me} do
    post = publish_post(me, "public")
    other_account = fake_account!()

    conn(user: fake_user!(other_account), account: other_account)
    |> visit("/post/#{post.id}")
    |> open_boundary_details()
    |> refute_has("[data-role=boundaries_acl]")
  end

  describe "changing the audience of a post whose boundary was customised" do
    setup %{me: me} do
      post = publish_post(me, "public")
      {:ok, acl} = Acls.get_or_create_object_custom_acl(post, current_user: me)

      {:ok, post: post, acl: acl}
    end

    test "takes away access given to circles, not to people", %{
      account: account,
      me: me,
      post: post,
      acl: acl
    } do
      friend = fake_user!(fake_account!())
      reader = fake_user!(fake_account!())

      in_boundary_details(me, account, post, fn view ->
        allow_locals_to_read_only(view, editor(acl))
        assert Bonfire.Boundaries.can?(reader, :read, post), "control: locals are let in"
        # after turning reading off, which clears every earlier rule about reading
        Bonfire.Boundaries.Grants.grant(friend.id, acl, :read, true, current_user: me)

        change_audience(view, acl, "mentions")
      end)

      refute Bonfire.Boundaries.can?(reader, :read, post)
      assert Acls.object_custom_acl_grants?(post, [friend.id], :read, true)
    end

    test "shows the circles as no longer let in, without reopening", %{
      account: account,
      me: me,
      post: post,
      acl: acl
    } do
      in_boundary_details(me, account, post, fn view ->
        local = allow_locals_to_read_only(view, editor(acl))
        exception = "#{editor(acl)} [data-role=action_exception_read_#{local}]"
        assert has_element?(view, "#{exception}[checked]"), "control: shown as let in"

        change_audience(view, acl, "local")

        refute has_element?(view, "#{exception}[checked]")
        refute has_element?(view, "#{editor(acl)} [data-role=action_toggle_read][checked]")
      end)
    end

    test "picking the audience it already has keeps the circles let in", %{
      account: account,
      me: me,
      post: post,
      acl: acl
    } do
      in_boundary_details(me, account, post, fn view ->
        change_audience(view, acl, "local")
        local = allow_locals_to_read_only(view, editor(acl))
        assert Acls.object_custom_acl_grants?(post, [local], :read, true), "control: let in"

        change_audience(view, acl, "local")

        assert Acls.object_custom_acl_grants?(post, [local], :read, true)

        assert has_element?(
                 view,
                 "#{editor(acl)} [data-role=action_exception_read_#{local}][checked]"
               )
      end)
    end

    # an earlier race left some posts with two
    test "takes access away from circles in every ACL of the post's own", %{
      account: account,
      me: me,
      post: post,
      acl: acl
    } do
      id = Needle.UID.generate(Bonfire.Data.AccessControl.Acl)

      {:ok, second} =
        Acls.create(
          %{
            id: id,
            stereotyped: %{
              id: id,
              stereotype_id: Bonfire.Boundaries.Scaffold.Instance.custom_acl()
            }
          },
          current_user: me
        )

      {:ok, _} = Bonfire.Boundaries.Controlleds.add_acls(post.id, second, current_user: me)
      local = Bonfire.Boundaries.Circles.get_id!(:local)

      for own <- [acl, second],
          do:
            {:ok, _} =
              Bonfire.Boundaries.Grants.grant(local, own, :read, true, current_user: me)

      in_boundary_details(me, account, post, &change_audience(&1, acl, "mentions"))

      refute Acls.object_custom_acl_grants?(post, [local], :read, true)
    end
  end

  test "reopening the details after changing the audience, without reloading, stays read-only", %{
    account: account,
    me: me
  } do
    post = publish_post(me, "public")

    in_boundary_details(me, account, post, fn view ->
      assert has_element?(view, "[data-role=action_toggle_read]:not([disabled])"),
             "control: editable while public"

      change_audience(view, post, "mentions")

      view |> element("button[data-role=close-modal]") |> render_click()

      # the modal keeps its content for the closing transition
      assert eventually(fn -> not has_element?(view, "[data-role=action_toggle_read]") end),
             "control: the details closed"

      view
      |> element("[data-id=boundary_details] [data-role=open_modal]")
      |> render_click()

      assert has_element?(view, "[data-role=action_toggle_read][disabled]")
      refute has_element?(view, "[data-role=action_toggle_read]:not([disabled])")
    end)
  end

  test "replies turned off still show as off after changing the audience", %{
    account: account,
    me: me
  } do
    post = publish_post(me, "public")
    reader = fake_user!(fake_account!())

    in_boundary_details(me, account, post, fn view ->
      view
      |> element("#{editor(post)} [data-role=action_toggle_reply]")
      |> render_click()

      change_audience(view, post, "local")

      assert has_element?(view, "[data-role=action_toggle_read][checked]")
      refute has_element?(view, "[data-role=action_toggle_reply][checked]")
    end)

    refute Bonfire.Boundaries.can?(reader, :reply, post)
  end

  test "after changing the audience to mentions, reading can't be given to everyone", %{
    account: account,
    me: me
  } do
    post = publish_post(me, "public")

    in_boundary_details(me, account, post, fn view ->
      change_audience(view, post, "mentions")

      view
      |> with_target(editor(post))
      |> render_click("toggle_action_allowed", %{"action" => "read", "allowed" => true})
    end)

    guest = Bonfire.Boundaries.Circles.get_id!(:guest)
    refute Acls.object_custom_acl_grants?(post, [guest], :read, true)
  end

  # an admin may edit shared presets, which must not reach a post's own ACL
  test "an instance admin can't give everyone reading on a mentions post that has its own ACL" do
    account = fake_account!()
    admin = fake_admin!(account)
    post = publish_post(admin, "public")

    in_boundary_details(admin, account, post, fn view ->
      view
      |> element("#{editor(post)} [data-role=action_toggle_reply]")
      |> render_click()

      change_audience(view, post, "mentions")
    end)

    {:ok, acl} = Acls.get_object_custom_acl(post)

    in_boundary_details(admin, account, post, fn view ->
      assert has_element?(view, "#{editor(acl)} [data-role=action_toggle_read][disabled]")

      view
      |> with_target(editor(acl))
      |> render_click("toggle_action_allowed", %{"action" => "read", "allowed" => true})
    end)

    guest = Bonfire.Boundaries.Circles.get_id!(:guest)
    refute Acls.object_custom_acl_grants?(post, [guest], :read, true)
    refute Bonfire.Boundaries.can?(fake_user!(fake_account!()), :read, post)
  end

  test "someone who may only configure the post can edit its boundary, and sees their own permissions",
       %{me: me} do
    post = publish_post(me, "public")
    account = fake_account!()
    moderator = fake_user!(account)
    {:ok, acl} = Acls.create(%{named: %{name: "moderators"}}, current_user: me)
    Bonfire.Boundaries.Grants.grant(moderator.id, acl.id, [:configure], true, current_user: me)
    Bonfire.Boundaries.Controlleds.add_acls(post.id, [acl.id], current_user: me)

    conn(user: moderator, account: account)
    |> visit("/post/#{post.id}")
    |> open_boundary_details()
    |> assert_has("button", text: "Edit boundaries")
    |> assert_has("[data-role=your_permissions]", text: "configure")
    |> refute_has("[data-id=boundary_details]", text: "You have full control")
  end

  defp editor(%Bonfire.Data.AccessControl.Acl{id: id}),
    do: "#customize_boundary_set_acl_#{id}_#{id}"

  defp editor(post), do: "#customize_boundary_set_acl_#{post.id}"

  # reading off for everyone, then allowed for local users
  defp allow_locals_to_read_only(view, editor) do
    local = Bonfire.Boundaries.Circles.get_id!(:local)
    view |> element("#{editor} [data-role=action_toggle_read]") |> render_click()

    view
    |> with_target(editor)
    |> render_click("toggle_action_exception", %{"action" => "read", "circle_id" => local})

    local
  end

  defp change_audience(view, acl_or_post, preset) do
    view
    |> element("#boundaries_acl_set_acl_#{acl_or_post.id} button[phx-value-id=#{preset}]")
    |> render_click()
  end

  defp in_boundary_details(user, account, post, fun) do
    conn(user: user, account: account)
    |> visit("/post/#{post.id}")
    |> open_boundary_details()
    |> PhoenixTest.unwrap(fn view ->
      fun.(view)
      render(view)
    end)
  end

  defp toggle(me, account, post, editor, action) do
    in_boundary_details(me, account, post, fn view ->
      view
      |> element("#{editor} [data-role=action_toggle_#{action}]:not([disabled])")
      |> render_click()
    end)
  end

  defp open_boundary_details(session) do
    session
    |> open_more_menu()
    |> click_button("[data-id=boundary_details] [data-role=open_modal]", "Boundary details")
  end

  defp publish_post(user, boundary, opts \\ []) do
    {:ok, post} =
      Posts.publish(
        [
          current_user: user,
          post_attrs: %{post_content: %{html_body: opts[:body] || "test post"}},
          boundary: boundary
        ] ++ opts
      )

    post
  end
end
