defmodule JobProcessor.RouterTest do
  use ExUnit.Case, async: true
  import Plug.Test
  import Plug.Conn
  import JobProcessor.TestHelpers

  alias JobProcessor.Router

  @opts Router.init([])

  @pdf_request %{
    "tasks" => [
      %{"name" => "task-1", "command" => "touch /tmp/file1"},
      %{"name" => "task-2", "command" => "cat /tmp/file1", "requires" => ["task-3"]},
      %{"name" => "task-3", "command" => "echo 'Hello World!' > /tmp/file1", "requires" => ["task-1"]},
      %{"name" => "task-4", "command" => "rm /tmp/file1", "requires" => ["task-2", "task-3"]}
    ]
  }

  @pdf_expected_order ["task-1", "task-3", "task-2", "task-4"]
  @pdf_expected_commands ["touch /tmp/file1", "echo 'Hello World!' > /tmp/file1", "cat /tmp/file1", "rm /tmp/file1"]

  describe "POST /jobs" do
    test "returns 200 and ordered tasks as JSON" do
      body = %{
        "tasks" => [
          %{"name" => "task-2", "command" => "echo 2", "requires" => ["task-3"]},
          %{"name" => "task-1", "command" => "echo 1", "requires" => []},
          %{"name" => "task-3", "command" => "echo 3", "requires" => ["task-1"]},
          %{"name" => "task-4", "command" => "echo 4", "requires" => []}
        ]
      }

      conn = post_jobs(body)

      assert conn.status == 200
      assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]

      resp = Jason.decode!(conn.resp_body)
      names = Enum.map(resp["tasks"], & &1["name"])
      assert index(names, "task-1") < index(names, "task-3")
      assert index(names, "task-3") < index(names, "task-2")
      assert length(names) == 4
    end

    test "returns 200 with empty list when tasks list is empty" do
      conn = post_jobs(%{"tasks" => []})

      assert conn.status == 200

      resp = Jason.decode!(conn.resp_body)
      assert resp["tasks"] == []
    end

    test "returns bash script when format=bash" do
      body = %{
        "tasks" => [
          %{"name" => "a", "command" => "echo a", "requires" => []},
          %{"name" => "b", "command" => "echo b", "requires" => ["a"]}
        ]
      }

      conn = post_jobs(body, "?format=bash")

      assert conn.status == 200
      assert get_resp_header(conn, "content-type") == ["text/plain; charset=utf-8"]
      assert conn.resp_body =~ "#!/usr/bin/env bash"
      assert conn.resp_body =~ "echo a"
      assert conn.resp_body =~ "echo b"
      assert String.ends_with?(conn.resp_body, "\n")
      # Order: a before b (a appears before b in body)
      lines = String.split(conn.resp_body, "\n", trim: true)
      a_idx = Enum.find_index(lines, &(&1 == "echo a"))
      b_idx = Enum.find_index(lines, &(&1 == "echo b"))
      assert a_idx != nil and b_idx != nil and a_idx < b_idx
    end

    test "returns 400 when tasks key is missing" do
      conn = post_jobs_raw("{}")

      assert conn.status == 400
      resp = Jason.decode!(conn.resp_body)
      assert resp["error"] =~ "Missing field"
    end

    test "returns 400 when body is invalid JSON" do
      conn = post_jobs_raw("{ invalid }")

      assert conn.status == 400
      resp = Jason.decode!(conn.resp_body)
      assert resp["error"] == "Invalid JSON"
    end

    test "returns 422 on cycle" do
      body = %{
        "tasks" => [
          %{"name" => "a", "command" => "x", "requires" => ["b"]},
          %{"name" => "b", "command" => "y", "requires" => ["a"]}
        ]
      }

      conn = post_jobs(body)

      assert conn.status == 422
      resp = Jason.decode!(conn.resp_body)
      assert resp["error"] =~ "Cycle detected"
    end

    test "returns 422 on duplicate task name" do
      body = %{
        "tasks" => [
          %{"name" => "dup", "command" => "echo 1", "requires" => []},
          %{"name" => "dup", "command" => "echo 2", "requires" => []}
        ]
      }

      conn = post_jobs(body)

      assert conn.status == 422
      resp = Jason.decode!(conn.resp_body)
      assert resp["error"] =~ "Duplicate task name"
    end

    test "returns 422 on unknown dependency" do
      body = %{
        "tasks" => [
          %{"name" => "a", "command" => "echo a", "requires" => ["missing"]}
        ]
      }

      conn = post_jobs(body)

      assert conn.status == 422
      resp = Jason.decode!(conn.resp_body)
      assert resp["error"] =~ "Unknown dependency"
    end

    test "returns 422 when required field is missing" do
      conn = post_jobs(%{"tasks" => [%{"name" => "a"}]})

      assert conn.status == 422
      resp = Jason.decode!(conn.resp_body)
      assert resp["error"] =~ "Missing required field"
    end
  end

  describe "PDF example" do
    test "JSON response: status 200, tasks in order task-1, task-3, task-2, task-4 with exact commands" do
      conn = post_jobs(@pdf_request)

      assert conn.status == 200
      assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]

      resp = Jason.decode!(conn.resp_body)
      tasks = resp["tasks"]
      assert length(tasks) == 4

      names = Enum.map(tasks, & &1["name"])
      assert names == @pdf_expected_order

      commands = Enum.map(tasks, & &1["command"])
      assert commands == @pdf_expected_commands
    end

    test "bash format: shebang and four commands in execution order" do
      conn = post_jobs(@pdf_request, "?format=bash")

      assert conn.status == 200
      assert get_resp_header(conn, "content-type") == ["text/plain; charset=utf-8"]
      assert String.ends_with?(conn.resp_body, "\n")

      lines = String.split(conn.resp_body, "\n", trim: true)
      assert hd(lines) == "#!/usr/bin/env bash"

      command_lines = Enum.drop(lines, 1)
      assert command_lines == @pdf_expected_commands
    end
  end

  describe "other routes" do
    test "returns 404 as JSON for GET /jobs" do
      conn = conn(:get, "/jobs") |> Router.call(@opts)
      assert conn.status == 404
      assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]
      resp = Jason.decode!(conn.resp_body)
      assert resp["error"] == "Not Found"
    end

    test "returns 404 as JSON for unknown path" do
      conn = conn(:post, "/other", "{}") |> Router.call(@opts)
      assert conn.status == 404
      assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]
      resp = Jason.decode!(conn.resp_body)
      assert resp["error"] == "Not Found"
    end
  end

  describe "edge cases" do
    test "returns JSON error even when format=bash and input is invalid" do
      conn = post_jobs(%{"tasks" => [%{"name" => "a", "command" => "x", "requires" => ["missing"]}]}, "?format=bash")

      assert conn.status == 422
      assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]
      resp = Jason.decode!(conn.resp_body)
      assert resp["error"] =~ "Unknown dependency"
    end

    test "accepts task with explicit empty requires list" do
      body = %{"tasks" => [%{"name" => "a", "command" => "echo a", "requires" => []}]}

      conn = post_jobs(body)

      assert conn.status == 200
      resp = Jason.decode!(conn.resp_body)
      assert [%{"name" => "a", "requires" => []}] = resp["tasks"]
    end
  end

  defp post_jobs(body, query_string \\ "") do
    post_jobs_raw(Jason.encode!(body), query_string)
  end

  defp post_jobs_raw(raw_body, query_string \\ "") do
    conn(:post, "/jobs" <> query_string, raw_body)
    |> put_req_header("content-type", "application/json")
    |> Router.call(@opts)
  end
end
