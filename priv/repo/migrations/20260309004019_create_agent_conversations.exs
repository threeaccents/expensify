defmodule Expensify.Repo.Migrations.CreateAgentConversations do
  use Ecto.Migration

  def change do
    create table(:agent_conversations, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :phone_number, :text, null: false
      add :sagents_state, :text

      timestamps(type: :utc_datetime, inserted_at: false)
    end

    create unique_index(:agent_conversations, [:phone_number])
  end
end
