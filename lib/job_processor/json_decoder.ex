defmodule JobProcessor.JsonDecoder do
  @moduledoc """
  JSON decoder for Plug.Parsers that does not raise on invalid JSON.
  On invalid JSON, sets body_params to a special map that the router detects
  and responds to with 400 and a JSON error body.
  """
  @invalid_sentinel "__invalid_json__"

  def decode!(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, data} when is_map(data) -> data
      {:ok, other} -> %{"_json" => other}
      {:error, _} -> %{@invalid_sentinel => true}
    end
  end

  def invalid?(body_params) when is_map(body_params), do: Map.has_key?(body_params, @invalid_sentinel)
  def invalid?(_), do: false
end
