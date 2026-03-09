defmodule Expensify.Agent.ReceiptOCR do
  @moduledoc false

  @base_url "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"

  @unified_prompt """
  Analyze this image carefully. First, determine if it shows a bank transfer or transaction (look for keywords like: transferencia, transfer, banco, wire, remittance, transaction ID, account number, IBAN, routing, enviado, recibido).

  If it IS a bank transfer, respond with ONLY this JSON (no markdown, no explanation):
  {"type": "transfer", "sender": "sender name or originating bank/person", "amount": 12.50, "currency": "USD or NIO", "date": "ISO 8601 date if visible, otherwise null"}

  If it is NOT a bank transfer (regular receipt, invoice, or purchase), respond with ONLY this JSON (no markdown, no explanation):
  {"type": "receipt", "merchant": "the merchant or store name", "amount": 12.50, "currency": "USD or NIO", "date": "ISO 8601 date if visible, otherwise null"}

  If you cannot determine a field, use null.
  """

  def extract(media_url) do
    with {:ok, image_bytes, mime_type} <- download_image(media_url),
         {:ok, result} <- call_gemini(image_bytes, mime_type) do
      {:ok, result}
    end
  end

  defp download_image(url) do
    config = Application.get_env(:expensify, :twilio, [])
    account_sid = Keyword.get(config, :account_sid)
    auth_token = Keyword.get(config, :auth_token)

    opts =
      [url: url, auth: {:basic, "#{account_sid}:#{auth_token}"}]
      |> maybe_add_plug(:req_media_plug)

    case Req.get(opts) do
      {:ok, %{status: 200, body: body, headers: headers}} ->
        mime_type = extract_content_type(headers)
        {:ok, body, mime_type}

      {:ok, %{status: status}} ->
        {:error, {:download_failed, status}}

      {:error, reason} ->
        {:error, {:download_error, reason}}
    end
  end

  defp extract_content_type(headers) do
    case Map.get(headers, "content-type") do
      [value | _] -> value |> String.split(";") |> List.first() |> String.trim()
      _ -> "image/jpeg"
    end
  end

  defp call_gemini(image_bytes, mime_type) do
    api_key = Application.get_env(:expensify, :gemini)[:api_key]
    url = "#{@base_url}?key=#{api_key}"

    body = %{
      "contents" => [
        %{
          "role" => "user",
          "parts" => [
            %{"inlineData" => %{"mimeType" => mime_type, "data" => Base.encode64(image_bytes)}},
            %{"text" => @unified_prompt}
          ]
        }
      ]
    }

    opts =
      [json: body]
      |> maybe_add_plug(:req_gemini_plug)

    case Req.post(url, opts) do
      {:ok, %{status: 200, body: response}} ->
        parse_gemini_response(response)

      {:ok, %{status: _, body: err_body}} ->
        {:error, {:api_error, err_body}}

      {:error, reason} ->
        {:error, {:http_error, reason}}
    end
  end

  defp parse_gemini_response(body) do
    text =
      get_in(body, ["candidates", Access.at(0), "content", "parts", Access.at(0), "text"])

    if is_nil(text) do
      {:error, :parse_failed}
    else
      case Jason.decode(text) do
        {:ok, result} ->
          {:ok, result}

        {:error, _} ->
          case Regex.run(~r/\{.*\}/s, text) do
            [json_str] ->
              case Jason.decode(json_str) do
                {:ok, result} -> {:ok, result}
                {:error, _} -> {:error, :parse_failed}
              end

            nil ->
              {:error, :parse_failed}
          end
      end
    end
  end

  defp maybe_add_plug(opts, env_key) do
    case Application.get_env(:expensify, env_key) do
      nil -> opts
      plug -> opts ++ [plug: plug]
    end
  end
end
