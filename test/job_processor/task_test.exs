defmodule JobProcessor.TaskTest do
  use ExUnit.Case, async: true
  doctest JobProcessor.Task

  describe "parse_and_validate/1" do
    test "returns error when tasks key is missing" do
      assert JobProcessor.Task.parse_and_validate(%{}) == {:error, "Missing field: tasks"}
      assert JobProcessor.Task.parse_and_validate(%{"other" => []}) == {:error, "Missing field: tasks"}
    end

    test "returns error when tasks is not a list" do
      assert JobProcessor.Task.parse_and_validate(%{"tasks" => "x"}) == {:error, "Missing field: tasks"}
      assert JobProcessor.Task.parse_and_validate(%{"tasks" => nil}) == {:error, "Missing field: tasks"}
    end

    test "accepts valid single task without requires" do
      body = %{"tasks" => [%{"name" => "task-1", "command" => "echo hello"}]}
      assert {:ok, [t]} = JobProcessor.Task.parse_and_validate(body)
      assert t.name == "task-1"
      assert t.command == "echo hello"
      assert t.requires == []
    end

    test "normalizes requires to empty list when missing" do
      body = %{"tasks" => [%{"name" => "a", "command" => "cmd"}]}
      assert {:ok, [t]} = JobProcessor.Task.parse_and_validate(body)
      assert t.requires == []
    end

    test "accepts task with requires" do
      body = %{
        "tasks" => [
          %{"name" => "first", "command" => "echo first"},
          %{"name" => "second", "command" => "echo second", "requires" => ["first"]}
        ]
      }

      assert {:ok, tasks} = JobProcessor.Task.parse_and_validate(body)
      assert length(tasks) == 2
      [t1, t2] = tasks
      assert t1.requires == []
      assert t2.requires == ["first"]
    end

    test "filters non-strings and deduplicates requires" do
      body = %{
        "tasks" => [
          %{"name" => "a", "command" => "cmd"},
          %{"name" => "b", "command" => "cmd", "requires" => ["a", 1, nil, "a"]}
        ]
      }

      assert {:ok, [_, t2]} = JobProcessor.Task.parse_and_validate(body)
      assert t2.requires == ["a"]
    end

    test "returns error when name is missing" do
      body = %{"tasks" => [%{"command" => "echo x"}]}
      assert JobProcessor.Task.parse_and_validate(body) == {:error, "Missing required field: name"}
    end

    test "returns error when command is missing" do
      body = %{"tasks" => [%{"name" => "x"}]}
      assert JobProcessor.Task.parse_and_validate(body) == {:error, "Missing required field: command"}
    end

    test "returns error when name is empty" do
      body = %{"tasks" => [%{"name" => "", "command" => "cmd"}]}
      assert JobProcessor.Task.parse_and_validate(body) == {:error, "Missing required field: name"}
    end

    test "returns error on duplicate task name" do
      body = %{
        "tasks" => [
          %{"name" => "dup", "command" => "cmd1"},
          %{"name" => "dup", "command" => "cmd2"}
        ]
      }

      assert JobProcessor.Task.parse_and_validate(body) == {:error, "Duplicate task name: dup"}
    end

    test "returns error when requires references non-existent task" do
      body = %{
        "tasks" => [
          %{"name" => "a", "command" => "cmd", "requires" => ["missing"]}
        ]
      }

      assert JobProcessor.Task.parse_and_validate(body) == {:error, "Unknown dependency: missing"}
    end

    test "plan example: task-1, task-3, task-2, task-4" do
      body = %{
        "tasks" => [
          %{"name" => "task-1", "command" => "echo 1"},
          %{"name" => "task-2", "command" => "echo 2", "requires" => ["task-3"]},
          %{"name" => "task-3", "command" => "echo 3", "requires" => ["task-1"]},
          %{"name" => "task-4", "command" => "echo 4"}
        ]
      }

      assert {:ok, tasks} = JobProcessor.Task.parse_and_validate(body)
      names = Enum.map(tasks, & &1.name)
      assert names == ["task-1", "task-2", "task-3", "task-4"]
      [t1, t2, t3, t4] = tasks
      assert t1.requires == []
      assert t2.requires == ["task-3"]
      assert t3.requires == ["task-1"]
      assert t4.requires == []
    end
  end
end
