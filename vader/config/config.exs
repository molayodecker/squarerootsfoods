# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :vader,
  ecto_repos: [Vader.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :vader, VaderWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: VaderWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Vader.PubSub,
  live_view: [signing_salt: "rywmkVXR"]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Read at compile time by mix sentry.package_source_code. The DSN stays in runtime.exs.
config :sentry,
  enable_source_code_context: true,
  root_source_code_paths: [File.cwd!()],
  in_app_otp_apps: [:vader]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
