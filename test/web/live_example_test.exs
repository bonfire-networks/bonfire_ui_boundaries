defmodule Bonfire.UI.Boundaries.LiveExampleTest do
  use Bonfire.UI.Boundaries.ConnCase, async: true

  @fixtures Path.expand("../fixtures/docs", __DIR__)

  # the docs folder is `docs/exdoc` as built by `just docs`, which tests do not run
  setup do
    Process.put([:bonfire_common, Bonfire.Common.Docs, :dir], @fixtures)
    :ok
  end

  test "a guide shows the permission toggle live, and clicking it changes it as on the real screen" do
    conn()
    |> visit("/docs/quote-toggle")
    |> assert_has("[data-role=live_example] [data-id=guest_quote_can].bg-success")
    |> click_button("[data-role=live_example] [data-id=guest_quote_cannot]", "Cannot")
    |> assert_has("[data-role=live_example] [data-id=guest_quote_cannot].bg-error")
    |> refute_has("[data-role=live_example] [data-id=guest_quote_can].bg-success")
  end
end
