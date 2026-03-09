defmodule Expensify.Notifications.Twilio do
  @moduledoc false

  def send_whatsapp(to_phone, body) do
    config = Application.get_env(:expensify, :twilio, [])
    account_sid = Keyword.get(config, :account_sid)
    auth_token = Keyword.get(config, :auth_token)
    from_number = Keyword.get(config, :from_number)

    url = "https://api.twilio.com/2010-04-01/Accounts/#{account_sid}/Messages.json"

    form = [
      To: "whatsapp:#{to_phone}",
      From: "whatsapp:#{from_number}",
      Body: body
    ]

    case Req.post(req_options(url, form, account_sid, auth_token)) do
      {:ok, %Req.Response{status: status, body: resp_body}} when status in 200..299 ->
        {:ok, resp_body["sid"]}

      {:ok, %Req.Response{body: resp_body}} ->
        {:error, resp_body["message"] || "unexpected response"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp req_options(url, form, account_sid, auth_token) do
    [
      url: url,
      form: form,
      auth: {:basic, "#{account_sid}:#{auth_token}"},
      plug: Application.get_env(:expensify, :req_twilio_plug)
    ]
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)
  end
end
