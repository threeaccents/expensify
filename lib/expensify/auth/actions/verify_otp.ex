defmodule Expensify.Auth.Actions.VerifyOTP do
  use Banzai

  import Ecto.Query

  alias Expensify.Accounts
  alias Expensify.Auth.OTPSession
  alias Expensify.Repo

  @primary_key false
  embedded_schema do
    field :phone_number, :string
    field :otp_code, :string
    field :session, :map
    field :user, :map
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&lookup_session/1)
    |> step(&check_expiry/1)
    |> step(&increment_attempts/1)
    |> step(&verify_hash/1)
    |> step(&mark_used/1)
    |> step(&load_user/1)
    |> run()
  end

  defp lookup_session(token) do
    now = DateTime.utc_now()

    session =
      OTPSession.base_query()
      |> where([otp_session: s], s.phone_number == ^token.phone_number)
      |> where([otp_session: s], is_nil(s.used_at))
      |> where([otp_session: s], s.expires_at > ^now)
      |> order_by([otp_session: s], desc: s.inserted_at)
      |> limit(1)
      |> Repo.one()

    case session do
      nil ->
        expired_session =
          OTPSession.base_query()
          |> where([otp_session: s], s.phone_number == ^token.phone_number)
          |> where([otp_session: s], is_nil(s.used_at))
          |> order_by([otp_session: s], desc: s.inserted_at)
          |> limit(1)
          |> Repo.one()

        if expired_session do
          {:error, :expired}
        else
          {:error, :not_found}
        end

      session ->
        {:ok, %{token | session: session}}
    end
  end

  defp check_expiry(token) do
    if DateTime.compare(token.session.expires_at, DateTime.utc_now()) == :lt do
      {:error, :expired}
    else
      {:ok, token}
    end
  end

  defp increment_attempts(token) do
    session = token.session
    new_count = session.attempt_count + 1

    if new_count > 5 do
      {:error, :locked}
    else
      {:ok, updated_session} =
        session
        |> OTPSession.changeset(%{attempt_count: new_count})
        |> Repo.update()

      {:ok, %{token | session: updated_session}}
    end
  end

  defp verify_hash(token) do
    if Bcrypt.verify_pass(token.otp_code, token.session.otp_hash) do
      {:ok, token}
    else
      if token.session.attempt_count >= 5 do
        {:error, :locked}
      else
        {:error, :invalid_code}
      end
    end
  end

  defp mark_used(token) do
    used_at = DateTime.utc_now() |> DateTime.truncate(:second)

    {:ok, updated_session} =
      token.session
      |> OTPSession.changeset(%{used_at: used_at})
      |> Repo.update()

    {:ok, %{token | session: updated_session}}
  end

  defp load_user(token) do
    case Accounts.get_authorized_user_by_phone(token.phone_number) do
      {:ok, user} -> {:ok, %{token | user: user}}
      {:error, reason} -> {:error, reason}
    end
  end
end
