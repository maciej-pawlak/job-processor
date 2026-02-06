defmodule JobProcessor.TestHelpers do
  @moduledoc false

  @doc "Returns the index of `elem` in `list` (shorthand for tests)."
  def index(list, elem), do: Enum.find_index(list, &(&1 == elem))
end
