defmodule Expensify.Agent.Gemini do
  @base_url "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"

  def generate(history, tools, system_prompt) do
    api_key = Application.get_env(:expensify, :gemini)[:api_key]
    url = "#{@base_url}?key=#{api_key}"

    body = %{
      "contents" => history,
      "tools" => [%{"function_declarations" => tools}],
      "system_instruction" => %{"parts" => [%{"text" => system_prompt}]}
    }

    opts =
      case Application.get_env(:expensify, :req_gemini_plug) do
        nil -> [json: body]
        plug -> [json: body, plug: plug]
      end

    case Req.post(url, opts) do
      {:ok, %{status: 200, body: response}} ->
        parse_response(response)

      {:ok, %{status: _, body: err_body}} ->
        {:error, {:api_error, err_body}}

      {:error, reason} ->
        {:error, {:http_error, reason}}
    end
  end

  defp parse_response(body) do
    candidate = get_in(body, ["candidates", Access.at(0), "content"])

    if is_nil(candidate) do
      {:error, :no_candidate}
    else
      role = Map.get(candidate, "role", "model")
      parts = Map.get(candidate, "parts", [])
      content_entry = %{"role" => role, "parts" => parts}

      function_call_part = Enum.find(parts, &Map.has_key?(&1, "functionCall"))
      text_part = Enum.find(parts, &Map.has_key?(&1, "text"))

      cond do
        function_call_part != nil ->
          fc = Map.get(function_call_part, "functionCall")
          {:ok, {:function_call, fc["name"], fc["args"], content_entry}}

        text_part != nil ->
          {:ok, {:text, text_part["text"], content_entry}}

        true ->
          {:error, :empty_response}
      end
    end
  end
end
