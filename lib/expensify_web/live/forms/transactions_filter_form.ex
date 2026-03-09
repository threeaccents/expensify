defmodule ExpensifyWeb.Forms.TransactionsFilterForm do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :start_date, :string
    field :end_date, :string
    field :category_id, :string
    field :user_id, :string
    field :source, :string
  end

  def changeset(form, attrs) do
    form
    |> cast(attrs, [:start_date, :end_date, :category_id, :user_id, :source])
  end
end
