defmodule ExpensifyWeb.TwilioController do
  use ExpensifyWeb, :controller

  alias Expensify.Accounts
  alias Expensify.Agent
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
    message = params["Body"] || ""
    Agent.dispatch(phone, message, user)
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
