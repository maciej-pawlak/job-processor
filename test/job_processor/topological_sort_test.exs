defmodule JobProcessor.TopologicalSortTest do
  use ExUnit.Case, async: true
  doctest JobProcessor.TopologicalSort
  import JobProcessor.TestHelpers

  alias JobProcessor.Task, as: TaskStruct
  alias JobProcessor.TopologicalSort, as: Topo

  describe "sort/1" do
    test "empty list returns empty order" do
      assert Topo.sort([]) == {:ok, []}
    end

    test "single task with no dependencies" do
      tasks = [%TaskStruct{name: "only", command: "echo only", requires: []}]
      assert {:ok, [t]} = Topo.sort(tasks)
      assert t.name == "only"
    end

    test "linear chain: a, then b depends on a, then c depends on b" do
      tasks = [
        %TaskStruct{name: "c", command: "echo c", requires: ["b"]},
        %TaskStruct{name: "b", command: "echo b", requires: ["a"]},
        %TaskStruct{name: "a", command: "echo a", requires: []}
      ]
      assert {:ok, ordered} = Topo.sort(tasks)
      assert Enum.map(ordered, & &1.name) == ["a", "b", "c"]
    end

    test "dependency tree: multiple tasks depend on same node" do
      # a, b and c all depend on nothing; d depends on a,b; e depends on b,c
      tasks = [
        %TaskStruct{name: "d", command: "echo d", requires: ["a", "b"]},
        %TaskStruct{name: "e", command: "echo e", requires: ["b", "c"]},
        %TaskStruct{name: "a", command: "echo a", requires: []},
        %TaskStruct{name: "b", command: "echo b", requires: []},
        %TaskStruct{name: "c", command: "echo c", requires: []}
      ]
      assert {:ok, ordered} = Topo.sort(tasks)
      names = Enum.map(ordered, & &1.name)
      assert "a" in names and "b" in names and "c" in names and "d" in names and "e" in names
      assert index(names, "a") < index(names, "d")
      assert index(names, "b") < index(names, "d")
      assert index(names, "b") < index(names, "e")
      assert index(names, "c") < index(names, "e")
    end

    test "plan example: task-1, task-3, task-2, task-4 order" do
      tasks = [
        %TaskStruct{name: "task-1", command: "echo 1", requires: []},
        %TaskStruct{name: "task-2", command: "echo 2", requires: ["task-3"]},
        %TaskStruct{name: "task-3", command: "echo 3", requires: ["task-1"]},
        %TaskStruct{name: "task-4", command: "echo 4", requires: []}
      ]
      assert {:ok, ordered} = Topo.sort(tasks)
      names = Enum.map(ordered, & &1.name)
      assert index(names, "task-1") < index(names, "task-3")
      assert index(names, "task-3") < index(names, "task-2")
      assert length(ordered) == 4
    end

    test "cycle of two: a -> b -> a" do
      tasks = [
        %TaskStruct{name: "a", command: "echo a", requires: ["b"]},
        %TaskStruct{name: "b", command: "echo b", requires: ["a"]}
      ]
      assert Topo.sort(tasks) == {:error, "Cycle detected: a -> b -> a"}
    end

    test "cycle of three: a -> b -> c -> a" do
      tasks = [
        %TaskStruct{name: "a", command: "x", requires: ["c"]},
        %TaskStruct{name: "b", command: "y", requires: ["a"]},
        %TaskStruct{name: "c", command: "z", requires: ["b"]}
      ]
      assert {:error, msg} = Topo.sort(tasks)
      assert msg =~ "Cycle detected"
      assert msg =~ "a" and msg =~ "b" and msg =~ "c"
    end

    test "self-cycle: task requires itself" do
      tasks = [%TaskStruct{name: "x", command: "echo x", requires: ["x"]}]
      assert Topo.sort(tasks) == {:error, "Cycle detected: x -> x"}
    end

    test "multiple levels, no cycle" do
      tasks = [
        %TaskStruct{name: "L0", command: "echo L0", requires: []},
        %TaskStruct{name: "L1a", command: "echo L1a", requires: ["L0"]},
        %TaskStruct{name: "L1b", command: "echo L1b", requires: ["L0"]},
        %TaskStruct{name: "L2", command: "echo L2", requires: ["L1a", "L1b"]}
      ]
      assert {:ok, ordered} = Topo.sort(tasks)
      names = Enum.map(ordered, & &1.name)
      assert index(names, "L0") < index(names, "L1a")
      assert index(names, "L0") < index(names, "L1b")
      assert index(names, "L1a") < index(names, "L2")
      assert index(names, "L1b") < index(names, "L2")
    end
  end

end
