defmodule Expensify.Repo.Migrations.CreateMerchants do
  use Ecto.Migration

  def change do
    create table(:merchants, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :text, null: false
      add :category_id, references(:categories, type: :binary_id, on_delete: :nilify_all)
      add :times_seen, :integer, default: 0
      add :last_seen_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:merchants, [:name])
    create index(:merchants, [:category_id])
  end
end
