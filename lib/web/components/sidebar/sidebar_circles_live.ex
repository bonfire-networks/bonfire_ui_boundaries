defmodule Bonfire.UI.Boundaries.SidebarCirclesLive do
  use Bonfire.UI.Common.Web, :stateful_component
  alias Bonfire.Boundaries.LiveHandler

  declare_nav_component("Links to user's personal and subscribed circles",
    exclude_from_nav: false
  )

  declare_module_optional(l("Circles list in sidebar nav"),
    default: :disabled
  )

  # read in this component's template
  Settings.declare_key([:ui, :sidebar, :disable_collapsible],
    category: :interface,
    name: l("Disable collapsible sidebar navigation"),
    description:
      l(
        "When enabled, sidebar navigation sections (Feeds, Circles) are always expanded and cannot be collapsed."
      ),
    scopes: [:instance],
    access: [read: :edit],
    type: :boolean
  )

  def update(assigns, %{assigns: %{circles: _}} = socket) do
    debug("already loaded")

    {:ok,
     socket
     |> assign(assigns)}
  end

  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)

    # scope = LiveHandler.scope_origin(assigns, socket)
    # |> IO.inspect
    %{page_info: page_info, edges: circles} =
      if circles =
           e(assigns(socket), :__context__, :my_circles, nil) || assigns(socket)[:my_circles] do
        debug("my_circles was preloaded at top level")
        %{page_info: nil, edges: circles}
      else
        my_circles(current_user_or_id(socket))
      end

    # Always append the suggested profiles circle if not already present # TODO: add a way to hide in settings?
    # suggested = Bonfire.Boundaries.Circles.get_built_in(:suggested_profiles)

    {:ok,
     socket
     |> assign(
       loaded: true,
       # ++ [suggested],
       circles: circles,
       page_info: page_info
       #  settings_section_title: "Create and manage your circles",
       #  settings_section_description: "Create and manage your circles."
     )}
  end

  def my_circles(scope, _attrs \\ nil) do
    circles =
      Bonfire.Boundaries.Circles.list_my_for_sidebar(scope,
        exclude_stereotypes: true,
        exclude_built_ins: true
      )

    # Return in expected format (no pagination needed for sidebar - users have few circles)
    %{page_info: nil, edges: circles}
  end
end
