defmodule JobProcessor.Task do
  @moduledoc """
  Task model plus JSON body parsing and validation.

  Structure: `%JobProcessor.Task{name: String.t(), command: String.t(), requires: [String.t()]}`
  """

  defstruct [:name, :command, requires: []]

  @type t :: %__MODULE__{
          name: String.t(),
          command: String.t(),
          requires: [String.t()]
        }

  @doc """
  Parses and validates JSON body (map with "tasks" key).

  - Normalizes each task: `requires` defaults to `[]`.
  - Required fields: `name`, `command`.
  - Validates: no duplicate names, all references in `requires` must exist.

  ## Examples

      iex> JobProcessor.Task.parse_and_validate(%{"tasks" => [%{"name" => "a", "command" => "echo a"}]})
      {:ok, [%JobProcessor.Task{name: "a", command: "echo a", requires: []}]}

      iex> JobProcessor.Task.parse_and_validate(%{})
      {:error, "Missing field: tasks"}

      iex> JobProcessor.Task.parse_and_validate(%{"tasks" => [%{"command" => "x"}]})
      {:error, "Missing required field: name"}

  """
  @spec parse_and_validate(body :: map()) ::
          {:ok, [t()]} | {:error, String.t()}
  def parse_and_validate(%{"tasks" => tasks}) when is_list(tasks) do
    tasks
    |> normalize_tasks()
    |> validate_tasks()
  end

  def parse_and_validate(_), do: {:error, "Missing field: tasks"}

  defp normalize_tasks(items) do
    Enum.map(items, fn item ->
      %{
        name: get_string(item, "name"),
        command: get_string(item, "command"),
        requires: get_requires(item)
      }
    end)
  end

  defp get_string(map, key) when is_map(map) do
    case Map.get(map, key) do
      nil -> nil
      s when is_binary(s) -> s
      _ -> nil
    end
  end

  defp get_string(_, _), do: nil

  defp get_requires(%{} = map) do
    case Map.get(map, "requires") do
      list when is_list(list) ->
        list |> Enum.filter(&is_binary/1) |> Enum.uniq()

      _ ->
        []
    end
  end

  defp get_requires(_), do: []

  defp validate_tasks(normalized) do
    with :ok <- validate_required_fields(normalized),
         :ok <- validate_unique_names(normalized),
         :ok <- validate_references(normalized) do
      tasks =
        Enum.map(normalized, fn t ->
          %__MODULE__{name: t.name, command: t.command, requires: t.requires}
        end)

      {:ok, tasks}
    end
  end

  defp validate_required_fields(tasks) do
    case Enum.find(tasks, fn t ->
           is_nil(t.name) or t.name == "" or is_nil(t.command) or t.command == ""
         end) do
      nil ->
        :ok

      t ->
        if is_nil(t.name) or t.name == "",
          do: {:error, "Missing required field: name"},
          else: {:error, "Missing required field: command"}
    end
  end

  defp validate_unique_names(tasks) do
    tasks
    |> Enum.reduce_while(MapSet.new(), fn t, seen ->
      if MapSet.member?(seen, t.name),
        do: {:halt, {:error, "Duplicate task name: #{t.name}"}},
        else: {:cont, MapSet.put(seen, t.name)}
    end)
    |> case do
      %MapSet{} -> :ok
      error -> error
    end
  end

  defp validate_references(tasks) do
    names_set = MapSet.new(Enum.map(tasks, & &1.name))

    Enum.find_value(tasks, :ok, fn t ->
      unknown =
        Enum.find(t.requires, fn req ->
          not MapSet.member?(names_set, req)
        end)

      if unknown, do: {:error, "Unknown dependency: #{unknown}"}, else: nil
    end)
  end
end
