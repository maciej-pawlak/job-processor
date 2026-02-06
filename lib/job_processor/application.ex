defmodule JobProcessor.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children =
      if Application.get_env(:job_processor, :start_server, true) do
        port = Application.get_env(:job_processor, :port, 4000)
        [{Plug.Cowboy, scheme: :http, plug: JobProcessor.Router, options: [port: port]}]
      else
        []
      end

    opts = [strategy: :one_for_one, name: JobProcessor.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
