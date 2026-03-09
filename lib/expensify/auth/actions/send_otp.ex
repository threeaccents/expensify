defmodule Expensify.Auth.Actions.SendOTP do
  use Banzai

  import Ecto.Query

  alias Expensify.Accounts
  alias Expensify.Auth.OTPSession
  alias Expensify.Notifications.Twilio
  alias Expensify.Repo

  @primary_key false
  embedded_schema do
    field :phone_number, :string
    field :otp_code, :string
    field :otp_hash, :string
    field :otp_session, :map
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&validate_phone/1)
    |> step(&check_authorized/1)
    |> step(&check_rate_limit/1)
    |> step(&generate_otp/1)
    |> step(&hash_otp/1)
    |> step(&persist_otp_session/1)
    |> step(&send_whatsapp/1)
    |> run()
  end

  defp validate_phone(token) do
    if Regex.match?(~r/^\+[1-9]\d{1,14}$/, token.phone_number) do
      {:ok, token}
    else
      {:error, :invalid_phone}
    end
  end

  defp check_authorized(token) do
    case Accounts.get_authorized_user_by_phone(token.phone_number) do
      {:ok, _user} -> {:ok, token}
      {:error, :not_found} -> {:error, :not_authorized}
    end
  end

  defp check_rate_limit(token) do
    window_start = DateTime.add(DateTime.utc_now(), -15 * 60, :second)

    count =
      OTPSession.base_query()
      |> where([otp_session: s], s.phone_number == ^token.phone_number)
      |> where([otp_session: s], s.inserted_at >= ^window_start)
      |> Repo.aggregate(:count)

    if count >= 5 do
      {:error, :rate_limited}
    else
      {:ok, token}
    end
  end

  defp generate_otp(token) do
    otp_code = :rand.uniform(999_999) |> Integer.to_string() |> String.pad_leading(6, "0")
    {:ok, %{token | otp_code: otp_code}}
  end

  defp hash_otp(token) do
    otp_hash = Bcrypt.hash_pwd_salt(token.otp_code)
    {:ok, %{token | otp_hash: otp_hash}}
  end

  defp persist_otp_session(token) do
    expires_at = DateTime.add(DateTime.utc_now(), 10 * 60, :second) |> DateTime.truncate(:second)

    changeset =
      OTPSession.changeset(%OTPSession{}, %{
        phone_number: token.phone_number,
        otp_hash: token.otp_hash,
        expires_at: expires_at
      })

    case Repo.insert(changeset) do
      {:ok, session} -> {:ok, %{token | otp_session: session}}
      {:error, changeset} -> {:error, changeset}
    end
  end

  defp send_whatsapp(token) do
    message = "Your Popoyo login code is: #{token.otp_code}. Expires in 10 minutes."

    case Twilio.send_whatsapp(token.phone_number, message) do
      {:ok, _sid} -> {:ok, token}
      {:error, reason} -> {:error, reason}
    end
  end
end
