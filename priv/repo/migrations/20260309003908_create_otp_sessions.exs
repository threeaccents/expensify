defmodule Expensify.Repo.Migrations.CreateOtpSessions do
  use Ecto.Migration

  def change do
    create table(:otp_sessions, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :phone_number, :text, null: false
      add :otp_hash, :text, null: false
      add :attempt_count, :integer, default: 0
      add :expires_at, :utc_datetime, null: false
      add :used_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:otp_sessions, [:phone_number])
  end
end
