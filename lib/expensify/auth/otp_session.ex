defmodule Expensify.Auth.OTPSession do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "otp_sessions" do
    field :phone_number, :string
    field :otp_hash, :string
    field :attempt_count, :integer, default: 0
    field :expires_at, :utc_datetime
    field :used_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  def changeset(otp_session, attrs) do
    otp_session
    |> cast(attrs, [:phone_number, :otp_hash, :expires_at, :attempt_count, :used_at])
    |> validate_required([:phone_number, :otp_hash, :expires_at])
  end

  def base_query do
    from s in __MODULE__, as: :otp_session
  end

  def for_scope(query, _scope) do
    query
  end
end
