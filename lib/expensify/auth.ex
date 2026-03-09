defmodule Expensify.Auth do
  alias Expensify.Auth.Actions.SendOTP
  alias Expensify.Auth.Actions.VerifyOTP

  def send_otp(phone) do
    case SendOTP.perform(%{phone_number: phone}) do
      {:ok, _token} -> {:ok, :sent}
      {:error, reason} -> {:error, reason}
    end
  end

  def verify_otp(phone, code) do
    case VerifyOTP.perform(%{phone_number: phone, otp_code: code}) do
      {:ok, token} -> {:ok, token.user}
      {:error, reason} -> {:error, reason}
    end
  end
end
