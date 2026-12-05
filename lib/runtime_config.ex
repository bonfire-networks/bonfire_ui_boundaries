defmodule Bonfire.UI.Boundaries.RuntimeConfig do
  use Bonfire.Common.Localise

  @behaviour Bonfire.Common.ConfigModule
  def config_module, do: true

  @doc """
  NOTE: you can override this default config in your app's `runtime.exs`, by placing similarly-named config keys below the `Bonfire.Common.Config.LoadExtensionsConfig.load_configs()` line
  """
  def config do
    import Config

    # config :bonfire_ui_boundaries,
    #   modularity: :disabled

    # Who may open each of this extension's instance settings tabs (`Bonfire.UI.Me.InstanceSettings`): `edit:` may change it, `read:` may only look. Keyword lists, so another extension or a flavour can override one field without restating the tab.
    config :bonfire_ui_me, Bonfire.UI.Me.InstanceSettings,
      tabs: [
        blocked: [access: [edit: :block, read: :mediate]],
        ghosted: [access: [edit: :block, read: :mediate]],
        silenced: [access: [edit: :block, read: :mediate]],
        remote_allow_list: [access: [edit: :block, read: :mediate]],
        # role changes are saved as instance settings, which need `:configure`
        roles: [access: [edit: :configure, read: :assign]],
        circles: [access: [edit: :assign]],
        acl: [access: [edit: :grant]],
        acls: [access: [edit: :grant]]
      ]
  end
end
