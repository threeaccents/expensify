defmodule Expensify.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :text, null: false
      add :phone_number, :text, null: false
      add :role, :text, null: false, default: "member"
      add :is_active, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create unique_index(:users, [:phone_number])
  end
end
