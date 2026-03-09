defmodule ExpensifyWeb.TwilioController do
  use ExpensifyWeb, :controller

  alias Expensify.Accounts
  alias Expensify.Agent
  alias Expensify.Agent.ReceiptOCR
  alias Expensify.Notifications.Twilio

  def inbound(conn, params) do
    case verify_signature(conn, params) do
      :ok ->
        handle_inbound(conn, params)

      :error ->
        conn
        |> put_status(403)
        |> text("Forbidden")
    end
  end

  defp handle_inbound(conn, params) do
    phone = params["From"] |> strip_whatsapp_prefix()

    case Accounts.get_authorized_user_by_phone(phone) do
      {:error, :not_found} ->
        Twilio.send_whatsapp(phone, "Sorry, you are not authorized to use this service.")
        send_resp(conn, 200, "")

      {:ok, user} ->
        dispatch_to_agent(phone, params, user)
        send_resp(conn, 200, "")
    end
  end

  defp dispatch_to_agent(phone, params, user) do
    num_media = parse_num_media(params["NumMedia"])

    if num_media > 0 do
      handle_media_message(phone, params["MediaUrl0"], user)
    else
      message = params["Body"] || ""
      Agent.dispatch(phone, message, user)
    end
  end

  defp handle_media_message(phone, media_url, user) do
    case ReceiptOCR.extract(media_url) do
      {:ok, result} ->
        message = build_media_message(result)
        Agent.dispatch(phone, message, user)

      {:error, _reason} ->
        Twilio.send_whatsapp(
          phone,
          "I could not read that receipt — what was the amount and merchant?"
        )
    end
  end

  defp build_media_message(%{"type" => "transfer"} = result) do
    build_transfer_message(result)
  end

  defp build_media_message(result) do
    build_receipt_message(result)
  end

  defp build_transfer_message(result) do
    sender = result["sender"] || "Unknown sender"
    amount = result["amount"]
    currency = result["currency"] || "USD"
    date = result["date"]

    currency_symbol = if currency == "NIO", do: "C$", else: "$"

    parts = ["Bank transfer from #{sender}"]
    parts = if amount, do: parts ++ ["#{currency_symbol}#{amount}"], else: parts
    parts = if date, do: parts ++ ["on #{date}"], else: parts

    Enum.join(parts, " - ")
  end

  defp build_receipt_message(result) do
    merchant = result["merchant"] || "Unknown merchant"
    amount = result["amount"]
    currency = result["currency"] || "USD"
    date = result["date"]

    currency_symbol = if currency == "NIO", do: "C$", else: "$"

    parts = ["Receipt from #{merchant}"]
    parts = if amount, do: parts ++ ["#{currency_symbol}#{amount}"], else: parts
    parts = if date, do: parts ++ ["on #{date}"], else: parts

    Enum.join(parts, " - ")
  end

  defp parse_num_media(nil), do: 0
  defp parse_num_media(n) when is_integer(n), do: n

  defp parse_num_media(n) when is_binary(n) do
    case Integer.parse(n) do
      {i, _} -> i
      :error -> 0
    end
  end

  defp strip_whatsapp_prefix("whatsapp:" <> phone), do: phone
  defp strip_whatsapp_prefix(phone), do: phone

  defp verify_signature(conn, params) do
    config = Application.get_env(:expensify, :twilio, [])
    auth_secret = Keyword.get(config, :auth_secret)

    signature = conn |> get_req_header("x-twilio-signature") |> List.first()

    if is_nil(auth_secret) or is_nil(signature) do
      :error
    else
      url = build_url(conn)
      expected = compute_signature(url, params, auth_secret)

      if Plug.Crypto.secure_compare(expected, signature) do
        :ok
      else
        :error
      end
    end
  end

  defp build_url(conn) do
    scheme = to_string(conn.scheme)
    host = conn.host
    port = conn.port
    path = conn.request_path

    case {conn.scheme, port} do
      {:https, 443} -> "#{scheme}://#{host}#{path}"
      {:http, 80} -> "#{scheme}://#{host}#{path}"
      _ -> "#{scheme}://#{host}:#{port}#{path}"
    end
  end

  defp compute_signature(url, params, auth_secret) do
    sorted_params =
      params
      |> Enum.sort_by(fn {k, _v} -> k end)
      |> Enum.map_join("", fn {k, v} -> "#{k}#{v}" end)

    payload = url <> sorted_params

    :crypto.mac(:hmac, :sha, auth_secret, payload)
    |> Base.encode64()
  end
end
