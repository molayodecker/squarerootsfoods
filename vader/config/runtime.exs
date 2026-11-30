import Config

# Development reads vader/.env. A variable already set in the shell wins.
# Production keeps using the process environment.
if config_env() == :dev do
  env_file = Path.expand("../.env", __DIR__)

  if File.exists?(env_file) do
    unwrap = fn value ->
      value = String.trim(value)

      cond do
        String.starts_with?(value, "\"") and String.ends_with?(value, "\"") ->
          String.slice(value, 1..-2//1)

        String.starts_with?(value, "'") and String.ends_with?(value, "'") ->
          String.slice(value, 1..-2//1)

        true ->
          value
      end
    end

    env_file
    |> File.read!()
    |> String.split("\n")
    |> Enum.each(fn line ->
      line = String.trim(line)

      cond do
        line == "" or String.starts_with?(line, "#") ->
          :ok

        true ->
          line = String.replace_prefix(line, "export ", "")

          case String.split(line, "=", parts: 2) do
            [key, value] ->
              key = String.trim(key)

              if key != "" and System.get_env(key) in [nil, ""] do
                System.put_env(key, unwrap.(value))
              end

            _ ->
              :ok
          end
      end
    end)
  end
end

database_config = fn default_database ->
  socket_options = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  base =
    case System.get_env("DATABASE_URL") do
      url when is_binary(url) and url != "" ->
        [url: url, socket_options: socket_options]

      _ ->
        [
          username: System.get_env("PGUSER") || System.get_env("USER") || "postgres",
          password: System.get_env("PGPASSWORD") || "",
          hostname: System.get_env("PGHOST") || "localhost",
          port: String.to_integer(System.get_env("PGPORT") || "5432"),
          database: System.get_env("PGDATABASE") || default_database,
          socket_options: socket_options
        ]
    end

  case System.get_env("POOL_SIZE") do
    nil -> base
    pool -> Keyword.put(base, :pool_size, String.to_integer(pool))
  end
end

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/vader start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :vader, VaderWeb.Endpoint, server: true
end

if config_env() == :dev do
  config :vader, VaderWeb.Endpoint,
    http: [ip: {0, 0, 0, 0}, port: String.to_integer(System.get_env("PORT") || "8080")]

  if secret = System.get_env("SECRET_KEY_BASE") do
    config :vader, VaderWeb.Endpoint, secret_key_base: secret
  end

  config :vader, Vader.Repo, database_config.("vader_dev")
end

if config_env() != :test do
  config :sentry,
    dsn:
      System.get_env("SENTRY_DSN") ||
        "https://4d488035992434cf57ac9bc5fa76ccfe@o4510878360731648.ingest.us.sentry.io/4512519350190080",
    environment_name: config_env(),
    enable_source_code_context: true,
    root_source_code_paths: [File.cwd!()],
    in_app_otp_apps: [:vader],
    traces_sample_rate: if(config_env() == :prod, do: 0.1, else: 1.0),
    release: System.get_env("SENTRY_RELEASE") || "vader@0.1.0",
    logs: [level: :info, metadata: [:request_id]]

  config :opentelemetry, span_processor: {Sentry.OpenTelemetry.SpanProcessor, []}
  config :opentelemetry, sampler: {Sentry.OpenTelemetry.Sampler, []}

  config :opentelemetry,
    text_map_propagators: [:trace_context, :baggage, Sentry.OpenTelemetry.Propagator]
end

config :vader,
  paystack_secret: System.get_env("PAYSTACK_SECRET_KEY"),
  public_base_url: System.get_env("PUBLIC_BASE_URL") || "https://vader.fly.dev",
  cash_enabled: System.get_env("CASH_ENABLED") in ~w(1 true TRUE yes YES on ON),
  admin_email: System.get_env("ADMIN_EMAIL") || "operator@localhost",
  admin_password: System.get_env("ADMIN_PASSWORD") || "change-me"

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  fly_db? = String.contains?(database_url, "flympg.net")

  repo_opts = [
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "5"),
    socket_options: if(System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: [])
  ]

  repo_opts =
    if fly_db? do
      Keyword.merge(repo_opts,
        ssl: [
          verify: :verify_peer,
          cacerts: :public_key.cacerts_get(),
          customize_hostname_check: [
            match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
          ]
        ],
        max_lifetime: 540_000..600_000
      )
    else
      repo_opts
    end

  config :vader, Vader.Repo, repo_opts

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :vader, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :vader, VaderWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: String.to_integer(System.get_env("PORT") || "8080")
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :vader, VaderWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :vader, VaderWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end
