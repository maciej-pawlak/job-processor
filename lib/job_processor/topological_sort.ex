defmodule JobProcessor.TopologicalSort do
  @moduledoc """
  Topological sort of tasks by dependencies (DFS post-order).
  Returns execution order or `{:error, reason}` when a cycle is detected.
  """

  alias JobProcessor.Task, as: TaskStruct

  @type task_list :: [TaskStruct.t()]

  @doc """
  Sorts tasks so that every task appears after all of its dependencies.

  Uses DFS with post-order; detects cycles and returns a descriptive error.

  ## Examples

      iex> tasks = [%JobProcessor.Task{name: "a", command: "echo a", requires: []}]
      iex> JobProcessor.TopologicalSort.sort(tasks)
      {:ok, [%JobProcessor.Task{name: "a", command: "echo a", requires: []}]}

      iex> tasks = [
      ...>   %JobProcessor.Task{name: "b", command: "echo b", requires: ["a"]},
      ...>   %JobProcessor.Task{name: "a", command: "echo a", requires: []}
      ...> ]
      iex> {:ok, ordered} = JobProcessor.TopologicalSort.sort(tasks)
      iex> Enum.map(ordered, & &1.name)
      ["a", "b"]

      iex> tasks = [
      ...>   %JobProcessor.Task{name: "a", command: "x", requires: ["b"]},
      ...>   %JobProcessor.Task{name: "b", command: "y", requires: ["a"]}
      ...> ]
      iex> JobProcessor.TopologicalSort.sort(tasks)
      {:error, "Cycle detected: a -> b -> a"}

  """
  @spec sort(task_list()) :: {:ok, task_list()} | {:error, String.t()}
  def sort(tasks) when is_list(tasks) do
    by_name = Map.new(tasks, fn t -> {t.name, t} end)

    visited = MapSet.new()
    path = {[], MapSet.new()}
    result = []

    case dfs_all(tasks, by_name, visited, path, result) do
      {:ok, ordered} -> {:ok, Enum.reverse(ordered)}
      {:error, _} = err -> err
    end
  end

  defp dfs_all([], _by_name, _visited, _path, result), do: {:ok, result}

  defp dfs_all([t | rest], by_name, visited, path, result) do
    if MapSet.member?(visited, t.name) do
      dfs_all(rest, by_name, visited, path, result)
    else
      case dfs_visit(t.name, by_name, visited, path, result) do
        {:ok, new_visited, new_result} ->
          dfs_all(rest, by_name, new_visited, path, new_result)

        {:error, _} = err ->
          err
      end
    end
  end

  defp dfs_visit(name, by_name, visited, {path_list, path_set}, result) do
    if MapSet.member?(path_set, name) do
      cycle = cycle_path(path_list, name)
      {:error, "Cycle detected: #{Enum.join(cycle, " -> ")}"}
    else
      task = Map.fetch!(by_name, name)
      path_new = {[name | path_list], MapSet.put(path_set, name)}

      case dfs_deps(task.requires, by_name, visited, path_new, result) do
        {:ok, visited_after, result_after} ->
          result_final = [task | result_after]
          visited_final = MapSet.put(visited_after, name)
          {:ok, visited_final, result_final}

        {:error, _} = err ->
          err
      end
    end
  end

  defp dfs_deps([], _by_name, visited, _path, result), do: {:ok, visited, result}

  defp dfs_deps([dep | rest], by_name, visited, path, result) do
    if MapSet.member?(visited, dep) do
      dfs_deps(rest, by_name, visited, path, result)
    else
      case dfs_visit(dep, by_name, visited, path, result) do
        {:ok, visited_after, result_after} ->
          dfs_deps(rest, by_name, visited_after, path, result_after)

        {:error, _} = err ->
          err
      end
    end
  end

  defp cycle_path(path, cycle_start) do
    # path is [current, parent, grandparent, ...]; we found cycle_start in path
    segment = take_until(path, cycle_start)
    Enum.reverse(segment) ++ [cycle_start]
  end

  defp take_until([], _target), do: []
  defp take_until([h | _], h), do: [h]
  defp take_until([h | t], target), do: [h | take_until(t, target)]
end
