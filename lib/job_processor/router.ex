defmodule JobProcessor.Router do
  @moduledoc """
  Plug router: POST /jobs with JSON body, returns ordered tasks as JSON or bash script.
  """
  use Plug.Router

  plug Plug.Logger
  plug Plug.Parsers,
    parsers: [:json],
    pass: ["application/json"],
    json_decoder: {JobProcessor.JsonDecoder, :decode!, []},
    length: 1_000_000

  plug :match
  plug :dispatch

  post "/jobs" do
    handle_jobs(conn)
  end

  match _ do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(404, Jason.encode!(%{"error" => "Not Found"}))
  end

  defp handle_jobs(conn) do
    raw_body = conn.body_params
    want_bash? = bash_format?(conn)

    with {:ok, parsed_body} <- body_or_error(raw_body),
         {:ok, tasks} <- JobProcessor.Task.parse_and_validate(parsed_body),
         {:ok, ordered} <- JobProcessor.TopologicalSort.sort(tasks) do
      if want_bash?, do: send_bash(conn, ordered), else: send_json(conn, ordered)
    else
      {:error, {status, msg}} -> send_error(conn, status, msg)
      {:error, msg} -> send_error(conn, error_status(msg), msg)
    end
  end

  defp body_or_error(body) do
    if JobProcessor.JsonDecoder.invalid?(body), do: {:error, {400, "Invalid JSON"}}, else: {:ok, body}
  end

  # 400: invalid JSON, missing "tasks" (bad request / malformed input)
  # 422: validation & business errors (cycle, duplicate name, unknown dependency, missing required field)
  defp error_status(msg) do
    if String.starts_with?(msg, "Missing field:"), do: 400, else: 422
  end

  defp send_error(conn, status, msg) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(%{"error" => msg}))
  end

  defp bash_format?(conn) do
    conn.query_params["format"] == "bash"
  end

  defp send_json(conn, tasks) do
    payload =
      Enum.map(tasks, fn t ->
        %{"name" => t.name, "command" => t.command, "requires" => t.requires}
      end)

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, Jason.encode!(%{"tasks" => payload}))
  end

  defp send_bash(conn, tasks) do
    lines = ["#!/usr/bin/env bash" | Enum.map(tasks, & &1.command)]
    body = Enum.join(lines, "\n") <> "\n"

    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, body)
  end
end
