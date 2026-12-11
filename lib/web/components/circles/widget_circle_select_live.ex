defmodule Bonfire.UI.Boundaries.WidgetCircleSelectLive do
  @moduledoc "The \"Circle shown on the dashboard\" select, rendered by the dashboard settings inside their own form: it writes `[widget_module, :circle]` through `Bonfire.Common.Settings:set`, offering the viewer's circles and an option for none (what none means is the widget's: its `no_circle_label/0`, else \"No circle\"). Keyed by the widget, so `Bonfire.UI.Boundaries.WidgetCircleMembersLive` and `Bonfire.Gatherings.Web.WidgetUpcomingEventsLive` can each show a different circle."
  use Bonfire.UI.Common.Web, :stateless_component

  prop id, :string, default: "widget-circle-select"
  prop scope, :any, default: nil
  @doc "The widget whose circle this is (passed by `Bonfire.UI.Common.WidgetEditControlsLive`)."
  prop widget_module, :atom, required: true

  data options, :list, default: []
  data circle, :any, default: nil

  def render(assigns) do
    assigns
    |> assign(
      options: [{"", no_circle_label(assigns.widget_module)} | options(assigns)],
      circle: chosen(assigns.widget_module, assigns.scope, assigns)
    )
    |> render_sface()
  end

  @doc "The name of the circle the widget shows (nil when none), for edit mode's tile: the viewer's, or with `:instance` the instance's default."
  def current_label(context, scope, widget_module) do
    # the circles are only listed when one is chosen
    with circle when circle not in [nil, ""] <- chosen(widget_module, scope, context) do
      Enum.find_value(options(context), fn {id, name} -> id == circle && name end)
    end
  end

  # eg. "All events" for a widget that shows everything without a circle, where "No circle" would read as nothing
  defp no_circle_label(widget_module),
    do: maybe_apply(widget_module, :no_circle_label, [], fallback_return: l("No circle"))

  defp options(context) do
    context
    |> current_user()
    |> Bonfire.Boundaries.Circles.list_my_for_sidebar(
      exclude_stereotypes: true,
      exclude_built_ins: true
    )
    |> Enum.map(&{id(&1), e(&1, :named, :name, nil) || l("Untitled circle")})
  end

  defp chosen(widget_module, scope, context) do
    Bonfire.Common.Settings.get(
      [widget_module, :circle],
      nil,
      Bonfire.Common.Settings.LiveHandler.scoped(scope, context[:__context__] || context)
    )
  end
end
