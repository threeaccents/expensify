defmodule Expensify.Auth do
  alias Expensify.Auth.Actions.SendOTP

  def send_otp(phone) do
    case SendOTP.perform(%{phone_number: phone}) do
      {:ok, _token} -> {:ok, :sent}
      {:error, reason} -> {:error, reason}
    end
  end
end
